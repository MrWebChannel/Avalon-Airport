// Avalon flight widget (build 51)
// Does: Shows an Airport's upcoming flights on any website, with an optional pop-up video.
// Use:  <avalon-flights src="https://.../flights.json"></avalon-flights>
//       <script async src="https://.../avalon-flights.js"></script>
// With src, the list is read again every two minutes, so delays and cancellations show by themselves.
// Everything it shows is public. It sets no cookies, counts no visitors and sends nothing back to Avalon.
// Text from the flight list is always shown as text, never run as code, and only https links are used.
(() => {
  'use strict';
  const FORMAT = 'avalon-flights/1';
  // Changes for one website, on top of a list that is pulled in. Only wording, links and pictures: times, delays,
  // seats and cancellations always come from the airport, so no website can say "on time" when it isn't.
  const CHANGES = 'avalon-flight-changes/1';
  const CHANGEABLE = ['title', 'description', 'place', 'price', 'image', 'imageAlt', 'video', 'url', 'button'];
  const READ_AGAIN = 120000, TICK = 1000;
  // The demo's clock: three hours before boarding, three minutes per second, and a seat gone every two seconds.
  const DEMO = { before: 180 * 60000, speed: 180, seatEvery: 2 };
  const MAX_FLIGHTS = 200;
  const DAY = /^(\d{4})-(\d\d)-(\d\d)$/;
  const EVENTS_ZONE_FALLBACK = undefined; // the visitor's own time zone

  // ---- Reading the flight list ------------------------------------------------------------

  /** One line of plain text, trimmed and kept to a sensible length. */
  const words = (value, max = 200) =>
    typeof value === 'string' || typeof value === 'number' ? String(value).trim().slice(0, max) : '';

  /** An https address, or '' for anything else. http is allowed only on your own computer, for testing. */
  function safeURL(value, base) {
    const text = words(value, 2000);
    if (!text) return '';
    try {
      const url = new URL(text, base);
      const local = url.hostname === '127.0.0.1' || /(^|\.)localhost$/.test(url.hostname);
      return url.protocol === 'https:' || (url.protocol === 'http:' && local) ? url.href : '';
    } catch { return ''; }
  }

  /** The booking link. On Stripe's own pages it also says which flight it is, so the airport's board loses a seat. */
  function bookingURL(f) {
    const url = new URL(f.url);
    if (['buy.stripe.com', 'book.stripe.com'].includes(url.hostname) && /^[A-Za-z0-9-]{1,64}$/.test(f.id)) url.searchParams.set('client_reference_id', `web_${f.id}`);
    return url.href;
  }

  /** A start or end time. A date alone means the whole day, wherever the visitor is. */
  function when(value) {
    const text = words(value, 40);
    const day = DAY.exec(text);
    const date = day ? new Date(+day[1], +day[2] - 1, +day[3]) : new Date(text);
    return text && !isNaN(date) ? { date, allDay: !!day } : null;
  }

  /** How to play a video: a file, YouTube or Vimeo. Null when the address isn't one of those. */
  function videoFrom(value, base) {
    const href = safeURL(value, base);
    if (!href) return null;
    const url = new URL(href);
    const host = url.hostname.replace(/^(www|m)\./, '');
    const parts = url.pathname.split('/').filter(Boolean);
    if (['youtube.com', 'youtu.be', 'youtube-nocookie.com'].includes(host)) {
      const id = host === 'youtu.be' ? parts[0]
        : url.searchParams.get('v') || (['shorts', 'embed', 'live'].includes(parts[0]) ? parts[1] : '');
      return /^[\w-]{11}$/.test(id || '')
        ? { kind: 'frame', site: 'YouTube', page: href, src: `https://www.youtube-nocookie.com/embed/${id}?autoplay=1&rel=0` } : null;
    }
    if (host === 'vimeo.com' || host === 'player.vimeo.com') {
      const at = parts.findIndex(p => /^\d+$/.test(p));
      if (at < 0) return null;
      const key = /^[0-9a-f]+$/i.test(parts[at + 1] || '') ? parts[at + 1] : url.searchParams.get('h');
      const extra = key && /^[0-9a-f]+$/i.test(key) ? `&h=${key}` : '';
      return { kind: 'frame', site: 'Vimeo', page: href, src: `https://player.vimeo.com/video/${parts[at]}?autoplay=1&dnt=1${extra}` };
    }
    return /\.(mp4|m4v|mov|webm)$/i.test(url.pathname) ? { kind: 'file', src: href } : null;
  }

  /** Turns a flight list into rows the widget can draw. Throws when it isn't a flight list. */
  function readList(data, base, changes) {
    if (!data || typeof data !== 'object' || data.format !== FORMAT || !Array.isArray(data.flights))
      throw new Error(`This isn't a flight list (its "format" should be "${FORMAT}").`);
    const airlines = new Map((Array.isArray(data.airlines) ? data.airlines : []).map(a => [words(a?.id), words(a?.name)]));
    const mine = new Map(changes?.format === CHANGES && Array.isArray(changes.flights) ? changes.flights.map(c => [words(c?.id), c]) : []);
    const flights = data.flights.slice(0, MAX_FLIGHTS).filter(f => f && words(f.title) && f.visibility !== 'private').map(f => {
      const change = mine.get(words(f.id));
      if (!change) return f;
      const own = Object.fromEntries(CHANGEABLE.filter(k => words(change[k])).map(k => [k, change[k]]));
      return change.hidden === true ? null : { ...f, ...own };
    }).filter(Boolean).map((f, i) => {
      let zone = words(f.timeZone, 60) || EVENTS_ZONE_FALLBACK;
      try { new Intl.DateTimeFormat('en', { timeZone: zone }); } catch { zone = EVENTS_ZONE_FALLBACK; }
      const planned = when(f.start), later = when(f.delayedTo), ends = when(f.end);
      const late = planned && later && !planned.allDay && later.date > planned.date;
      const moved = late ? later.date - planned.date : 0;
      const left = Number.isInteger(f.seatsLeft) && f.seatsLeft >= 0 ? f.seatsLeft : null;
      return {
        id: words(f.id) || `flight-${i + 1}`, title: words(f.title, 140), description: words(f.description, 2000),
        total: Number.isInteger(f.seats) && f.seats > 0 && left !== null && left <= f.seats ? f.seats : null,
        airlineId: words(f.airlineId), airline: airlines.get(words(f.airlineId)) || '',
        start: late ? later : planned, end: ends && moved ? { date: new Date(+ends.date + moved), allDay: ends.allDay } : ends, zone,
        was: late ? planned : null, boarding: Math.min(1440, Math.max(0, Math.floor(Number(f.boardingMinutes)) || 0)), place: words(f.place), price: words(f.price, 60), left,
        status: ['open', 'full', 'cancelled'].includes(f.status) ? (f.status === 'open' && left === 0 ? 'full' : f.status) : (left === 0 ? 'full' : 'open'),
        image: safeURL(f.image, base), imageAlt: words(f.imageAlt), video: videoFrom(f.video, base),
        url: safeURL(f.url, base), button: words(f.button, 40)
      };
    });
    return { airport: words(data.airport?.name), summary: words(data.airport?.summary), airlines, flights };
  }

  /** What is still ahead: soonest first, then flights without a date (start any time). */
  function upcoming(flights, now = new Date()) {
    const over = f => {
      if (!f.start) return false;
      const last = f.end || f.start;
      const until = last.allDay ? new Date(last.date.getFullYear(), last.date.getMonth(), last.date.getDate() + 1) : last.date;
      return until <= now;
    };
    return flights.filter(f => !over(f)).sort((a, b) => (a.start?.date ?? Infinity) - (b.start?.date ?? Infinity));
  }

  /** "Tue, Jan 12, 6:30 - 8:00 PM PST", in the flight's own time zone. */
  function whenText(f, lang) {
    if (!f.start) return 'Start any time';
    const day = { weekday: 'short', month: 'short', day: 'numeric' };
    if (f.start.date.getFullYear() !== new Date().getFullYear()) day.year = 'numeric';
    const show = f.start.allDay ? day : { ...day, hour: 'numeric', minute: '2-digit', timeZone: f.zone, timeZoneName: 'short' };
    const format = new Intl.DateTimeFormat(lang, show);
    return f.end && f.end.date > f.start.date && f.end.allDay === f.start.allDay
      ? format.formatRange(f.start.date, f.end.date) : format.format(f.start.date);
  }

  /** What the board says right now, worked out from the times. */
  function boardState(f, now = new Date()) {
    if (f.status === 'cancelled') return ['cancelled', 'Cancelled'];
    if (!f.start || f.start.allDay) return null;
    if (now >= f.start.date) return ['boarding', 'Under way'];
    if (now >= f.start.date - f.boarding * 60000) return ['boarding', 'Boarding'];
    return f.was ? ['delayed', 'Delayed'] : ['ontime', 'On time'];
  }

  /** "Boards in 3 days 4 hours", or '' when there is nothing to wait for. */
  function countdown(f, now = new Date(), bySecond = false) {
    const state = boardState(f, now)?.[0];
    if (state !== 'ontime' && state !== 'delayed') return '';
    const seconds = Math.max(0, Math.floor((f.start.date - f.boarding * 60000 - now) / 1000)), minutes = Math.floor(seconds / 60);
    const days = Math.floor(minutes / 1440), hours = Math.floor(minutes / 60) % 24, count = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;
    const length = days > 0 ? count(days, 'day') + (hours ? ` ${count(hours, 'hour')}` : '')
      : hours > 0 ? count(hours, 'hour') + (minutes % 60 ? ` ${minutes % 60} min` : '')
      : bySecond ? `${minutes ? `${minutes} min ` : ''}${seconds % 60} s` : minutes > 0 ? `${minutes} min` : 'less than a minute';
    return `${f.boarding ? 'Boards' : 'Starts'} in ${length}`;
  }

  /** "3 seats left", "Full", "Cancelled", or nothing worth saying. */
  const seatText = f => f.status === 'cancelled' ? '' : f.status === 'full' ? 'Full'
    : f.total ? `${f.left} of ${f.total} seats left`
    : f.left !== null && f.left <= 10 ? `${f.left} seat${f.left === 1 ? '' : 's'} left` : '';

  const tools = { bookingURL, FORMAT, CHANGES, CHANGEABLE, boardState, countdown, safeURL, when, videoFrom, readList, upcoming, whenText, seatText };
  if (typeof module === 'object' && module.exports) { module.exports = tools; return; }
  if (customElements.get('avalon-flights')) return;

  // ---- Drawing ----------------------------------------------------------------------------

  /** Makes an element. Strings become text, so nothing in a flight list can run. */
  function el(name, props = {}, ...children) {
    const node = document.createElement(name);
    for (const [key, value] of Object.entries(props)) {
      if (value === null || value === undefined || value === false) continue;
      if (key.startsWith('on')) node.addEventListener(key.slice(2), value);
      else node.setAttribute(key, value === true ? '' : value);
    }
    node.append(...children.filter(c => c !== null && c !== undefined && c !== ''));
    return node;
  }

  /** The default picture: a runway at dusk in your accent colour. Each flight gets its own sun. */
  function runway(id) {
    let n = 7;
    for (const c of id) n = (n * 31 + c.charCodeAt(0)) % 9973;
    const NS = 'http://www.w3.org/2000/svg';
    const svg = document.createElementNS(NS, 'svg');
    const add = (name, attrs) => {
      const node = document.createElementNS(NS, name);
      for (const key in attrs) node.setAttribute(key, attrs[key]);
      svg.append(node);
    };
    for (const [k, v] of Object.entries({ viewBox: '0 0 320 180', preserveAspectRatio: 'xMidYMid slice', 'aria-hidden': 'true', class: 'art' })) svg.setAttribute(k, v);
    const x = 60 + n % 200, y = 58 + n % 38;
    add('rect', { width: 320, height: 180, fill: 'var(--accent)' });
    add('circle', { cx: x, cy: y, r: 58, fill: '#fff', opacity: .18 });
    add('circle', { cx: x, cy: y, r: 32, fill: '#fff', opacity: .75 });
    add('path', { d: `M0 112 L${50 + n % 50} ${88 + n % 14} L150 108 L${220 + n % 40} ${84 + n % 17} L320 110 V180 H0Z`, fill: '#10151c', opacity: .35 });
    add('rect', { y: 112, width: 320, height: 68, fill: '#10151c', opacity: .82 });
    add('path', { d: 'M152 112 H168 L246 180 H74Z', fill: '#2b323c' });
    for (const [t, h, w] of [[118, 5, 1.4], [129, 9, 2.4], [146, 13, 4], [167, 13, 6]]) add('rect', { x: 160 - w / 2, y: t, width: w, height: h, fill: '#fff' });
    for (const [t, d, r] of [[118, 15, 1], [128, 27, 1.5], [143, 44, 2.1], [163, 67, 3]]) for (const s of [-1, 1]) add('circle', { cx: 160 + s * d, cy: t, r, fill: '#ffe08a' });
    return svg;
  }

  const STYLE = `
:host{--accent:#ffc72c;--on-accent:#111;--card:#fff;--ink:#17191c;--page:transparent;--font:inherit;--size:16px;--round:12px;--min:270px;--pad:16px;
 display:block;container-type:inline-size;font-family:var(--font);font-size:var(--size);line-height:1.45;text-align:start}
:host([hidden]){display:none}
*{box-sizing:border-box;min-width:0}
[hidden]{display:none!important}
.wrap{background:var(--page);padding:var(--wrap,0);border-radius:var(--round)}
h2{font-size:1.6em;line-height:1.15;margin:0 0 .6em;text-wrap:balance}
.own h2,.own .note,.own .by{color:var(--ink)}
.filter{display:flex;flex-wrap:wrap;gap:.5em;margin:0 0 1em}
button,.go{font:inherit;cursor:pointer}
.filter button{min-height:44px;padding:.4em 1em;border:1px solid currentColor;border-radius:99px;background:none;color:inherit}
.own .filter{color:var(--ink)}
.filter button[aria-pressed=true]{background:var(--accent);color:var(--on-accent);border-color:var(--accent);font-weight:700}
ul{list-style:none;margin:0;padding:0;display:grid;gap:var(--pad)}
.cards{grid-template-columns:repeat(auto-fill,minmax(min(100%,var(--min)),1fr))}
.flight{display:flex;flex-direction:column;background:var(--card);color:var(--ink);border-radius:var(--round);overflow:hidden;box-shadow:0 0 0 1px color-mix(in srgb,var(--ink) 14%,transparent)}
.pic{position:relative;display:block;width:100%;padding:0;border:0;background:var(--accent);aspect-ratio:var(--shape,16/9);overflow:hidden;flex:none}
.pic img,.pic svg.art{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;display:block}
.play{position:absolute;inset:auto auto .7em .7em;display:flex;align-items:center;gap:.5em;padding:.35em .8em .35em .65em;border-radius:99px;background:#000c;color:#fff;font-size:.88em;font-weight:600}
.play::before{content:"";border:solid transparent;border-width:.4em 0 .4em .65em;border-left-color:#fff}
.body{display:flex;flex-direction:column;flex:1;gap:.35em;padding:var(--pad)}
.time{font-weight:700}
.state{display:flex;flex-wrap:wrap;align-items:center;gap:.2em .6em;font-size:.88em}
.pill{padding:.12em .7em;border-radius:99px;font-weight:700;color:#fff;background:#0b6b3a;white-space:nowrap}
.pill.delayed{background:#ffb300;color:#111}.pill.cancelled{background:#b3261e}.pill.boarding{background:#0b57c2}
h3{font-size:1.25em;line-height:1.2;margin:0;overflow-wrap:anywhere}
h3 button{padding:0;border:0;background:none;color:inherit;text-align:start;font-weight:inherit}
h3 button:hover{text-decoration:underline;text-underline-offset:.15em}
p{margin:0}.more{display:-webkit-box;-webkit-line-clamp:3;-webkit-box-orient:vertical;overflow:hidden}
.foot{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:.6em;margin-top:auto;padding-top:.7em}
.price{font-weight:700}.seats{font-size:.92em}
.meter{display:block;width:8.5em;max-width:100%;height:.45em;margin-top:.3em;border-radius:99px;background:color-mix(in srgb,var(--ink) 16%,transparent);overflow:hidden}
.meter i{display:block;height:100%;border-radius:99px;background:#1a8f52}.meter.low i{background:#e08600}
@media(prefers-reduced-motion:no-preference){.meter i{transition:width .5s}}
.demo{display:inline-block;margin:0 0 .8em;padding:.2em .8em;border-radius:6px;background:#111;color:#ffc72c;font-size:.88em;font-weight:700}
.go{display:inline-flex;align-items:center;justify-content:center;min-height:44px;padding:.4em 1.15em;border:0;border-radius:calc(var(--round)*.7);background:var(--accent);color:var(--on-accent);font-weight:700;text-decoration:none}
.go:hover{filter:brightness(1.07)}
.off h3,.off .time{text-decoration:line-through}
.note{margin:0;padding:1em 0}.by{margin:1em 0 0;font-size:.82em;opacity:.8}
:focus-visible{outline:3px solid var(--accent);outline-offset:2px;box-shadow:0 0 0 2px var(--ink)}
@container(min-width:600px){.list .flight{flex-direction:row}.list .pic{width:34%;aspect-ratio:auto;min-height:12em}}
.board{gap:0;border-radius:var(--round);overflow:hidden;background:var(--card);color:var(--ink)}
.board li+li{border-top:1px solid color-mix(in srgb,var(--ink) 18%,transparent)}
.row{display:grid;grid-template-columns:minmax(0,1fr) auto;gap:.2em 1em;align-items:center;padding:.8em var(--pad)}
.row .time{font-size:.92em}.row .foot{padding:0;margin:0;grid-column:2;grid-row:1/span 2}
@container(min-width:600px){.row{grid-template-columns:minmax(0,15em) minmax(0,1fr) auto}.row .foot{grid-column:3;grid-row:1;flex-wrap:nowrap}}
@container(max-width:420px){.row{grid-template-columns:minmax(0,1fr)}.row .foot{grid-column:1;grid-row:auto;justify-content:flex-start;padding-top:.4em}}
dialog{width:min(760px,calc(100vw - 24px));max-width:none;max-height:calc(100dvh - 24px);margin:auto;padding:0;border:0;border-radius:var(--round);background:var(--card);color:var(--ink);overflow:auto;font-family:var(--font);font-size:var(--size)}
dialog::backdrop{background:#000b}
.screen{position:relative;width:100%;aspect-ratio:16/9;background:#000;overflow:hidden}
.screen>*{position:absolute;inset:0;width:100%;height:100%;border:0;object-fit:cover}.screen video{object-fit:contain}
.close{position:sticky;top:0;z-index:1;display:flex;justify-content:flex-end;height:0}
.close button{margin:8px;width:44px;height:44px;flex:none;border:0;border-radius:50%;background:#000c;color:#fff;font-size:22px;line-height:1}
.full{display:grid;gap:.5em;padding:calc(var(--pad)*1.3)}.full h3{font-size:1.5em}.full .text{white-space:pre-line}
.full a.out{color:inherit}
@media(prefers-reduced-motion:no-preference){dialog[open]{animation:up .18s ease-out}@keyframes up{from{opacity:0;translate:0 12px}}}`;

  /** Lists every setting the tag understands. The adjusting page reads this too. */
  const SETTINGS = ['src', 'layout', 'size', 'font', 'font-size', 'accent', 'card', 'text', 'background', 'corners',
    'image', 'heading', 'button', 'popup', 'filter', 'limit', 'airline', 'badge', 'lang', 'status', 'countdown', 'seats', 'demo'];

  class AvalonFlights extends HTMLElement {
    static observedAttributes = SETTINGS;
    static tools = tools;
    #root = this.attachShadow({ mode: 'open' });
    #list = null; #problem = ''; #turn = 0; #pick = ''; #queued = false;
    #raw = null; #base = ''; #changes = null; #readAt = 0; #late = false; #waiting = false; #live = []; #timer = 0; #demo = null;

    connectedCallback() {
      // The flight list may sit inside the tag, so wait until the page has finished arriving.
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', () => this.#load(), { once: true });
      else this.#load();
      clearInterval(this.#timer);
      this.#timer = setInterval(() => this.#tick(), TICK);
    }
    disconnectedCallback() { clearInterval(this.#timer); }

    /** The clock everything goes by: the real one, or the demo's fast one. */
    #now() { return this.#demo ? new Date(this.#demo.clock + (Date.now() - this.#demo.began) * DEMO.speed) : new Date(); }
    /** Shows a day at the airport in about a minute. Always labelled, so it can't pass for real availability. */
    #startDemo() {
      this.#demo = null;
      if (!this.#raw) return;
      try { this.#list = readList(this.#raw, this.#base, this.#changes); } catch { return; }
      const first = this.#is('demo', 'on') && upcoming(this.#list.flights).find(f => f.start && !f.start.allDay && f.status === 'open');
      if (first) this.#demo = { first, began: Date.now(), clock: first.start.date - first.boarding * 60000 - DEMO.before, steps: 0 };
    }
    /** One demo second: now and then a seat goes, and after the first flight ends it starts again. */
    #demoStep() {
      const d = this.#demo;
      if (!upcoming([d.first], this.#now()).length) { this.#startDemo(); this.#calmly(); return; }
      const open = this.#list.flights.filter(f => f.status === 'open' && f.left > 0);
      if (++d.steps % DEMO.seatEvery || !open.length) return;
      const f = open[Math.floor(Math.random() * open.length)];
      if (--f.left === 0) { f.status = 'full'; this.#calmly(); }
    }

    /** Keeps the countdowns moving, and reads the list again while someone is looking. */
    #tick() {
      if (document.hidden) return;
      if (this.#demo) this.#demoStep();
      else if (this.getAttribute('src') && Date.now() - this.#readAt > READ_AGAIN) this.#load(true);
      const now = this.#now();
      // Something has ended, or a new list is waiting: draw again, unless that would interrupt someone.
      if (this.#waiting || this.#live.some(l => !upcoming([l.f], now).length)) { this.#calmly(); return; }
      for (const l of this.#live) l.show(now);
    }
    /** Draws again, but never while a pop-up is open or a button in here is in use. */
    #calmly() {
      if (this.#root.querySelector('dialog') || this.#root.activeElement) { this.#waiting = true; return; }
      this.#waiting = false; this.#later();
    }
    attributeChangedCallback(name, before, after) {
      if (before === after || !this.isConnected) return;
      if (name === 'demo') this.#startDemo();
      if (name === 'src') this.#load(); else this.#later();
    }
    /** Give it a flight list directly, instead of an address. */
    set data(value) { this.#turn++; this.#take(value, document.baseURI); }
    /** Changes for this website only, on top of the list. */
    set changes(value) { this.#changes = value; if (this.#raw) this.#take(this.#raw, this.#base); }

    /** Fetches the list from `src`, or reads the one written inside the tag. */
    async #load(again = false) {
      const turn = ++this.#turn;
      this.#readAt = Date.now();
      const src = this.getAttribute('src');
      const inside = this.querySelector('script[type="application/json"]');
      if (!src && !inside) { if (!this.#list) { this.#problem = 'No flight list yet.'; this.#later(); } return; }
      try {
        let data, base = document.baseURI;
        if (src) {
          base = safeURL(src, base);
          if (!base) throw new Error('The address of the flight list must start with https://.');
          const answer = await fetch(base, { credentials: 'omit' });
          if (!answer.ok) throw new Error(`The flight list answered ${answer.status}.`);
          data = await answer.json();
          if (inside && !again) try { this.#changes = JSON.parse(inside.textContent); } catch { console.warn('Avalon flights: the changes for this website could not be read.'); }
        } else data = JSON.parse(inside.textContent);
        if (turn !== this.#turn) return;
        const wasLate = this.#late;
        this.#late = false;
        if (again && !wasLate && JSON.stringify(data) === JSON.stringify(this.#raw)) return;
        this.#take(data, base, again);
      } catch (error) {
        if (turn !== this.#turn) return;
        console.warn('Avalon flights:', error.message);
        // The last list stays, but it says so: "on time" may no longer be true.
        if (again && this.#list) { if (!this.#late) { this.#late = true; this.#calmly(); } return; }
        this.#problem = "Flights couldn't be loaded. Please try again later.";
        this.#later();
      }
    }
    #take(data, base, again = false) {
      this.#raw = data; this.#base = base;
      try { this.#list = readList(data, base, this.#changes); this.#problem = ''; this.#fresh = new Date(); this.#startDemo(); }
      catch (error) { console.warn('Avalon flights:', error.message); this.#problem = "Flights couldn't be loaded. Please try again later."; }
      if (again) this.#calmly(); else this.#later();
    }
    #fresh = null;
    /** Several changes in a row make one drawing. */
    #later() {
      if (this.#queued) return;
      this.#queued = true;
      queueMicrotask(() => { this.#queued = false; if (this.isConnected) this.#draw(); });
    }
    #is(name, value) { return (this.getAttribute(name) || '').toLowerCase() === value; }
    #lang() { try { return Intl.getCanonicalLocales(this.lang || document.documentElement.lang || [])[0]; } catch { return undefined; } }

    /** Colours, font and sizes. A value the browser doesn't understand is ignored. */
    #look(wrap) {
      const set = (name, value) => value && wrap.style.setProperty(name, value);
      const colour = name => { const v = this.getAttribute(name); return v && CSS.supports('color', v) ? v : ''; };
      const number = (name, low, high) => { const v = parseFloat(this.getAttribute(name)); return isNaN(v) ? '' : `${Math.min(high, Math.max(low, v))}px`; };
      const font = this.getAttribute('font');
      const page = colour('background');
      set('--accent', colour('accent')); set('--card', colour('card')); set('--ink', colour('text'));
      if (page && page !== 'transparent') { set('--page', page); set('--wrap', 'var(--pad)'); wrap.classList.add('own'); }
      if (font && CSS.supports('font-family', font)) set('--font', font);
      set('--size', number('font-size', 12, 28)); set('--round', number('corners', 0, 40));
      const size = { small: ['210px', '12px'], large: ['360px', '22px'] }[this.getAttribute('size')];
      if (size) { set('--min', size[0]); set('--pad', size[1]); }
      set('--shape', { square: '1/1', tall: '4/5' }[this.getAttribute('image')]);
      wrap.style.fontFamily = 'var(--font)'; wrap.style.fontSize = 'var(--size)';
      // Black or white lettering on the accent, whichever is easier to read.
      const pen = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
      pen.fillStyle = colour('accent') || '#ffc72c'; pen.fillRect(0, 0, 1, 1);
      const [r, g, b] = [...pen.getImageData(0, 0, 1, 1).data].map(c => (c /= 255) <= .04045 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4);
      set('--on-accent', .2126 * r + .7152 * g + .0722 * b > .179 ? '#111' : '#fff');
    }

    #draw() {
      this.#live = [];
      const wrap = el('div', { class: 'wrap', part: 'wrap' });
      this.#look(wrap);
      const heading = this.getAttribute('heading');
      if (heading !== '') wrap.append(el('h2', { part: 'heading' }, heading ?? (this.#list?.airport ? `Upcoming flights from ${this.#list.airport}` : 'Upcoming flights')));
      if (this.#demo) wrap.append(el('p', { class: 'demo' }, 'Demo: the clock runs fast and seats are simulated'));
      if (this.#problem) wrap.append(el('p', { class: 'note', role: 'status' }, this.#problem));
      else if (this.#list) this.#fill(wrap);
      if (this.#late && this.#fresh) wrap.append(el('p', { class: 'by', role: 'status' }, `Not updated since ${this.#fresh.toLocaleTimeString(this.#lang(), { hour: 'numeric', minute: '2-digit' })}. Times may have changed.`));
      if (!this.#is('badge', 'off')) wrap.append(el('p', { class: 'by' }, 'Flight board by Avalon Airport'));
      this.#root.replaceChildren(el('style', {}, STYLE), wrap);
    }

    #fill(wrap) {
      const lang = this.#lang();
      let flights = upcoming(this.#list.flights, this.#now());
      const only = this.getAttribute('airline');
      if (only) flights = flights.filter(f => f.airlineId === only || f.airline === only);
      const names = [...new Set(flights.map(f => f.airline).filter(Boolean))];
      if (!names.includes(this.#pick)) this.#pick = '';
      if (this.#is('filter', 'on') && names.length > 1) {
        const choose = name => () => { this.#pick = name; this.#draw(); this.#root.querySelector('.filter [aria-pressed=true]')?.focus(); };
        wrap.append(el('div', { class: 'filter', role: 'group', 'aria-label': 'Airline' },
          ...['', ...names].map(n => el('button', { type: 'button', 'aria-pressed': String(this.#pick === n), onclick: choose(n) }, n || 'All'))));
      }
      if (this.#pick) flights = flights.filter(f => f.airline === this.#pick);
      const limit = parseInt(this.getAttribute('limit'), 10);
      if (limit > 0) flights = flights.slice(0, limit);
      if (!flights.length) { wrap.append(el('p', { class: 'note' }, 'No upcoming flights right now.')); return; }
      const layout = ['list', 'board'].find(l => this.#is('layout', l)) || 'cards';
      wrap.append(el('ul', { class: layout, part: 'flights' }, ...flights.map(f => layout === 'board' ? this.#row(f, lang) : this.#card(f, lang))));
    }

    /** The flight's own picture, or the default one when there is none or it won't load. */
    #picture(f, alt = '') {
      if (!f.image) return runway(f.id);
      const img = el('img', { src: f.image, alt, loading: 'lazy', decoding: 'async', referrerpolicy: 'no-referrer' });
      img.addEventListener('error', () => img.replaceWith(runway(f.id)), { once: true });
      return img;
    }
    /** On time, delayed, boarding or cancelled, and how long until boarding. Kept up to date by #tick. */
    #state(f, lang) {
      const pill = el('span', { class: 'pill' }), wait = el('span', { class: 'wait' }), was = el('span');
      const line = el('p', { class: 'state', part: 'status' }, pill, wait, was);
      const l = { f, show: now => {
        // A cancellation always shows, even with the status turned off.
        let state = boardState(f, now);
        if (this.#is('status', 'off') && state?.[0] !== 'cancelled') state = null;
        pill.hidden = !state; pill.className = `pill ${state?.[0] ?? ''}`; if (pill.textContent !== (state?.[1] ?? '')) pill.textContent = state?.[1] ?? '';
        const left = this.#is('countdown', 'off') ? '' : countdown(f, now, true);
        if (wait.textContent !== left) wait.textContent = left;
        was.textContent = state && f.was && state[0] !== 'cancelled' ? `Was ${whenText({ ...f, start: f.was, end: null }, lang)}` : '';
        line.hidden = !pill.textContent && !wait.textContent && !was.textContent;
      } };
      l.show(this.#now()); this.#live.push(l);
      return line;
    }
    /** How many seats are left, with a bar that empties when the airport says how many there are. */
    #seats(f) {
      if (!seatText(f) || (this.#is('seats', 'off') && f.status !== 'full')) return null;
      const text = el('span'), bar = el('i'), meter = f.total && f.status === 'open' ? el('span', { class: 'meter', 'aria-hidden': 'true' }, bar) : null;
      this.#live.push({ f, show: () => {
        if (text.textContent !== seatText(f)) text.textContent = seatText(f);
        if (meter) { bar.style.width = `${f.left / f.total * 100}%`; meter.classList.toggle('low', f.left / f.total <= .25); }
      } });
      this.#live.at(-1).show();
      return el('span', { class: 'seats', part: 'seats' }, text, meter);
    }
    #title(f) {
      return el('h3', {}, this.#is('popup', 'off') ? f.title : el('button', { type: 'button', 'aria-haspopup': 'dialog', onclick: () => this.#open(f) }, f.title));
    }
    #book(f) {
      return f.url && f.status === 'open'
        ? el('a', { class: 'go', part: 'button', href: bookingURL(f), target: '_blank', rel: 'noopener', 'aria-label': `${f.button || this.getAttribute('button') || 'Book'}: ${f.title}` }, f.button || this.getAttribute('button') || 'Book') : null;
    }
    #foot(f) {
      const facts = [f.price && el('span', { class: 'price' }, f.price), this.#seats(f)].filter(Boolean);
      const book = this.#book(f);
      return facts.length || book ? el('div', { class: 'foot' }, ...facts, book) : null;
    }
    #card(f, lang) {
      const popup = !this.#is('popup', 'off');
      const inside = [this.#picture(f, f.imageAlt), popup && f.video ? el('span', { class: 'play' }, 'Watch video') : null];
      const pic = this.#is('image', 'none') ? null : popup
        ? el('button', { class: 'pic', type: 'button', 'aria-haspopup': 'dialog', 'aria-label': `${f.video ? 'Watch video' : 'More about'}: ${f.title}`, onclick: () => this.#open(f) }, ...inside)
        : el('div', { class: 'pic' }, ...inside);
      return el('li', { class: `flight${f.status === 'cancelled' ? ' off' : ''}`, part: 'flight' }, pic,
        el('div', { class: 'body' }, el('p', { class: 'time' }, whenText(f, lang)), this.#state(f, lang), this.#title(f),
          f.airline || f.place ? el('p', {}, [f.airline, f.place].filter(Boolean).join(' \u00b7 ')) : null,
          f.description ? el('p', { class: 'more' }, f.description) : null, this.#foot(f)));
    }
    #row(f, lang) {
      return el('li', { class: `row${f.status === 'cancelled' ? ' off' : ''}`, part: 'flight' }, el('div', {}, el('p', { class: 'time' }, whenText(f, lang)), this.#state(f, lang)),
        el('div', {}, this.#title(f), el('p', {}, [f.airline, f.place].filter(Boolean).join(' \u00b7 '))), this.#foot(f));
    }

    /** The pop-up. A video is fetched only now, when someone asks for it, and stops when the pop-up closes. */
    #open(f) {
      this.#root.querySelector('dialog')?.remove();
      let screen, out = null;
      if (f.video?.kind === 'file') {
        screen = el('video', { src: f.video.src, controls: true, playsinline: true, preload: 'metadata', 'aria-label': `Video: ${f.title}` });
        screen.addEventListener('error', () => screen.replaceWith(this.#picture(f)), { once: true });
      } else if (f.video) {
        screen = el('iframe', { src: f.video.src, title: `Video: ${f.title}`, allow: 'autoplay; encrypted-media; picture-in-picture; fullscreen', allowfullscreen: true,
          referrerpolicy: 'strict-origin-when-cross-origin', sandbox: 'allow-scripts allow-same-origin allow-presentation allow-popups' });
        out = el('a', { class: 'out', href: f.video.page, target: '_blank', rel: 'noopener' }, `Open the video on ${f.video.site}`);
      } else screen = this.#picture(f, f.imageAlt);
      const before = this.#live.length;
      const box = el('dialog', { 'aria-label': f.title },
        el('div', { class: 'close' }, el('button', { type: 'button', 'aria-label': 'Close', onclick: () => box.close() }, '\u00d7')),
        el('div', { class: 'screen' }, screen),
        el('div', { class: 'full' }, el('h3', {}, f.title), el('p', { class: 'time' }, whenText(f, this.#lang())), this.#state(f, this.#lang()),
          f.airline || f.place ? el('p', {}, [f.airline, f.place].filter(Boolean).join(' \u00b7 ')) : null,
          f.description ? el('p', { class: 'text' }, f.description) : null, out, this.#foot(f)));
      box.addEventListener('click', event => { if (event.target === box) box.close(); });
      const inBox = this.#live.slice(before);
      box.addEventListener('close', () => { box.remove(); this.#live = this.#live.filter(l => !inBox.includes(l)); });
      this.#root.querySelector('.wrap').append(box);
      box.showModal();
      if (screen.localName === 'video') screen.play().catch(() => {});
    }
  }
  customElements.define('avalon-flights', AvalonFlights);
})();
