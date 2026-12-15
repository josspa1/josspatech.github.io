/**
 * pb-keepawake — scheduled GET to PocketBase /api/health so the
 * PocketHost instance stays warm. Read-only; no secrets; no writes.
 */

const HEALTH_URL = 'https://josspatech.pockethost.io/api/health';

async function pingHealth(source: string): Promise<{ status: number; ms: number; ok: boolean }> {
  const t0 = Date.now();
  try {
    const res = await fetch(HEALTH_URL, { method: 'GET' });
    const ms = Date.now() - t0;
    const ok = res.ok;
    console.log(`pb-keepawake source=${source} status=${res.status} ms=${ms} ok=${ok}`);
    return { status: res.status, ms, ok };
  } catch (err) {
    const ms = Date.now() - t0;
    console.log(`pb-keepawake source=${source} status=0 ms=${ms} error=${String(err)}`);
    return { status: 0, ms, ok: false };
  }
}

export default {
  async scheduled(
    _controller: ScheduledController,
    _env: unknown,
    _ctx: ExecutionContext,
  ): Promise<void> {
    await pingHealth('cron');
  },

  async fetch(_request: Request): Promise<Response> {
    // Manual probe / smoke check — same GET as cron, no side effects beyond the health read.
    const result = await pingHealth('fetch');
    return new Response(
      JSON.stringify({ service: 'pb-keepawake', health: result }),
      { headers: { 'Content-Type': 'application/json' } },
    );
  },
};
