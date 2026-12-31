// Checks how the widget reads a flight list. Run: node --test web/flight-widget/avalon-flights.test.js
const test = require('node:test'), same = require('node:assert').strictEqual, throws = require('node:assert').throws;
const fs = require('node:fs'), path = require('node:path');
const { FORMAT, safeURL, videoFrom, readList, upcoming, whenText, seatText, boardState, countdown, CHANGES, bookingURL } = require('./avalon-flights.js');
const BASE = 'https://site.example/flights.json';
const read = (...flights) => readList({ format: FORMAT, flights }, BASE).flights;

test('only https addresses are used', () => {
  for (const bad of ['javascript:alert(1)', 'data:text/html,x', 'http://a.com', 'http://localhost.evil.com', 'http://notlocalhost', 'file:///etc', '', null, {}]) same(safeURL(bad, BASE), '');
  same(safeURL('a.jpg', BASE), 'https://site.example/a.jpg');
});
test('videos come only from YouTube, Vimeo or a video file', () => {
  for (const u of ['https://youtu.be/dQw4w9WgXcQ', 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=3', 'https://youtube.com/shorts/dQw4w9WgXcQ'])
    same(new URL(videoFrom(u, BASE).src).pathname, '/embed/dQw4w9WgXcQ');
  same(new URL(videoFrom('https://vimeo.com/123456/abc123', BASE).src).searchParams.get('h'), 'abc123');
  same(videoFrom('clip.mp4', BASE).kind, 'file');
  for (const u of ['https://youtube.com.evil.com/watch?v=dQw4w9WgXcQ', 'https://evil.com/page', 'https://youtu.be/"><script>']) same(videoFrom(u, BASE), null);
});
test('past flights go, soonest is first, undated is last', () => {
  const now = new Date('2027-01-10T12:00:00Z');
  const list = read({ title: 'Any time' }, { title: 'Later', start: '2027-03-01T10:00:00Z' }, { title: 'Over', start: '2027-01-09T10:00:00Z' },
    { title: 'Under way', start: '2027-01-10T11:00:00Z', end: '2027-01-10T13:00:00Z' });
  same(upcoming(list, now).map(f => f.title).join(), 'Under way,Later,Any time');
});
test('times show in the flight\'s own time zone', () => {
  const [f] = read({ title: 'A', start: '2099-07-10T16:15:00Z', timeZone: 'America/Los_Angeles' });
  same(/9:15\sAM PDT/.test(whenText(f, 'en-US')), true);
});
test('no seats means full; a cancelled flight says so', () => {
  same(seatText(read({ title: 'A', seatsLeft: 0, status: 'open' })[0]), 'Full');
  same(seatText(read({ title: 'A', seatsLeft: 1 })[0]), '1 seat left');
  same(seatText(read({ title: 'A', status: 'cancelled' })[0]), '');
  same(boardState(read({ title: 'A', status: 'cancelled' })[0])[1], 'Cancelled');
});
test('a private flight is never shown, and Stripe hears which flight was paid', () => {
  same(read({ title: 'A', visibility: 'private' }, { title: 'B', visibility: 'public' }).map(f => f.title).join(), 'B');
  same(bookingURL({ id: 'F-1', url: 'https://buy.stripe.com/test_1?locale=en' }), 'https://buy.stripe.com/test_1?locale=en&client_reference_id=web_F-1');
  same(bookingURL({ id: 'F-1', url: 'https://buy.stripe.com.evil.example/1' }), 'https://buy.stripe.com.evil.example/1'); same(bookingURL({ id: 'a b', url: 'https://buy.stripe.com/1' }), 'https://buy.stripe.com/1');
});
test('the board follows the clock, the same as in the app', () => {
  const now = new Date('2027-01-15T08:00:00Z'), at = m => new Date(+now + m * 60000);
  const plan = { title: 'Hike', start: '2027-01-17T08:00:00Z', end: '2027-01-17T09:00:00Z', boardingMinutes: 30 };
  let [f] = read(plan);
  const says = m => `${boardState(f, at(m))?.[1]}|${countdown(f, at(m))}`;
  same(says(0), 'On time|Boards in 1 day 23 hours'); same(says(2880 - 30 - 310), 'On time|Boards in 5 hours 10 min'); same(says(2880 - 42), 'On time|Boards in 12 min');
  same(says(2880 - 30), 'Boarding|'); same(says(2880), 'Under way|'); same(upcoming([f], at(2940)).length, 0);
  [f] = read({ ...plan, delayedTo: '2027-01-17T10:00:00Z' });
  same(says(0), 'Delayed|Boards in 2 days 1 hour'); same(says(2880), 'Delayed|Boards in 1 hour 30 min');
  same(+f.was.date, Date.parse(plan.start)); same(upcoming([f], at(2999)).length, 1); same(upcoming([f], at(3060)).length, 0);
  [f] = read({ ...plan, delayedTo: '2027-01-17T07:00:00Z' }); same(says(0), 'On time|Boards in 1 day 23 hours', 'an earlier "delay" is ignored');
  same(boardState(read({ title: 'Course' })[0]), null); same(countdown(read({ title: 'x', start: '2027-01-15T08:12:05Z' })[0], now, true), 'Starts in 12 min 5 s');
  same(seatText(read({ title: 'x', seats: 20, seatsLeft: 8 })[0]), '8 of 20 seats left'); same(read({ title: 'x', seats: 5, seatsLeft: 8 })[0].total, null);
  same(countdown(read({ title: 'x', start: '2027-01-16T08:00:00Z' })[0], now), 'Starts in 1 day');
});
test('one website can change wording, never times or cancellations', () => {
  const list = { format: FORMAT, flights: [{ id: '1', title: 'Hike', price: '$45', start: '2099-01-01T10:00:00Z', status: 'cancelled' }, { id: '2', title: 'Walk' }] };
  const changes = { format: CHANGES, flights: [{ id: '1', title: 'Members hike', status: 'open', start: '2098-01-01T10:00:00Z', delayedTo: '2099-01-02T10:00:00Z', url: 'javascript:alert(1)' }, { id: '2', hidden: true }, null] };
  const { flights } = readList(list, BASE, changes);
  same(flights.length, 1); same(flights[0].title, 'Members hike'); same(flights[0].price, '$45'); same(flights[0].status, 'cancelled'); same(flights[0].url, '');
  same(flights[0].start.date.getUTCFullYear(), 2099); same(flights[0].was, null);
  same(readList(list, BASE, { format: 'other', flights: [{ id: '2', hidden: true }] }).flights.length, 2);
});
test('damaged lists are refused and damaged flights skipped', () => {
  throws(() => readList({ flights: [] }, BASE)); throws(() => readList(null, BASE));
  same(read(null, { description: 'no title' }, { title: 'Good', timeZone: 'Mars/Base', start: 'nonsense' }).length, 1);
});
test('the sample is a good list, and the script is plain characters', () => {
  const at = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
  same(readList(JSON.parse(at('flights.sample.json')), BASE).flights.length, 3);
  same(/[^\x00-\x7f]/.test(at('avalon-flights.js')), false);
});
