// Avalon: Stripe tells us a ticket was paid or refunded (build 49).
// Each airport has its own Stripe account and its own address: .../stripe-webhook?account=<id>.
// Deploy with verify_jwt off: Stripe can't sign in, so its signature is checked here instead.
// There is no Stripe key in Avalon. The signing secret can only check notices; it can't move money or read an account.
import { isGenuine, meaning } from './notice.js';

const url = Deno.env.get('SUPABASE_URL');
/** The server's own key, given to every function by Supabase. */
const key = (() => {
  try { return JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') ?? '{}').default; } catch { return undefined; }
})() ?? Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');

/** Calls one database function. */
async function call(name, body) {
  const headers = { apikey: key, 'Content-Type': 'application/json' };
  if (key.startsWith('eyJ')) headers.Authorization = `Bearer ${key}`;
  const answer = await fetch(`${url}/rest/v1/rpc/${name}`, { method: 'POST', headers, body: JSON.stringify(body) });
  if (!answer.ok) throw new Error(`${name} answered ${answer.status}`);
  const text = await answer.text();
  return text ? JSON.parse(text) : null;
}

const say = (status, text) => new Response(text, { status });

Deno.serve(async request => {
  if (request.method !== 'POST') return say(405, 'Only Stripe uses this address');
  const account = new URL(request.url).searchParams.get('account') ?? '';
  if (!/^[0-9a-f-]{36}$/.test(account)) return say(400, 'Not accepted');
  try {
    const body = await request.text();
    if (body.length > 500_000) return say(400, 'Not accepted');
    // The same answer for an unknown account and a wrong signature, so nobody can look for accounts.
    const secret = await call('payment_secret', { p_account: account });
    if (!secret || !await isGenuine(body, request.headers.get('stripe-signature'), secret)) return say(400, 'Not accepted');
    const what = await meaning(JSON.parse(body));
    await call('payment_record', { p_account: account, p_kind: what?.kind ?? 'other', p_ticket: what?.ticket ?? null, p_payment: what?.payment ?? null, p_test: what?.test ?? null });
    return say(200, 'Received');
  } catch (error) {
    console.error('stripe-webhook:', error.message);   // never the notice itself
    return say(500, 'Try again');                       // Stripe sends it again later
  }
});
