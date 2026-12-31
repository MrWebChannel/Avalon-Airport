// Run: node --test supabase/functions/stripe-webhook/notice.test.mjs
import test from 'node:test'; import assert from 'node:assert'; import { createHmac } from 'node:crypto';
import { isGenuine, meaning, fingerprint } from './notice.js';
const secret = 'whsec_test', now = 1_800_000_000_000, t = now / 1000, body = '{"id":"evt_1"}';
const sign = (b = body, s = secret, at = t) => createHmac('sha256', s).update(`${at}.${b}`).digest('hex');
const ticket = 'a'.repeat(64);
const paid = (over = {}, event = {}) => ({ type: 'checkout.session.completed', livemode: false, ...event,
  data: { object: { id: 'cs_1', payment_intent: 'pi_1', payment_status: 'paid', client_reference_id: `${ticket}_F-1`, customer_details: { email: 'pia@example.com', name: 'Pia' }, amount_total: 4500, ...over } } });

test('only a fresh notice signed with this secret is genuine', async () => {
  assert(await isGenuine(body, `t=${t},v1=${sign()}`, secret, now));
  assert(await isGenuine(body, `t=${t},v1=${'0'.repeat(64)},v1=${sign()}`, secret, now), 'while a secret is being replaced Stripe sends two');
  for (const bad of [`t=${t},v1=${sign(body, 'whsec_other')}`, `t=${t},v1=${sign('{"id":"evt_2"}')}`, `t=${t}`, `v1=${sign()}`, '', null, `t=${t},v0=${sign()}`, `t=${t - 301},v1=${sign(body, secret, t - 301)}`])
    assert.equal(await isGenuine(body, bad, secret, now), false, String(bad));
  assert.equal(await isGenuine(body, `t=${t},v1=${sign(body, '')}`, '', now), false, 'no secret, nothing accepted');
});
test('a payment keeps only fingerprints', async () => {
  const kept = await meaning(paid());
  assert.deepEqual(kept, { test: true, kind: 'paid', ticket, flight: 'F-1', payment: await fingerprint('pi_1') });
  assert(!/pia|4500|pi_1/i.test(JSON.stringify(kept)));
  assert.equal((await meaning(paid({}, { livemode: true }))).test, false);
});
test('not paid yet, or not an Avalon ticket, is nothing', async () => {
  assert.equal(await meaning(paid({ payment_status: 'unpaid' })), null);
  assert.equal((await meaning(paid({ payment_status: 'unpaid' }, { type: 'checkout.session.async_payment_succeeded' }))).kind, 'paid', 'a bank transfer that arrived later');
  assert.equal((await meaning(paid({ payment_status: 'no_payment_required', payment_intent: null }))).payment, await fingerprint('cs_1'), 'free');
  for (const ref of [null, 'x', ticket, 'A'.repeat(64) + '_F-1', ticket + '0_F-1', `${ticket}_`, `${ticket}_a b`, 'web_', `web_${'x'.repeat(65)}`]) assert.equal(await meaning(paid({ client_reference_id: ref })), null);
  for (const odd of [null, {}, { type: 'customer.created', data: { object: {} } }]) assert.equal(await meaning(odd), null);
});
test('someone who pays on a website takes a seat too', async () => {
  const kept = await meaning(paid({ client_reference_id: 'web_F-1' }));
  assert.equal(kept.ticket, null); assert.equal(kept.flight, 'F-1');
});
test('only a full refund ends a ticket', async () => {
  const refund = refunded => ({ type: 'charge.refunded', livemode: true, data: { object: { payment_intent: 'pi_1', refunded } } });
  assert.deepEqual(await meaning(refund(true)), { test: false, kind: 'refunded', ticket: null, flight: null, payment: await fingerprint('pi_1') });
  assert.equal(await meaning(refund(false)), null);
});
