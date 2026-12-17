/**
 * ADD 1 acceptance — replay Dec 10 / Dec 12 impossible bursts against FunnelCounts.
 * Run: node admin/shared/funnel-counts.burst.test.mjs
 */
import { createRequire } from 'module';
import { pathToFileURL } from 'url';
import path from 'path';
import { fileURLToPath } from 'url';
import fs from 'fs';
import vm from 'vm';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const src = fs.readFileSync(path.join(__dirname, 'funnel-counts.js'), 'utf8');
const sandbox = { console, window: {}, globalThis: {} };
sandbox.globalThis = sandbox;
sandbox.window = sandbox;
vm.runInNewContext(src, sandbox);
const FunnelCounts = sandbox.FunnelCounts;
if (!FunnelCounts) {
  console.error('FAIL: FunnelCounts not loaded');
  process.exit(1);
}

function row(page, session_id, created, id) {
  return { page, session_id, created, id, referrer_host: 'ios', referrer_raw: 'platform:ios' };
}

/** 2026-12-12 PBJ burst shape from stats-burst-fix-item (same-second contradictory terminals, no app_open). */
const burstDec12 = [
  row('app:pbj:purchase_success', 'burst_dec12', '2026-12-12T15:00:00.100Z', 'a1'),
  row('app:pbj:purchase_canceled', 'burst_dec12', '2026-12-12T15:00:00.200Z', 'a2'),
  row('app:pbj:trial_started', 'burst_dec12', '2026-12-12T15:00:00.300Z', 'a3'),
  row('app:pbj:checkout_error__Billing_unavailable', 'burst_dec12', '2026-12-12T15:00:00.400Z', 'a4'),
  row('app:pbj:return_day_1', 'burst_dec12', '2026-12-12T15:00:00.500Z', 'a5'),
];

/** 2026-12-10 same pattern. */
const burstDec10 = [
  row('app:pbj:purchase_success', 'burst_dec10', '2026-12-10T12:00:00.050Z', 'b1'),
  row('app:pbj:purchase_canceled', 'burst_dec10', '2026-12-10T12:00:00.100Z', 'b2'),
  row('app:pbj:trial_started', 'burst_dec10', '2026-12-10T12:00:00.150Z', 'b3'),
  row('app:pbj:checkout_error__Billing_unavailable', 'burst_dec10', '2026-12-10T12:00:00.200Z', 'b4'),
];

/** Honest session: has app_open + only success — must NOT be flagged. */
const honest = [
  row('app:pbj:app_opened', 'honest_1', '2026-12-12T14:00:00.000Z', 'c0'),
  row('app:pbj:checkout_started', 'honest_1', '2026-12-12T14:01:00.000Z', 'c1'),
  row('app:pbj:purchase_success', 'honest_1', '2026-12-12T14:01:05.000Z', 'c2'),
];

/** Direct purchase for paying matcher proof. */
const payingRows = [
  row('app:pbj:app_opened', 'payer_1', '2026-12-11T10:00:00.000Z', 'd0'),
  row('app:pbj:purchase_success', 'payer_1', '2026-12-11T10:05:00.000Z', 'd1'),
  row('app:hhh:app_opened', 'payer_hhh', '2026-12-11T11:00:00.000Z', 'e0'),
  row('app:hhh:purchase', 'payer_hhh', '2026-12-11T11:05:00.000Z', 'e1'),
  row('app:pbj:trial_converted', 'converter_1', '2026-12-11T12:00:00.000Z', 'f1'),
];

const all = [...burstDec12, ...burstDec10, ...honest, ...payingRows];
const detected = FunnelCounts.detectBursts(all);
const cleaned = FunnelCounts.withoutBursts(all, detected.devices);
const portfolio = FunnelCounts.portfolioDevices(cleaned.rows);

let failed = 0;
function check(cond, msg) {
  if (!cond) {
    console.error('FAIL', msg);
    failed++;
  } else {
    console.log('OK  ', msg);
  }
}

