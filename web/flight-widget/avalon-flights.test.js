// Checks how the widget reads a flight list. Run: node --test web/flight-widget/avalon-flights.test.js
const test = require('node:test'), same = require('node:assert').strictEqual, throws = require('node:assert').throws;
const fs = require('node:fs'), path = require('node:path');
const { FORMAT, safeURL, videoFrom, readList, upcoming, whenText, seatText } = require('./avalon-flights.js');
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
  same(seatText(read({ title: 'A', status: 'cancelled' })[0]), 'Cancelled');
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
