/**
 * Job 03 REPLACE 1 + ADD 3 harness — posts marked test _site_visits rows
 * using the same payload shape each app's postAdminStat emits (with stamps).
 * TEST DATA — exclude session_id prefix job03_test_ from live counts.
 *
 * Run: node tools/job03-stamp-harness.mjs
 */
const PB = 'https://josspatech.pockethost.io/api/collections/_site_visits/records';
const MARK = `job03_test_${Date.now().toString(36)}`;

const apps = [
  {
    app: 'hhh',
    version: '1.0.158',
    build: '188',
    moneyEvent: 'checkout_started',
    costEvent: 'identify_ok',
    platform: 'android',
  },
  {
    app: 'cvc',
    version: '1.0.69',
    build: '124',
    moneyEvent: 'checkout_started',
    costEvent: 'identify_ok',
    platform: 'ios',
  },
  {
    app: 'pbj',
    version: '1.0.35',
    build: '364',
    moneyEvent: 'purchase_success',
    costEvent: 'import_success',
    platform: 'ios',
  },
  {
    app: 'unscribe',
    version: '1.0.14',
    build: '22',
    moneyEvent: 'checkout_started',
    costEvent: null,
    platform: 'android',
  },
];

function moneyRaw(a) {
  return `platform:${a.platform} | version:${a.version} | build:${a.build} | job03:test_money_stamp`;
}

function costRaw(a) {
  return `platform:${a.platform} | cost_usd:0.001 | cost_source:rate_card_gemini | provider_calls:1 | job03:test_cost_stamp`;
}

async function postRow(app, event, referrer_raw, platform) {
  const body = {
    page: `app:${app}:${event}`.slice(0, 400),
    referrer_host: platform.slice(0, 40),
    referrer_raw: referrer_raw.slice(0, 500),
    user_agent: 'app',
    session_id: `${MARK}_${app}`,
    source: 'app',
  };
  const res = await fetch(PB, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  const text = await res.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch {
    /* ignore */
  }
  return { ok: res.ok, status: res.status, body, json, text: text.slice(0, 300) };
}

const results = [];
for (const a of apps) {
  const money = await postRow(a.app, a.moneyEvent, moneyRaw(a), a.platform);
  results.push({ kind: 'money', app: a.app, ...money });
  console.log(
    money.ok ? 'OK' : 'FAIL',
    `money ${a.app}`,
    money.status,
    money.body.referrer_raw,
    money.json?.id || money.text,
  );
  if (a.costEvent) {
    const cost = await postRow(a.app, a.costEvent, costRaw(a), a.platform);
    results.push({ kind: 'cost', app: a.app, ...cost });
    console.log(
      cost.ok ? 'OK' : 'FAIL',
      `cost ${a.app}`,
      cost.status,
      cost.body.referrer_raw,
      cost.json?.id || cost.text,
    );
  }
}

// Measurability arithmetic from stamped fields alone (ADD 3 proof).
const costRows = results.filter((r) => r.kind === 'cost' && r.ok);
const perScan = {};
for (const r of costRows) {
  const m = String(r.body.referrer_raw).match(/cost_usd:([0-9.]+)/);
  const usd = m ? Number(m[1]) : NaN;
  perScan[r.app] = usd;
}
console.log('\nUnit costs from stamped fields only:');
console.log('  HHH per-scan  =', perScan.hhh, '(cost_usd on identify_ok)');
console.log('  CVC per-scan  =', perScan.cvc, '(cost_usd on identify_ok)');
console.log('  PBJ per-import=', perScan.pbj, '(cost_usd on import_success)');
console.log('  Arithmetic: one stamped event → unit cost = that event cost_usd (1 call × $0.001).');
console.log(`\nTEST DATA marker session_id prefix: ${MARK}_* — exclude from counts.`);

const failed = results.filter((r) => !r.ok);
if (failed.length) {
  console.error(`\n${failed.length} post(s) failed`);
  process.exit(1);
}
console.log('\nAll stamp harness posts succeeded.');
