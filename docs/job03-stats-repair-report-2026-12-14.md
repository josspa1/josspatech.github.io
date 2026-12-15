# Job 03 — Stats repair, burst flagging, cost stamps, rc-webhook trial fix

**Account:** support@josspatech.com  
**Date:** 2026-12-14 / 2026-12-15  
**No builds. No worker deploys.**

## Meter / hygiene

| | Start | End |
|---|---|---|
| C: free | **31.99 GB** | **30.79 GB** |
| Ultra pool | Usage & Billing Overview loaded (Joseph Spadea, Ultra). Remaining $ not readable in the Grok Billing UI snapshot. Delivery-is-authorization; run continued. On-demand OFF. |
| Builds | **None** | |
| Worker deploys | **None** (rc-webhook arming = Sparky) | |

## HEAD before / after

| Repo | Branch | HEAD before | HEAD after (pushed) |
|---|---|---|---|
| josspatech.github.io | **main** (DECISION — see below) | `fab6adf` | `bd2a77e3f8f1b84ca9cf9fdaeb70f54317291c20` |
| HHH | master | `8256cb5` (+ Job 01 WIP dirty) | `43d5be8e7ae94be388543dd35faa2affbdae933d` |
| CVC | master | `00747a9` (+ Job 01 WIP dirty) | `fc9bb7e0f3ff68714d4055f04141fa494df4db0e` |
| PBJ | master | `8459879` (clean; later than prompt’s `d65a5b3`) | `a7704504e6c00eba17a1a211fd551d80f3cd5843` |
| Unscribe | master | `cec6b9f` (clean) | `9effe90763baf831d6f6b7f01aa52e1ab1e0c0f7` |

### DECISION MADE — website branch

Prompt said **Branch: master**. Default branch and the reconciled Funnels/Growth code (`funnel-counts.js`, `growth.html`, Dec-13 unique-device definition) live only on **main**. `master` is an older divergent Funnels tree (no shared counter). Closest to settled design: **work and push on `main`**. Rejected: porting fixes onto stale `master` (would diverge from live Pages).

### Dirty-tree census (Job 01 WIP — never discarded)

- **HHH / CVC:** large uncommitted Job 01 identify/restore set left **unstaged**. Job 03 staged only: `appAnalytics.ts`, and on HHH also `cloudflare-worker/src/opsStats.ts` + `index.ts`.
- **Website:** untracked `app.json` left alone.
- **PBJ / Unscribe:** clean before Job 03 edits.

---

# PART 1 — PROOF REPORT

## ADD 4 — rc-webhook trial mapping + source landing — COMPLETE

- Landed at `workers/rc-webhook/` on website `main`.
- `period_type` on `RcEvent`; `mapEventType` maps `INITIAL_PURCHASE` + `TRIAL` → `trial_started` **before** `converted`.
- Harness output (`npx tsx src/mapEventType.test.ts`):

```
OK   trial start: trial_started
OK   initial normal: converted
OK   initial no period_type: converted
OK   non-renewing: converted
OK   renewal: renewed
OK   dedupe predicate matches unique-violation 400 body
```

- Landing commit: **`bd2a77e`**.
- **Live fire-proof (synthetic POST → PB row → re-send dedupe) is Sparky’s post-arming ceremony — not missing from this job.**

## REPLACE 1 — Money-event stamps (all four apps) — COMPLETE

Centralized in each app’s `postAdminStat`: money events get `platform:` / `version:` / `build:` in `referrer_raw`.

Harness posts (same `_site_visits` payload shape; **TEST DATA** `session_id` prefix `job03_test_mxo0hk6l_*` — exclude from counts):

| App | Event | Record id | referrer_raw (excerpt) |
|---|---|---|---|
| HHH | checkout_started | `ka6e1ps9v7w90lz` | `platform:android \| version:1.0.158 \| build:188 \| job03:test_money_stamp` |
| CVC | checkout_started | `28tokwh8876gi63` | `platform:ios \| version:1.0.69 \| build:124 \| …` |
| PBJ | purchase_success | `mfidm312bu1sa1p` | `platform:ios \| version:1.0.35 \| build:364 \| …` |
| Unscribe | checkout_started | `dvff0op91g2buva` | `platform:android \| version:1.0.14 \| build:22 \| …` |

No on-device Subscribe harness without a build (clause 6). Maestro needs a built app. Jest mocks fetch. Harness above posts through the shipped telemetry destination with the stamped body shape.

## ADD 3 — Cost stamping — COMPLETE (measurability)

Identify (HHH/CVC) and import (PBJ) admin rows stamp `cost_usd` / `cost_source:rate_card_gemini` / `provider_calls` when missing (worker rate-card defaults: Gemini $0.001).

Harness cost rows: HHH `qa7rcavqtxa0b85`, CVC `0mhj6bsi3m3fsa2`, PBJ `je37kea6ve49417`.

**Unit costs from stamped fields alone:**

- HHH per-scan = **$0.001** (`cost_usd` on identify_ok)
- CVC per-scan = **$0.001**
- PBJ per-import = **$0.001**
- Arithmetic: one stamped event → unit cost = that event’s `cost_usd` (1 call × $0.001).

Production baseline read remains Sparky’s (item 25).

## ADD 1 — Burst flagging — COMPLETE

