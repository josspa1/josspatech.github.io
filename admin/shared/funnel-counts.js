/**
 * Shared Control Center funnel counting.
 * One definition for every shared figure on Funnels + Growth:
 *   - Collection: PocketBase `_site_visits` rows with page starting `app:`
 *   - Window: inclusive America/New_York calendar days (created → ET day key)
 *   - Device key: session_id, else record id
 *   - Headline / shared figures = unique devices (never raw event rows unlabeled)
 *   - Raw event totals are available as `.events` and must be labeled "events" if shown
 *
 * Do not change what apps emit. Read/count only.
 */
(function (global) {
  "use strict";

  const FC_APPS = [
    { id: "pbj", label: "PBJ" },
    { id: "hhh", label: "HHH" },
    { id: "cvc", label: "CVC" },
    { id: "unscribe", label: "Unscribe" },
  ];

  function fcDayKeyEt(iso) {
    if (!iso) return "";
    try {
      return new Intl.DateTimeFormat("en-CA", {
        timeZone: "America/New_York",
        year: "numeric",
        month: "2-digit",
        day: "2-digit",
      }).format(new Date(iso));
    } catch (e) {
      return String(iso).slice(0, 10);
    }
  }

  function fcDeviceKey(r) {
    return (r && (r.session_id || r.id)) || "";
  }

  function fcParseApp(r) {
    const m = String((r && r.page) || "").match(/^app:([^:]+):(.+)$/);
    if (!m) return null;
    return { app: m[1].toLowerCase(), event: m[2] };
  }

  /** Floor created timestamp to the UTC second (burst window key). */
  function fcSecondKey(iso) {
    if (!iso) return "";
    try {
      return new Date(iso).toISOString().slice(0, 19);
    } catch (e) {
      return String(iso).slice(0, 19);
    }
  }

  /**
   * Terminal money-event class for burst detection.
   * HHH emits bare `purchase` / `trial_start`; others use purchase_success / trial_started.
   */
  function fcTerminalClass(event) {
    const el = String(event || "").toLowerCase();
    const stem = el.split("__")[0];
    if (stem === "purchase_success") return "success";
    if (stem === "purchase") return "success";
    if (stem === "purchase_canceled") return "canceled";
    if (stem === "checkout_error" || stem.indexOf("checkout_error") === 0) return "error";
    if (stem === "trial_started" || stem === "trial_start") return "trial";
    return null;
  }

  /** Pairs that cannot honestly co-occur in the same second. */
  const FC_TERMINAL_CONFLICTS = [
    ["success", "canceled"],
    ["success", "error"],
    ["trial", "canceled"],
    ["trial", "error"],
  ];

  function fcClassesConflict(classes) {
    const set = classes instanceof Set ? classes : new Set(classes || []);
    for (let i = 0; i < FC_TERMINAL_CONFLICTS.length; i++) {
      const a = FC_TERMINAL_CONFLICTS[i][0];
      const b = FC_TERMINAL_CONFLICTS[i][1];
      if (set.has(a) && set.has(b)) return true;
    }
    return false;
  }

  /**
   * Impossible-burst devices: contradictory terminal money events in the same
   * second AND no app_open on that device in the given rows.
   * Returns { devices: Set, reasons: Map<deviceKey, string>, count }.
   */
  function fcDetectBursts(rows) {
    const byDevice = new Map();
    for (const r of rows || []) {
      const parsed = fcParseApp(r);
      if (!parsed) continue;
      const dk = fcDeviceKey(r);
      if (!dk) continue;
      let bucket = byDevice.get(dk);
      if (!bucket) {
        bucket = { hasOpen: false, bySecond: new Map() };
        byDevice.set(dk, bucket);
      }
      if (fcEventMatch(parsed.event, "app_opened", parsed.app)) {
        bucket.hasOpen = true;
      }
      const cls = fcTerminalClass(parsed.event);
      if (!cls) continue;
      const sec = fcSecondKey(r.created);
      if (!sec) continue;
      let classes = bucket.bySecond.get(sec);
      if (!classes) {
        classes = new Set();
        bucket.bySecond.set(sec, classes);
      }
      classes.add(cls);
    }

    const devices = new Set();
    const reasons = new Map();
    byDevice.forEach((bucket, dk) => {
      if (bucket.hasOpen) return;
      bucket.bySecond.forEach((classes, sec) => {
        if (!fcClassesConflict(classes)) return;
        devices.add(dk);
        if (!reasons.has(dk)) {
          reasons.set(
            dk,
            "contradictory terminal money events in " + sec + " with no app_open"
          );
        }
      });
    });
    return { devices, reasons, count: devices.size };
  }

  /** Drop every row belonging to a burst-flagged device. */
  function fcWithoutBursts(rows, burstDevices) {
    const flagged = burstDevices || fcDetectBursts(rows).devices;
    if (!flagged || !flagged.size) {
      return { rows: rows || [], excluded: flagged || new Set(), excludedCount: 0 };
    }
    const kept = [];
    for (const r of rows || []) {
      const dk = fcDeviceKey(r);
      if (dk && flagged.has(dk)) continue;
      kept.push(r);
    }
    return { rows: kept, excluded: flagged, excludedCount: flagged.size };
  }

  function fcInWindow(r, win) {
    if (!win || (!win.from && !win.to)) return true;
    if (!r || !r.created) return false;
    const day = fcDayKeyEt(r.created);
    if (win.from && day < win.from) return false;
    if (win.to && day > win.to) return false;
    return true;
  }

  function fcAppPlatform(r) {
    const host = String((r && r.referrer_host) || "").toLowerCase();
    const raw = String((r && r.referrer_raw) || "").toLowerCase();
    if (host === "android" || raw.includes("android")) return "android";
    if (host === "ios" || raw.includes("ios")) return "ios";
    return "unknown";
  }

  /**
   * Step / kind matchers used by both admin pages.
   * stepKey form (Funnels): app_opened, checkout_started, …
   * kind form (Growth): open, trial, value, paying, checkout_started, …
   */
  function fcEventMatch(event, stepOrKind, appId) {
    const e = String(event || "");
    const el = e.toLowerCase();
    const kind = String(stepOrKind || "").toLowerCase();

    function exactOrSuffixed(base) {
      if (el === base) return true;
      if (appId && el === base + "_" + String(appId).toLowerCase()) return true;
      if (new RegExp("^" + base + "(_|$)").test(el)) return true;
      if (el.indexOf(base + "_") === 0) return true;
      return false;
    }

    if (kind === "open" || kind === "app_opened") return exactOrSuffixed("app_opened");
    if (kind === "trial" || kind === "trial_started") {
      return exactOrSuffixed("trial_started") || exactOrSuffixed("trial_start");
    }
    // Paying = real purchase events. trial_converted is its own labeled sub-count (M-3).
    if (kind === "paying") {
      if (exactOrSuffixed("purchase_success")) return true;
      // HHH emits bare `purchase` (must not match purchase_canceled / purchase_success).
      if (el === "purchase") return true;
      if (appId && el === "purchase_" + String(appId).toLowerCase()) return true;
      return false;
    }
    if (kind === "trial_converted") {
      return exactOrSuffixed("trial_converted") || exactOrSuffixed("trial_convert");
    }
    if (kind === "terms_accepted") return exactOrSuffixed("terms_accepted");
    if (kind === "onboarding_completed") return exactOrSuffixed("onboarding_completed");
    if (kind === "paywall_viewed") {
      return exactOrSuffixed("paywall_viewed") || exactOrSuffixed("paywall_shown");
    }
    if (kind === "promo_redeemed") {
      // HHH/CVC admin rows land as promo_redeem; PBJ/Unscribe land as promo_redeemed.
      return exactOrSuffixed("promo_redeemed") || exactOrSuffixed("promo_redeem");
    }
    if (kind === "checkout_started") return exactOrSuffixed("checkout_started");
    if (kind === "purchase_canceled") return exactOrSuffixed("purchase_canceled");
    if (kind === "purchase_success") {
      if (exactOrSuffixed("purchase_success")) return true;
      if (el === "purchase") return true;
      if (appId && el === "purchase_" + String(appId).toLowerCase()) return true;
      return false;
    }
    if (kind === "hunt_create") {
      return exactOrSuffixed("hunt_create") || exactOrSuffixed("hunt");
    }
    if (kind === "trial_expired") {
      if (exactOrSuffixed("trial_expired")) return true;
      if (appId && (el === "paywall_trial_expire_" + String(appId).toLowerCase() || el === "paywall_trial_expire"))
        return true;
      return false;
    }
    if (kind === "checkout_error") {
      if (exactOrSuffixed("checkout_error")) return true;
      if (appId && el.indexOf("checkout_error_" + String(appId).toLowerCase()) === 0) return true;
      return el.indexOf("checkout_error") === 0;
    }
    if (kind === "value") {
      return (
        exactOrSuffixed("identify_finished") ||
        exactOrSuffixed("identify_ok") ||
        exactOrSuffixed("import_success")
      );
    }
    if (kind === "identify_finished") {
      // Apps emit identify_ok; identify_finished is the dashboard step key.
      return exactOrSuffixed("identify_finished") || exactOrSuffixed("identify_ok");
    }
    if (kind === "identify_saved" || kind === "import_success") {
      return exactOrSuffixed(kind);
    }
    if (kind === "d1") {
      return (
        exactOrSuffixed("return_day_1") ||
        el.indexOf("session_day_1_return") >= 0
      );
    }
    if (kind === "d7") {
      return (
        exactOrSuffixed("return_day_7") ||
        el.indexOf("session_day_7_return") >= 0
      );
    }
    if (kind === "d30") {
      return (
        exactOrSuffixed("return_day_30") ||
        el.indexOf("session_day_30_return") >= 0
      );
    }
    if (kind === "install_ref") return exactOrSuffixed("install_ref") || el.indexOf("install_ref_") === 0;

    // Fallback: exact step key or step_appId (Funnels product steps).
    if (el === kind) return true;
    if (appId && el === kind + "_" + String(appId).toLowerCase()) return true;
    return false;
  }

  /**
   * Count one step over rows already scoped to window (+ optional app/platform).
   * Returns devices (unique) and events (raw). Shared UI figures must use devices.
   */
  function fcCountStep(rows, stepOrKind, opts) {
    const options = opts || {};
    const appId = options.appId || null;
    const hits = [];
    const devices = new Set();
    for (const r of rows || []) {
      const parsed = fcParseApp(r);
      if (!parsed) continue;
      if (appId && parsed.app !== appId) continue;
      if (!fcEventMatch(parsed.event, stepOrKind, appId || parsed.app)) continue;
      hits.push(r);
      const k = fcDeviceKey(r);
      if (k) devices.add(k);
    }
    return {
      events: hits.length,
      devices: devices.size,
      deviceSet: devices,
      hits,
    };
  }

  /** Per-app unique-device open counts (same definition as Funnels per-app Opened). */
  function fcOpensByApp(rows) {
    const map = new Map();
    for (const a of FC_APPS) {
      map.set(a.id, fcCountStep(rows, "app_opened", { appId: a.id }).devices);
    }
    return map;
  }

  /**
   * Checkout health — unique devices per outcome (matches Funnels Subscribe taps).
   * Previously Growth incremented raw event rows here; that was the 7 vs 63 bug.
   */
  function fcCheckoutHealth(rows) {
    const byApp = new Map();
    for (const a of FC_APPS) {
      byApp.set(a.id, {
        id: a.id,
        label: a.label,
        startedSet: new Set(),
        cancelSet: new Set(),
        errorSet: new Set(),
        subOkSet: new Set(),
        reasons: new Map(),
        byPlat: { ios: 0, android: 0, unknown: 0 },
      });
    }
    const startedAll = new Set();
    const cancelAll = new Set();
    const errorAll = new Set();
    const subOkAll = new Set();
    const reasonTotals = new Map();

    for (const r of rows || []) {
      const parsed = fcParseApp(r);
      if (!parsed) continue;
      const bucket = byApp.get(parsed.app);
      if (!bucket) continue;
      const dk = fcDeviceKey(r);
      if (!dk) continue;
      const plat = fcAppPlatform(r);
      const e = parsed.event;
      if (fcEventMatch(e, "checkout_started", parsed.app)) {
        startedAll.add(dk);
        bucket.startedSet.add(dk);
      } else if (fcEventMatch(e, "purchase_canceled", parsed.app)) {
        cancelAll.add(dk);
        bucket.cancelSet.add(dk);
      } else if (fcEventMatch(e, "checkout_error", parsed.app)) {
        errorAll.add(dk);
        bucket.errorSet.add(dk);
        if (plat === "ios" || plat === "android") bucket.byPlat[plat] += 1;
        else bucket.byPlat.unknown += 1;
        const reason = fcCheckoutErrorReason(e);
        reasonTotals.set(reason, (reasonTotals.get(reason) || 0) + 1);
        bucket.reasons.set(reason, (bucket.reasons.get(reason) || 0) + 1);
      } else if (fcEventMatch(e, "purchase_success", parsed.app)) {
        subOkAll.add(dk);
        bucket.subOkSet.add(dk);
      }
    }

    const apps = [...byApp.values()]
      .map((a) => ({
        id: a.id,
        label: a.label,
        started: a.startedSet.size,
        cancel: a.cancelSet.size,
        error: a.errorSet.size,
        subOk: a.subOkSet.size,
        reasons: a.reasons,
        byPlat: a.byPlat,
      }))
      .filter((a) => a.started || a.cancel || a.error || a.subOk);

    const reasonRows = [...reasonTotals.entries()]
      .map(([reason, n]) => ({ reason, n }))
      .sort((a, b) => b.n - a.n);

    return {
      started: startedAll.size,
      cancel: cancelAll.size,
      error: errorAll.size,
      subOk: subOkAll.size,
      reasonRows,
      apps,
      definition: "unique devices (session_id) in window",
    };
  }

  function fcCheckoutErrorReason(event) {
    const e = String(event || "");
    // Apps write checkout_error__<reason>; an app suffix (checkout_error_hhh__<reason>) is optional.
    const m = e.match(/^checkout_error(?:_[a-z0-9]+)?__(.+)$/i);
    if (m) return m[1];
    if (/^checkout_error(_|$)/i.test(e)) return "(no reason)";
    return "(no reason)";
  }

  /**
   * Portfolio (all-apps) unique-device counts for shared funnel steps.
   * Same numbers Growth headline + Funnels scoreboard totals must use.
   */
  function fcPortfolioDevices(rows) {
    return {
      open: fcCountStep(rows, "open").devices,
      trial: fcCountStep(rows, "trial").devices,
      value: fcCountStep(rows, "value").devices,
      paying: fcCountStep(rows, "paying").devices,
      trial_converted: fcCountStep(rows, "trial_converted").devices,
      checkout_started: fcCountStep(rows, "checkout_started").devices,
      paywall_viewed: fcCountStep(rows, "paywall_viewed").devices,
      opensByApp: fcOpensByApp(rows),
      checkout: fcCheckoutHealth(rows),
    };
  }

  /**
   * Per-app step counts for Funnels panes — unique devices per step.
   * people/sessions kept as aliases so existing Funnels UI keeps working.
   */
  function fcCountsForApp(appRows, appId, steps) {
    return (steps || []).map((step) => {
      const c = fcCountStep(appRows, step.key, { appId });
      return {
        key: step.key,
        label: step.label,
        mean: step.mean || "",
        short: step.short || step.label.replace(/^[A-Z0-9b]+\s*·\s*/, ""),
        sideOf: step.sideOf || null,
        n: c.events,
        people: c.devices,
        sessions: c.deviceSet,
        events: c.events,
        devices: c.devices,
      };
    });
  }

  /**
   * Split devices seen in windowRows.
   * brand-new: first pulled row is inside the window.
   * returning-no-paywall: first pulled row predates the window, and no paywall row.
   * returning-got-paywall-didn't-buy: returning, saw paywall, no purchase / trial_converted.
   * returningBought is the remainder so the four counts add to the window device total.
   * historyRows should cover the lookback the page pulled; a short pull under-counts returning.
   */
  function fcSplitDevices(windowRows, historyRows, windowFrom) {
    const history = historyRows && historyRows.length ? historyRows : windowRows || [];
    const firstDay = new Map();
    const sawPaywall = new Set();
    const bought = new Set();
    for (const r of history) {
      const key = fcDeviceKey(r);
      if (!key) continue;
      const day = fcDayKeyEt(r.created);
      if (day && (!firstDay.has(key) || day < firstDay.get(key))) firstDay.set(key, day);
      const parsed = fcParseApp(r);
      if (!parsed) continue;
      if (fcEventMatch(parsed.event, "paywall_viewed", parsed.app)) sawPaywall.add(key);
      if (
        fcEventMatch(parsed.event, "paying", parsed.app) ||
        fcEventMatch(parsed.event, "trial_converted", parsed.app)
      ) {
        bought.add(key);
      }
    }
    const inWindow = new Set();
    for (const r of windowRows || []) {
      const key = fcDeviceKey(r);
      if (key) inWindow.add(key);
    }
    let brandNew = 0;
    let returningNoPaywall = 0;
    let returningPaywallNoBuy = 0;
    let returningBought = 0;
    for (const key of inWindow) {
      const first = firstDay.get(key) || "";
      const returning = !!(first && windowFrom && first < windowFrom);
      if (!returning) brandNew += 1;
      else if (!sawPaywall.has(key)) returningNoPaywall += 1;
      else if (!bought.has(key)) returningPaywallNoBuy += 1;
      else returningBought += 1;
    }
    return {
      brandNew,
      returningNoPaywall,
      returningPaywallNoBuy,
      returningBought,
      devices: inWindow.size,
    };
  }

  function fcSplitLabel(split) {
    const s = split || {};
    return (
      "Devices: brand-new " +
      (s.brandNew || 0) +
      " · returning, no paywall " +
      (s.returningNoPaywall || 0) +
      " · returning, saw paywall, didn't buy " +
      (s.returningPaywallNoBuy || 0) +
      " · returning, bought " +
      (s.returningBought || 0)
    );
  }

  /** Union of unique devices across per-app counts for one step key (portfolio total). */
  function fcUnionDevices(perAppCounts, stepKey) {
    const all = new Set();
    for (const { counts } of perAppCounts || []) {
      const c = (counts || []).find((x) => x.key === stepKey);
      if (c && c.sessions) c.sessions.forEach((s) => all.add(s));
    }
    return all.size;
  }

  global.FunnelCounts = {
    APPS: FC_APPS,
    dayKeyEt: fcDayKeyEt,
    deviceKey: fcDeviceKey,
    parseApp: fcParseApp,
    inWindow: fcInWindow,
    appPlatform: fcAppPlatform,
    eventMatch: fcEventMatch,
    secondKey: fcSecondKey,
    terminalClass: fcTerminalClass,
    detectBursts: fcDetectBursts,
    withoutBursts: fcWithoutBursts,
    countStep: fcCountStep,
    opensByApp: fcOpensByApp,
    checkoutHealth: fcCheckoutHealth,
    checkoutErrorReason: fcCheckoutErrorReason,
    portfolioDevices: fcPortfolioDevices,
    countsForApp: fcCountsForApp,
    splitDevices: fcSplitDevices,
    splitLabel: fcSplitLabel,
    unionDevices: fcUnionDevices,
    DEFINITION:
      "Unique devices (session_id, else id) that fired the step event in the selected inclusive ET calendar window. Raw event rows are .events and must be labeled if shown.",
  };
})(typeof window !== "undefined" ? window : globalThis);
