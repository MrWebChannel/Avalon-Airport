// What a Stripe notice means for a ticket. No network and no database here, so it can be tested on its own.
//
// Kept: the ticket's fingerprint, which flight, a fingerprint of the payment (to match a later refund), and paid or refunded.
// Everything else Stripe sends (name, email, amount, card details) is dropped and never logged.

const encoder = new TextEncoder();
const hex = buffer => [...new Uint8Array(buffer)].map(b => b.toString(16).padStart(2, '0')).join('');

/** SHA-256 as text. */
export const fingerprint = async text => hex(await crypto.subtle.digest('SHA-256', encoder.encode(text)));

/** Compares without giving away how much matched. */
function same(a, b) {
  if (a.length !== b.length) return false;
  let different = 0;
  for (let i = 0; i < a.length; i++) different |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return different === 0;
}

/** True when Stripe signed exactly this text with this secret, within the last five minutes. */
export async function isGenuine(body, header, secret, now = Date.now()) {
  const parts = String(header ?? '').split(',').map(p => p.trim().split('='));
  const time = parts.find(([k]) => k === 't')?.[1];
  const signatures = parts.filter(([k]) => k === 'v1').map(([, v]) => v ?? '');
  if (!/^\d{1,12}$/.test(time ?? '') || !signatures.length || !secret || Math.abs(now / 1000 - Number(time)) > 300) return false;
  const key = await crypto.subtle.importKey('raw', encoder.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const expected = hex(await crypto.subtle.sign('HMAC', key, encoder.encode(`${time}.${body}`)));
  return signatures.some(s => same(s, expected));
}

/** Our mark on a payment: a ticket's fingerprint, or "web" for a website, then the flight. */
const MARK = /^(?:([0-9a-f]{64})|web)_([A-Za-z0-9-]{1,64})$/;

/** What to record, or null when the notice doesn't concern an Avalon ticket. */
export async function meaning(event) {
  const it = event?.data?.object;
  if (!it || typeof event.type !== 'string') return null;
  const base = { test: event.livemode !== true };
  if (event.type === 'checkout.session.completed' || event.type === 'checkout.session.async_payment_succeeded') {
    const paid = event.type === 'checkout.session.async_payment_succeeded' || ['paid', 'no_payment_required'].includes(it.payment_status);
    const payment = it.payment_intent ?? it.id;
    const mark = MARK.exec(it.client_reference_id ?? '');
    if (!paid || !mark || typeof payment !== 'string') return null;
    return { ...base, kind: 'paid', ticket: mark[1] ?? null, flight: mark[2], payment: await fingerprint(payment) };
  }
  // Only a full refund ends a ticket.
  if (event.type === 'charge.refunded' && it.refunded === true && typeof it.payment_intent === 'string')
    return { ...base, kind: 'refunded', ticket: null, flight: null, payment: await fingerprint(it.payment_intent) };
  return null;
}