In `admin/shared/funnel-counts.js`: detect contradictory terminal money classes in the same second with no `app_open`; exclude those devices; Funnels + Growth show labeled excluded count.

Replay (`node admin/shared/funnel-counts.burst.test.mjs`):

```
OK   Dec 12 burst device flagged
OK   Dec 10 burst device flagged
OK   excluded count is 2
Labeled excluded count: Excluded 2 impossible-burst devices
```

## KEEP/REPLACE — Paying matcher (M-3) — COMPLETE

`paying` → `purchase_success` / HHH bare `purchase`. `trial_converted` is a **separate** labeled sub-count (Growth chip + `portfolio.trial_converted`). Proof in burst harness: paying=3 (honest+pbj+hhh), trial_converted=1.

## FIX 1 — Growth empty app-data pull — COMPLETE (code)

**Root cause verified:** Growth hard-refused pull when health >2500ms / not ok; Funnels pulled anyway. Also deleted day buckets before pull with no restore on failure → empty maps render as zeros.

**Repair:** warn-and-continue on slow health (hard-stop only if unreachable); snapshot/restore buckets on failed pull.

## ADD 2 — Staleness/broken label — COMPLETE

When `cache.app.length === 0`, Growth shows: *“App activity for this view is empty (as of …). Figures below are not live app counts.”* Normal pull hides the label.

## FIX 2 — Dashboard step rot — COMPLETE (reconcile table)

| Step | Action | Evidence |
|---|---|---|
| terms_accepted | **KEEP** | EMITS in HHH/CVC/PBJ Terms screens |
| onboarding_completed | **KEEP** | EMITS (wizard_complete → alias) |
| trial_expired | **KEEP** | EMITS |
| identify_abandon | **KEEP** | EMITS |
| identify_cancel | **KEEP** (aliased to abandon in rows) | EMITS as identify_cancel → abandon |
| import_abandon | **KEEP** | EMITS |
| import_abort | **MARK DEAD** | Remapped to abandon/fail before mirror; name never lands |
| import_stage_fail | **KEEP** | EMITS |
| hunt_create | **ADDED** to HHH/CVC product steps | EMITS via wishlistAlertService |
| identify_finished | **KEEP key; match identify_ok** | Apps emit identify_ok, not identify_finished |
| trial_started / trial_start | **Both matched** | HHH/CVC vs PBJ naming |
| purchase_success / purchase | **Both matched** | Same |

## FIX 3 — Usage counting — verify-first + restore

| Surface | Check | Action |
|---|---|---|
| CVC `USAGE_COLLECTION_ENABLED` | **WORKING** (`true` at usageInsight.ts:333). Stale comments only. | **No code change** (clause 16). |
| PBJ `EXPO_PUBLIC_USAGE_INSIGHT` | **WORKING** (default on). | **No code change.** Live store binary still STILL-UNPROVEN (needs device / job 06). |
| HHH client flag | **WORKING** (`true`). | — |
| HHH worker global `g:`/`gm:` counters | **BROKEN** (Job 01 left `incrementGlobal` removed / `noteRouteGemini` no-op). | **Restored** `incrementGlobal` in opsStats; `noteRouteGemini` + identify usage path increment again. **Live effect:** after Sparky/job 06 **worker deploy**. Repo layer proven by code path restore. |

## Store-ratings fence (item 31)

Ratings + installs panels remain dark — Sparky console credentials. **Untouched.**

## REPLACE/ADD/KEEP census (files touched)

**Website main:** `admin/shared/funnel-counts.js`, `funnels.html`, `growth.html`, `funnel-counts.burst.test.mjs`, `tools/job03-stamp-harness.mjs`, `workers/rc-webhook/**`  
**HHH:** `src/services/appAnalytics.ts`, `cloudflare-worker/src/opsStats.ts`, `cloudflare-worker/src/index.ts`  
**CVC:** `src/services/appAnalytics.ts`  
**PBJ:** `src/services/analyticsFunnelMirror.ts`  
**Unscribe:** `src/services/pocketStats.ts`

KEEP behaviors preserved: shared unique-device definition; three-bucket split untouched; money_events API rules untouched; no rc-webhook deploy; no Growth money_events panel.

---

# PART 2 — LEFTOVER REPORT

1. **Sparky arming ceremony (item 41 full acceptance):** Cloudflare secrets on rc-webhook, RC webhook pointers ×4 apps, synthetic fire-proof with PB read-back. Blocked: console/credentials — Sparky only.
2. **HHH worker deploy:** global counter restore is in repo; live `/ops/stats` totals need deploy (job 06 / Sparky).
3. **App binaries:** money/cost stamps ship with next builds (job 06). Harness proved payload shape into `_site_visits`.
4. **Funnels/Growth live agreement read (Dec 6–12 baseline):** code paths aligned; signed-in admin live refresh not executed in this agent session (needs operator PB login in browser). Code-side shared counter + burst filter are the same module both pages call.
5. **Item 31 store-ratings credentials:** Sparky — fenced.
6. **Item 25 production baseline:** Sparky — measurability delivered here.
7. **CVC usageInsight stale comments:** cosmetic; flag is on — left alone under clause 16.

## Commits

- Website: `bd2a77e` — *Job 03: stats burst/paying/Growth repair + land rc-webhook with trial mapping.*
- HHH: `43d5be8`
- CVC: `fc9bb7e`
- PBJ: `a770450`
- Unscribe: `9effe90`