check(detected.devices.has('burst_dec12'), 'Dec 12 burst device flagged');
check(detected.devices.has('burst_dec10'), 'Dec 10 burst device flagged');
check(!detected.devices.has('honest_1'), 'honest session not flagged');
check(detected.count === 2, `excluded count is 2 (got ${detected.count})`);
check(!cleaned.rows.some((r) => r.session_id === 'burst_dec12'), 'Dec 12 rows removed from counts');
check(!cleaned.rows.some((r) => r.session_id === 'burst_dec10'), 'Dec 10 rows removed from counts');
check(cleaned.rows.some((r) => r.session_id === 'honest_1'), 'honest rows kept');
check(portfolio.paying === 3, `paying counts purchase_success + purchase (got ${portfolio.paying}; honest+payer_pbj+payer_hhh)`);
check(portfolio.trial_converted === 1, `trial_converted separate (got ${portfolio.trial_converted})`);
check(FunnelCounts.eventMatch('identify_ok', 'identify_finished'), 'identify_ok matches identify_finished');
check(FunnelCounts.eventMatch('trial_start', 'trial_started'), 'trial_start matches trial_started');
check(FunnelCounts.eventMatch('purchase', 'paying'), 'HHH purchase matches paying');
check(!FunnelCounts.eventMatch('purchase_canceled', 'paying'), 'purchase_canceled is not paying');
check(FunnelCounts.eventMatch('promo_redeem', 'promo_redeemed', 'hhh'), 'HHH promo_redeem matches promo_redeemed');
check(FunnelCounts.eventMatch('promo_redeemed', 'promo_redeemed', 'pbj'), 'PBJ promo_redeemed still matches');
check(FunnelCounts.eventMatch('paywall_shown', 'paywall_viewed'), 'paywall_shown matches paywall_viewed');

const splitHistory = [
  row('app:pbj:app_opened', 'old_quiet', '2026-12-01T12:00:00.000Z', 's0'),
  row('app:pbj:app_opened', 'old_quiet', '2026-12-12T12:00:00.000Z', 's1'),
  row('app:pbj:app_opened', 'old_wall', '2026-12-01T12:00:00.000Z', 's2'),
  row('app:pbj:paywall_viewed', 'old_wall', '2026-12-12T12:05:00.000Z', 's3'),
  row('app:pbj:app_opened', 'old_paid', '2026-12-01T12:00:00.000Z', 's4'),
  row('app:pbj:paywall_viewed', 'old_paid', '2026-12-12T12:05:00.000Z', 's5'),
  row('app:pbj:purchase_success', 'old_paid', '2026-12-12T12:06:00.000Z', 's6'),
  row('app:pbj:app_opened', 'fresh_1', '2026-12-12T13:00:00.000Z', 's7'),
];
const splitWindow = splitHistory.filter((r) => String(r.created).startsWith('2026-12-12'));
const split = FunnelCounts.splitDevices(splitWindow, splitHistory, '2026-12-12');
check(split.brandNew === 1, `brand-new is 1 (got ${split.brandNew})`);
check(split.returningNoPaywall === 1, `returning no paywall is 1 (got ${split.returningNoPaywall})`);
check(split.returningPaywallNoBuy === 1, `returning paywall no buy is 1 (got ${split.returningPaywallNoBuy})`);
check(split.returningBought === 1, `returning bought is 1 (got ${split.returningBought})`);
check(split.devices === 4, `split devices add to 4 (got ${split.devices})`);

console.log('\nBurst reasons:');
detected.reasons.forEach((v, k) => console.log(`  ${k}: ${v}`));
console.log(`\nLabeled excluded count (as page would show): Excluded ${detected.count} impossible-burst devices`);

if (failed) {
  console.error(`\n${failed} failure(s)`);
  process.exit(1);
}
console.log('\nAll burst / paying checks passed.');
