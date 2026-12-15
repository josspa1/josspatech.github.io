/**
 * rc-webhook — receive RevenueCat webhooks, write money_events to PocketBase.
 * Auth: Authorization header must equal RC_WEBHOOK_AUTH secret.
 * Dedupe: rc_event_id unique.
 */

export interface Env {
  RC_WEBHOOK_AUTH?: string;
  PB_URL?: string;
  PB_ADMIN_EMAIL?: string;
  PB_ADMIN_PASSWORD?: string;
  PB_TOKEN?: string;
}

const PB_DEFAULT = 'https://josspatech.pockethost.io';

type RcEvent = {
  id?: string;
  type?: string;
  app_user_id?: string;
  product_id?: string;
  price?: number;
  currency?: string;
  event_timestamp_ms?: number;
  store?: string;
  period_type?: string;
};

/** Exported for the local mapping harness (PocketBase write stays stubbed there). */
export function mapEventType(t: string, periodType?: string): string {
  const x = String(t || '').toUpperCase();
  const pt = String(periodType || '').toUpperCase();
  // Trial starts arrive as INITIAL_PURCHASE with period_type TRIAL — record them
  // distinctly before the paid-conversion case so the ledger never conflates them.
  if (x.includes('INITIAL_PURCHASE') && pt === 'TRIAL') return 'trial_started';
  if (x.includes('INITIAL_PURCHASE') || x.includes('NON_RENEWING_PURCHASE')) return 'converted';
  if (x.includes('RENEWAL')) return 'renewed';
  if (x.includes('CANCELLATION') || x.includes('EXPIRATION')) return 'cancelled';
  if (x.includes('REFUND')) return 'refunded';
  return 'other';
}

function mapApp(productId: string, raw: string): string {
  const blob = (productId + ' ' + raw).toLowerCase();
  if (/handy|hhh|horology/.test(blob)) return 'hhh';
  if (/cvc|curator|cts/.test(blob)) return 'cvc';
  if (/pbj|pocketbudjet|pocket.?budget/.test(blob)) return 'pbj';
  if (/unscribe|snip/.test(blob)) return 'unscribe';
  return 'other';
}

async function pbAuth(env: Env): Promise<string | null> {
  if (env.PB_TOKEN) return env.PB_TOKEN;
  const email = env.PB_ADMIN_EMAIL;
  const password = env.PB_ADMIN_PASSWORD;
  if (!email || !password) return null;
  const base = env.PB_URL || PB_DEFAULT;
  const res = await fetch(`${base}/api/collections/_superusers/auth-with-password`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ identity: email, password }),
  });
  if (!res.ok) {
    // fallback older path
    const res2 = await fetch(`${base}/api/admins/auth-with-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ identity: email, password }),
    });
    if (!res2.ok) return null;
    const j2 = (await res2.json()) as { token?: string };
    return j2.token || null;
  }
  const j = (await res.json()) as { token?: string };
  return j.token || null;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method === 'GET') {
      return new Response(JSON.stringify({ service: 'rc-webhook', ok: true }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }
    if (request.method !== 'POST') {
      return new Response(JSON.stringify({ error: 'method_not_allowed' }), { status: 405 });
    }

    const expected = (env.RC_WEBHOOK_AUTH || '').trim();
    if (!expected) {
      return new Response(JSON.stringify({ error: 'auth_secret_not_configured' }), { status: 503 });
    }
    const auth = (request.headers.get('Authorization') || '').trim();
    if (auth !== expected && auth !== `Bearer ${expected}`) {
      return new Response(JSON.stringify({ error: 'unauthorized' }), { status: 401 });
    }

    let body: { event?: RcEvent; api_version?: string } = {};
    try {
      body = (await request.json()) as typeof body;
    } catch {
      return new Response(JSON.stringify({ error: 'bad_json' }), { status: 400 });
    }
    const ev = body.event || (body as unknown as RcEvent);
    const rcId = String(ev.id || '').slice(0, 120);
    if (!rcId) {
      return new Response(JSON.stringify({ error: 'missing_event_id' }), { status: 400 });
    }

    const token = await pbAuth(env);
    if (!token) {
      return new Response(JSON.stringify({ error: 'pb_auth_not_configured' }), { status: 503 });
    }

    const base = env.PB_URL || PB_DEFAULT;
    const productId = String(ev.product_id || '');
    const row = {
      app: mapApp(productId, JSON.stringify(ev).slice(0, 200)),
      event_type: mapEventType(String(ev.type || ''), ev.period_type),
      amount: typeof ev.price === 'number' ? ev.price : 0,
      currency: String(ev.currency || 'USD').slice(0, 8),
      rc_event_id: rcId,
      event_created: ev.event_timestamp_ms
        ? new Date(ev.event_timestamp_ms).toISOString()
        : new Date().toISOString(),
    };

    // Dedupe: try create; on unique conflict treat as ok
    const create = await fetch(`${base}/api/collections/money_events/records`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify(row),
    });
    if (create.ok) {
      return new Response(JSON.stringify({ ok: true, id: rcId }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    const text = await create.text().catch(() => '');
    if (create.status === 400 && /unique|rc_event_id/i.test(text)) {
      return new Response(JSON.stringify({ ok: true, deduped: true, id: rcId }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    return new Response(JSON.stringify({ error: 'pb_write_failed', status: create.status, detail: text.slice(0, 200) }), {
      status: 502,
      headers: { 'Content-Type': 'application/json' },
    });
  },
};
