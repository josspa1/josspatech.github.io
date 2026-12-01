/**
 * Site analytics for josspatech.com (GitHub Pages).
 *
 * Include on any public HTML page:
 *   <script type="module" src="/scripts/heycatch-init.js"></script>
 *   <script src="/scripts/site-analytics-saas.js" defer></script>
 *
 * Optional override before this script:
 *   window.JOSSPATECH_ANALYTICS = { goatcounter, cloudflareToken, pocketbase: true|false }
 *
 * Records:
 *   - GoatCounter path = pathname + search + hash (UTMs + #hhh / #pbj / #cvc)
 *   - GoatCounter events for store outbound clicks (Play / TestFlight / App Store)
 *   - Cloudflare Web Analytics (path without hash by CF default; first load only)
 *   - PocketBase _site_visits (pageviews + outbound:* + click:* rows)
 *
 * 2026-12-01: visitor_id (persistent), locale, first_* touch, country (geo-stamp),
 * engaged_seconds on leave, data-track curated clicks.
 */
(function () {
  if (window.__JOSSPATECH_ANALYTICS_BOOTED) return;
  window.__JOSSPATECH_ANALYTICS_BOOTED = true;

  var DEFAULTS = {
    goatcounter: 'https://josspatech.goatcounter.com/count',
    cloudflareToken: 'c09b026e6da640a981afc2f3c5a470fd',
    pocketbase: true,
    pbUrl: 'https://josspatech.pockethost.io',
    visitCollection: '_site_visits',
    geoStampUrl: 'https://geo-stamp.morning-star-b5e0.workers.dev/',
  };

  var cfg = Object.assign({}, DEFAULTS, window.JOSSPATECH_ANALYTICS || {});
  var VISITOR_KEY = 'jt_visitor_id_v1';
  var FIRST_TOUCH_KEY = 'jt_first_touch_v1';
  var GEO_SESSION_KEY = 'jt_geo_country_v1';
  var lastVisitRecordId = null;
  var pageShownAt = Date.now();
  var engagedSent = false;

  function fullPath() {
    return (location.pathname + location.search + location.hash).slice(0, 400);
  }

  var HEYCATCH_CAMPAIGN_SOURCE = {
    f: 'facebook',
    t: 'tiktok',
    y: 'youtube',
    i: 'instagram',
    g: 'google',
    x: 'x',
    w: 'threads',
    r: 'reddit',
    l: 'linkedin',
    p: 'pinterest',
  };
  var SOURCE_REFERRER_URL = {
    facebook: 'https://www.facebook.com/',
    fb: 'https://www.facebook.com/',
    meta: 'https://www.facebook.com/',
    instagram: 'https://www.instagram.com/',
    ig: 'https://www.instagram.com/',
    tiktok: 'https://www.tiktok.com/',
    youtube: 'https://www.youtube.com/',
    twitter: 'https://x.com/',
    x: 'https://x.com/',
    threads: 'https://www.threads.net/',
    linkedin: 'https://www.linkedin.com/',
    reddit: 'https://www.reddit.com/',
    pinterest: 'https://www.pinterest.com/',
    producthunt: 'https://www.producthunt.com/',
    clockworks: 'https://clockworks/',
    google: 'https://www.google.com/',
  };

  function channelFromUtm(utmSource, utmCampaign, refParam) {
    var src = String(utmSource || '').toLowerCase();
    var camp = String(utmCampaign || '').toLowerCase();
    var refp = String(refParam || '').toLowerCase();
    if (src === 'heycatch' && HEYCATCH_CAMPAIGN_SOURCE[camp]) {
      return HEYCATCH_CAMPAIGN_SOURCE[camp];
    }
    if (SOURCE_REFERRER_URL[src]) return src === 'fb' ? 'facebook' : src === 'ig' ? 'instagram' : src;
    if (/clockworks/i.test(src)) return 'clockworks';
    if (/producthunt|product.?hunt/i.test(src) || /producthunt|product.?hunt/i.test(refp)) {
      return 'producthunt';
    }
    if (SOURCE_REFERRER_URL[refp]) return refp;
    if (HEYCATCH_CAMPAIGN_SOURCE[camp]) return HEYCATCH_CAMPAIGN_SOURCE[camp];
    return '';
  }

  function visitSourceMeta() {
    var params = new URLSearchParams(location.search || '');
    var utmSource = (params.get('utm_source') || '').slice(0, 80);
    var utmMedium = (params.get('utm_medium') || '').slice(0, 80);
    var utmCampaign = (params.get('utm_campaign') || '').slice(0, 80);
    var utmContent = (params.get('utm_content') || '').slice(0, 80);
    var refParam = (params.get('ref') || params.get('via') || '').slice(0, 80);
    var ref = document.referrer || '';
    var refHost = '';
    try {
      refHost = ref ? new URL(ref).hostname : '';
    } catch (e) {}
    var channel = channelFromUtm(utmSource, utmCampaign, refParam);
    var source;
    if (channel) {
      source = channel.slice(0, 40);
      if (!refHost || refHost === location.hostname) {
        try {
          refHost = new URL(SOURCE_REFERRER_URL[channel] || '').hostname || refHost;
        } catch (e2) {}
      }
    } else if (utmSource) {
      source = utmSource.slice(0, 40);
    } else if (refParam) {
      source = refParam.slice(0, 40);
    } else if (!refHost) source = 'direct';
    else if (refHost === location.hostname) source = 'internal';
    else if (/google|bing|duckduckgo|yahoo|ecosia|brave\.com|search\.|startpage/i.test(refHost))
      source = 'search';
    else if (
      /facebook|twitter|x\.com|instagram|linkedin|reddit|youtube|tiktok|pinterest|mastodon|threads/i.test(
        refHost
      )
    )
      source = 'social';
    else source = 'external';
    var utmTag = [utmSource || (refParam ? 'ref:' + refParam : ''), utmMedium, utmCampaign, utmContent]
      .filter(Boolean)
      .join('|')
      .slice(0, 200);
    return {
      source: source,
      refHost: refHost,
      ref: ref,
      utmTag: utmTag,
      channel: channel,
      utmSource: utmSource,
      utmMedium: utmMedium,
      utmCampaign: utmCampaign,
      utmContent: utmContent,
    };
  }

  function goatReferrer() {
    var meta = visitSourceMeta();
    var channel = meta.channel;
    if (channel && SOURCE_REFERRER_URL[channel]) return SOURCE_REFERRER_URL[channel];
    var docRef = document.referrer || '';
    try {
      if (docRef && new URL(docRef).hostname === location.hostname) return '';
    } catch (e) {}
    return docRef;
  }

  function isBotUa(ua) {
    return /bot|crawl|spider|slurp|scrapy|httpclient|python-requests|curl\/|wget|facebookexternalhit|preview|stackscope|semrush|ahrefs|bingpreview|yandex|duckduckbot|baiduspider|gptbot|claudebot|bytespider/i.test(
      ua || ''
    );
  }

  function sessionId() {
    var sid = sessionStorage.getItem('pbj_visit_sid');
    if (!sid) {
      sid = Math.random().toString(36).slice(2, 10) + Date.now().toString(36);
      sessionStorage.setItem('pbj_visit_sid', sid);
    }
    return sid;
  }

  function visitorId() {
    try {
      var id = localStorage.getItem(VISITOR_KEY);
      if (id && /^[a-z0-9_-]{8,64}$/i.test(id)) return id;
      id =
        'v_' +
        Math.random().toString(36).slice(2, 10) +
        Date.now().toString(36) +
        Math.random().toString(36).slice(2, 6);
      localStorage.setItem(VISITOR_KEY, id);
      return id;
    } catch (e) {
      return 'v_ephemeral_' + Math.random().toString(36).slice(2, 10);
    }
  }

  function firstTouchFields(meta) {
    var stored = null;
    try {
      var raw = localStorage.getItem(FIRST_TOUCH_KEY);
      if (raw) stored = JSON.parse(raw);
    } catch (e) {}
    if (stored && stored.first_source) {
      return {
        first_source: String(stored.first_source || '').slice(0, 40),
        first_medium: String(stored.first_medium || '').slice(0, 80),
        first_campaign: String(stored.first_campaign || '').slice(0, 80),
        first_content: String(stored.first_content || '').slice(0, 80),
      };
    }
    var touch = {
      first_source: String(meta.source || '').slice(0, 40),
      first_medium: String(meta.utmMedium || '').slice(0, 80),
      first_campaign: String(meta.utmCampaign || '').slice(0, 80),
      first_content: String(meta.utmContent || '').slice(0, 80),
    };
    try {
      localStorage.setItem(FIRST_TOUCH_KEY, JSON.stringify(touch));
    } catch (e2) {}
    return touch;
  }

  function cachedCountry() {
    try {
      return sessionStorage.getItem(GEO_SESSION_KEY) || '';
    } catch (e) {
      return '';
    }
  }

  function setCachedCountry(code) {
    try {
      if (code) sessionStorage.setItem(GEO_SESSION_KEY, String(code).slice(0, 2).toUpperCase());
    } catch (e) {}
  }

  function ensureCountry(cb) {
    var have = cachedCountry();
    if (have) {
      cb(have);
      return;
    }
    var url = cfg.geoStampUrl || DEFAULTS.geoStampUrl;
    if (!url) {
      cb('');
      return;
    }
    var done = false;
    function finish(code) {
      if (done) return;
      done = true;
      if (code) setCachedCountry(code);
      cb(code || '');
    }
    var timer = setTimeout(function () {
      finish('');
    }, 1200);
    try {
      fetch(url, { method: 'GET', mode: 'cors', credentials: 'omit' })
        .then(function (r) {
          return r.ok ? r.json() : {};
        })
        .then(function (j) {
          clearTimeout(timer);
          finish(j && j.country ? String(j.country) : '');
        })
        .catch(function () {
          clearTimeout(timer);
          finish('');
        });
    } catch (e) {
      clearTimeout(timer);
      finish('');
    }
  }

  function buildVisitPayload(page, extraRef, country) {
    var ua = navigator.userAgent || '';
    var meta = visitSourceMeta();
    var touch = firstTouchFields(meta);
    var refRaw =
      (meta.utmTag ? 'utm:' + meta.utmTag + ' | ' : '') +
      (extraRef ? extraRef + ' | ' : '') +
      meta.ref;
    var payload = {
      page: String(page || fullPath()).slice(0, 400),
      referrer_host: meta.refHost.slice(0, 120),
      referrer_raw: refRaw.slice(0, 500),
      user_agent: ua.slice(0, 300),
      session_id: sessionId(),
      source: meta.source,
      visitor_id: visitorId(),
      locale: String(navigator.language || '').slice(0, 32),
      first_source: touch.first_source,
      first_medium: touch.first_medium,
      first_campaign: touch.first_campaign,
      first_content: touch.first_content,
    };
    if (country) payload.country = String(country).slice(0, 2).toUpperCase();
    return payload;
  }

  function postPocketBase(page, extraRef) {
    if (cfg.pocketbase === false) return;
    try {
      var ua = navigator.userAgent || '';
      if (isBotUa(ua) && String(page || '').indexOf('outbound:') !== 0 && String(page || '').indexOf('click:') !== 0)
        return;
      var PB = cfg.pbUrl || DEFAULTS.pbUrl;
      var VISIT_COL = cfg.visitCollection || DEFAULTS.visitCollection;
      var url = PB + '/api/collections/' + VISIT_COL + '/records';

      function send(country) {
        var bodyObj = buildVisitPayload(page, extraRef, country);
        var body = JSON.stringify(bodyObj);
        fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: body,
          keepalive: true,
          mode: 'cors',
        })
          .then(function (r) {
            return r.ok ? r.json() : null;
          })
          .then(function (j) {
            if (j && j.id && String(page || '').indexOf('outbound:') !== 0 && String(page || '').indexOf('click:') !== 0) {
              lastVisitRecordId = j.id;
              pageShownAt = Date.now();
              engagedSent = false;
            }
          })
          .catch(function () {
            try {
              if (navigator.sendBeacon) {
                navigator.sendBeacon(url, new Blob([body], { type: 'text/plain;charset=UTF-8' }));
              }
            } catch (e2) {}
          });
      }

      ensureCountry(send);
    } catch (e) {}
  }

  function patchEngagedSeconds() {
    if (engagedSent || !lastVisitRecordId) return;
    engagedSent = true;
    try {
      var secs = Math.max(0, Math.round((Date.now() - pageShownAt) / 1000));
      if (secs < 1) return;
      var PB = cfg.pbUrl || DEFAULTS.pbUrl;
      var VISIT_COL = cfg.visitCollection || DEFAULTS.visitCollection;
      var url = PB + '/api/collections/' + VISIT_COL + '/records/' + encodeURIComponent(lastVisitRecordId);
      var body = JSON.stringify({ engaged_seconds: secs });
      fetch(url, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: body,
        keepalive: true,
        mode: 'cors',
      }).catch(function () {});
    } catch (e) {}
  }

  function postPocketBaseVisit() {
    postPocketBase(fullPath());
  }

  function countGoat(path, opts) {
    var p = path || fullPath();
    var o = opts || {};
    function tryCount() {
      try {
        if (window.goatcounter && typeof window.goatcounter.count === 'function') {
          var payload = { path: p };
          if (o.title) payload.title = o.title;
          if (o.event) payload.event = true;
          if (o.no_session) payload.no_session = true;
          window.goatcounter.count(payload);
          return true;
        }
      } catch (e) {}
      return false;
    }
    if (tryCount()) return;
    var n = 0;
    var t = setInterval(function () {
      if (tryCount() || ++n > 40) clearInterval(t);
    }, 50);
  }

  function classifyStoreHref(href) {
    try {
      var u = new URL(href, location.href);
      var host = (u.hostname || '').toLowerCase();
      var path = (u.pathname || '') + (u.search || '');
      if (host === 'play.google.com' || host.endsWith('.play.google.com')) {
        if (/handyhorology/i.test(path) || /handyhorology/i.test(u.href)) {
          return { event: 'outbound-play-hhh', title: 'Play Store · HHH' };
        }
        if (/pocketbudjet/i.test(path) || /pocketbudjet/i.test(u.href)) {
          return { event: 'outbound-play-pbj', title: 'Play Store · PBJ' };
        }
        if (/josspatech\.cts|curator/i.test(path) || /josspatech\.cts|curator/i.test(u.href)) {
          return { event: 'outbound-play-cvc', title: 'Play Store · CVC' };
        }
        if (/josspatech\.snip|unscribe/i.test(path) || /josspatech\.snip|unscribe/i.test(u.href)) {
          return { event: 'outbound-play-unscribe', title: 'Play Store · Unscribe' };
        }
        return { event: 'outbound-play', title: 'Play Store' };
      }
      if (host === 'testflight.apple.com') {
        return { event: 'outbound-testflight-hhh', title: 'TestFlight · HHH' };
      }
      if (host === 'apps.apple.com') {
        if (/handyhorology|6778570480|handy-horology/i.test(u.href)) {
          return { event: 'outbound-appstore-hhh', title: 'App Store · HHH' };
        }
        if (/pocketbudjet|pocket-budjet|6761077263/i.test(u.href)) {
          return { event: 'outbound-appstore-pbj', title: 'App Store · PBJ' };
        }
        if (/curator|6778571307/i.test(u.href)) {
          return { event: 'outbound-appstore-cvc', title: 'App Store · CVC' };
        }
        if (/unscribe|6823295613/i.test(u.href)) {
          return { event: 'outbound-appstore-unscribe', title: 'App Store · Unscribe' };
        }
        return { event: 'outbound-appstore', title: 'App Store' };
      }
    } catch (e) {}
    return null;
  }

  var _lastStoreTrack = { href: '', t: 0 };

  function trackStoreOutbound(info, href) {
    var now = Date.now();
    if (_lastStoreTrack.href === href && now - _lastStoreTrack.t < 1500) return;
    _lastStoreTrack = { href: href, t: now };
    countGoat(info.event, { title: info.title, event: true, no_session: true });
    postPocketBase('outbound:' + info.event, 'href:' + String(href || '').slice(0, 200) + ' | from:' + fullPath());
  }

  function trackClockworksOutbound(href) {
    var now = Date.now();
    if (_lastStoreTrack.href === href && now - _lastStoreTrack.t < 1500) return;
    _lastStoreTrack = { href: href, t: now };
    postPocketBase(
      'outbound:clockworks',
      'href:' + String(href || '').slice(0, 200) + ' | from:' + fullPath()
    );
  }

  function onStoreLinkIntent(e) {
    if (e.type === 'click' && e.button != null && e.button !== 0) return;
    if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    var el = e.target;
    if (!el || !el.closest) return;
    var a = el.closest('a[href]');
    if (!a || !a.href) return;
    var info = classifyStoreHref(a.href);
    if (info) {
      trackStoreOutbound(info, a.href);
      return;
    }
    try {
      var u = new URL(a.href, location.href);
      if (/(^|\.)clockworks\.com$/i.test(u.hostname || '')) {
        trackClockworksOutbound(a.href);
      }
    } catch (err) {}
  }

  function onCuratedTrackClick(e) {
    if (e.type === 'click' && e.button != null && e.button !== 0) return;
    var el = e.target;
    if (!el || !el.closest) return;
    var hit = el.closest('[data-track]');
    if (!hit) return;
    var name = hit.getAttribute('data-track');
    if (!name || !/^[a-z0-9_.:-]{1,64}$/i.test(name)) return;
    postPocketBase('click:' + name, 'from:' + fullPath());
  }

  document.addEventListener('pointerdown', onStoreLinkIntent, true);
  document.addEventListener('click', onStoreLinkIntent, true);
  document.addEventListener('click', onCuratedTrackClick, true);

  document.addEventListener('visibilitychange', function () {
    if (document.visibilityState === 'hidden') patchEngagedSeconds();
  });
  window.addEventListener('pagehide', patchEngagedSeconds);

  try {
    if (cfg.goatcounter && typeof cfg.goatcounter === 'string') {
      window.goatcounter = window.goatcounter || {};
      window.goatcounter.path = fullPath();
      window.goatcounter.referrer = goatReferrer;
      var g = document.createElement('script');
      g.async = true;
      g.dataset.goatcounter = cfg.goatcounter;
      g.src = '//gc.zgo.at/count.js';
      document.head.appendChild(g);
    }
  } catch (e) {}

  try {
    if (cfg.cloudflareToken && typeof cfg.cloudflareToken === 'string') {
      var c = document.createElement('script');
      c.defer = true;
      c.src = 'https://static.cloudflareinsights.com/beacon.min.js';
      c.setAttribute('data-cf-beacon', JSON.stringify({ token: cfg.cloudflareToken }));
      document.head.appendChild(c);
    }
  } catch (e) {}

  postPocketBaseVisit();

  var lastHashPath = fullPath();
  window.addEventListener('hashchange', function () {
    var next = fullPath();
    if (next === lastHashPath) return;
    patchEngagedSeconds();
    lastHashPath = next;
    countGoat(next);
    postPocketBaseVisit();
  });
})();
