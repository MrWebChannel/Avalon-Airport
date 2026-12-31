// Avalon: Stripe tells us a ticket was paid or refunded (builds 49 and 51), and its seat is taken or given back.
// Each airport has its own Stripe account and its own address: .../stripe-webhook?account=<id>.
// Deploy with verify_jwt off: Stripe can't sign in, so its signature is checked here instead.
// There is no Stripe key in Avalon. The signing secret can only check notices; it can't move money or read an account.
import { isGenuine, meaning } from './notice.js';
import { call, writeBoard } from '../_shared/server.js';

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
    const list = await call('payment_record', { p_account: account, p_kind: what?.kind ?? 'other', p_ticket: what?.ticket ?? null, p_flight: what?.flight ?? null, p_payment: what?.payment ?? null, p_test: what?.test ?? null });
    // If the board can't be written, Stripe sends the notice again. The payment and its seat are never counted twice.
    if (list) await writeBoard(list);
    return say(200, 'Received');
  } catch (error) {
    console.error('stripe-webhook:', error.message);   // never the notice itself
    return say(500, 'Try again');                       // Stripe sends it again later
  }
});
