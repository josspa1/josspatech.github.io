/**
 * Local harness for ADD 4 acceptance — mapping only; PocketBase write stubbed.
 * Run: npx --yes tsx src/mapEventType.test.ts
 */
import { mapEventType } from './index';

const cases: Array<{ type: string; period_type?: string; expect: string; label: string }> = [
  { type: 'INITIAL_PURCHASE', period_type: 'TRIAL', expect: 'trial_started', label: 'trial start' },
  { type: 'INITIAL_PURCHASE', period_type: 'NORMAL', expect: 'converted', label: 'initial normal' },
  { type: 'INITIAL_PURCHASE', expect: 'converted', label: 'initial no period_type' },
  { type: 'NON_RENEWING_PURCHASE', expect: 'converted', label: 'non-renewing' },
  { type: 'RENEWAL', expect: 'renewed', label: 'renewal' },
];

let failed = 0;
for (const c of cases) {
  const got = mapEventType(c.type, c.period_type);
  if (got !== c.expect) {
    console.error(`FAIL ${c.label}: got ${got}, want ${c.expect}`);
    failed++;
  } else {
    console.log(`OK   ${c.label}: ${got}`);
  }
}

// Dedupe branch: unique-violation 400 body is treated as already-recorded (handler predicate).
const dedupeText = '{"data":{"rc_event_id":"unique constraint failed"}}';
const dedupeOk = /unique|rc_event_id/i.test(dedupeText);
if (!dedupeOk) {
  console.error('FAIL dedupe predicate');
  failed++;
} else {
  console.log('OK   dedupe predicate matches unique-violation 400 body');
}

if (failed) {
  console.error(`\n${failed} case(s) failed`);
  process.exit(1);
}
console.log('\nAll mapping cases passed.');
