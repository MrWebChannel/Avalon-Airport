// Avalon flight widget (build 45)
// Does: Shows an Airport's upcoming flights on any website, with an optional pop-up video.
// Use:  <avalon-flights src="https://.../flights.json"></avalon-flights>
//       <script async src="https://.../avalon-flights.js"></script>
// Everything it shows is public. It sets no cookies, counts no visitors and sends nothing back to Avalon.
// Text from the flight list is always shown as text, never run as code, and only https links are used.
(() => {
  'use strict';
  const FORMAT = 'avalon-flights/1';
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
  function readList(data, base) {
    if (!data || typeof data !== 'object' || data.format !== FORMAT || !Array.isArray(data.flights))
      throw new Error(`This isn't a flight list (its "format" should be "${FORMAT}").`);
    const airlines = new Map((Array.isArray(data.airlines) ? data.airlines : []).map(a => [words(a?.id), words(a?.name)]));
    const flights = data.flights.slice(0, MAX_FLIGHTS).filter(f => f && words(f.title)).map((f, i) => {
      let zone = words(f.timeZone, 60) || EVENTS_ZONE_FALLBACK;
      try { new Intl.DateTimeFormat('en', { timeZone: zone }); } catch { zone = EVENTS_ZONE_FALLBACK; }
      const left = Number.isInteger(f.seatsLeft) && f.seatsLeft >= 0 ? f.seatsLeft : null;
      return {
        id: words(f.id) || `flight-${i + 1}`, title: words(f.title, 140), description: words(f.description, 2000),
        airlineId: words(f.airlineId), airline: airlines.get(words(f.airlineId)) || '',
        start: when(f.start), end: when(f.end), zone, place: words(f.place), price: words(f.price, 60), left,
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

  /** "3 seats left", "Full", "Cancelled", or nothing worth saying. */
  const seatText = f => f.status === 'cancelled' ? 'Cancelled' : f.status === 'full' ? 'Full'
    : f.left !== null && f.left <= 10 ? `${f.left} seat${f.left === 1 ? '' : 's'} left` : '';

  const tools = { FORMAT, safeURL, when, videoFrom, readList, upcoming, whenText, seatText };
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
h3{font-size:1.25em;line-height:1.2;margin:0;overflow-wrap:anywhere}
h3 button{padding:0;border:0;background:none;color:inherit;text-align:start;font-weight:inherit}
h3 button:hover{text-decoration:underline;text-underline-offset:.15em}
p{margin:0}.more{display:-webkit-box;-webkit-line-clamp:3;-webkit-box-orient:vertical;overflow:hidden}
.foot{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:.6em;margin-top:auto;padding-top:.7em}
.price{font-weight:700}.seats{font-size:.92em}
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
    'image', 'heading', 'button', 'popup', 'filter', 'limit', 'airline', 'badge', 'lang'];

  class AvalonFlights extends HTMLElement {
    static observedAttributes = SETTINGS;
    static tools = tools;
    #root = this.attachShadow({ mode: 'open' });
    #list = null; #problem = ''; #turn = 0; #pick = ''; #queued = false;

    connectedCallback() {
      // The flight list may sit inside the tag, so wait until the page has finished arriving.
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', () => this.#load(), { once: true });
      else this.#load();
    }
    attributeChangedCallback(name, before, after) {
      if (before === after || !this.isConnected) return;
      if (name === 'src') this.#load(); else this.#later();
    }
    /** Give it a flight list directly, instead of an address. */
    set data(value) { this.#turn++; this.#take(value, document.baseURI); }

    /** Fetches the list from `src`, or reads the one written inside the tag. */
    async #load() {
      const turn = ++this.#turn;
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
        } else data = JSON.parse(inside.textContent);
        if (turn === this.#turn) this.#take(data, base);
      } catch (error) {
        if (turn !== this.#turn) return;
        console.warn('Avalon flights:', error.message);
        this.#problem = "Flights couldn't be loaded. Please try again later.";
        this.#later();
      }
    }
    #take(data, base) {
      try { this.#list = readList(data, base); this.#problem = ''; }
      catch (error) { console.warn('Avalon flights:', error.message); this.#problem = "Flights couldn't be loaded. Please try again later."; }
      this.#later();
    }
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
      const wrap = el('div', { class: 'wrap', part: 'wrap' });
      this.#look(wrap);
      const heading = this.getAttribute('heading');
      if (heading !== '') wrap.append(el('h2', { part: 'heading' }, heading ?? (this.#list?.airport ? `Upcoming flights from ${this.#list.airport}` : 'Upcoming flights')));
      if (this.#problem) wrap.append(el('p', { class: 'note', role: 'status' }, this.#problem));
      else if (this.#list) this.#fill(wrap);
      if (!this.#is('badge', 'off')) wrap.append(el('p', { class: 'by' }, 'Flight board by Avalon Airport'));
      this.#root.replaceChildren(el('style', {}, STYLE), wrap);
    }

    #fill(wrap) {
      const lang = this.#lang();
      let flights = upcoming(this.#list.flights);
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
    #title(f) {
      return el('h3', {}, this.#is('popup', 'off') ? f.title : el('button', { type: 'button', 'aria-haspopup': 'dialog', onclick: () => this.#open(f) }, f.title));
    }
    #book(f) {
      return f.url && f.status === 'open'
        ? el('a', { class: 'go', part: 'button', href: f.url, target: '_blank', rel: 'noopener', 'aria-label': `${f.button || this.getAttribute('button') || 'Book'}: ${f.title}` }, f.button || this.getAttribute('button') || 'Book') : null;
    }
    #foot(f) {
      const facts = [f.price && el('span', { class: 'price' }, f.price), seatText(f) && el('span', { class: 'seats' }, seatText(f))].filter(Boolean);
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
        el('div', { class: 'body' }, el('p', { class: 'time' }, whenText(f, lang)), this.#title(f),
          f.airline || f.place ? el('p', {}, [f.airline, f.place].filter(Boolean).join(' \u00b7 ')) : null,
          f.description ? el('p', { class: 'more' }, f.description) : null, this.#foot(f)));
    }
    #row(f, lang) {
      return el('li', { class: `row${f.status === 'cancelled' ? ' off' : ''}`, part: 'flight' }, el('p', { class: 'time' }, whenText(f, lang)),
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
      const box = el('dialog', { 'aria-label': f.title },
        el('div', { class: 'close' }, el('button', { type: 'button', 'aria-label': 'Close', onclick: () => box.close() }, '\u00d7')),
        el('div', { class: 'screen' }, screen),
        el('div', { class: 'full' }, el('h3', {}, f.title), el('p', { class: 'time' }, whenText(f, this.#lang())),
          f.airline || f.place ? el('p', {}, [f.airline, f.place].filter(Boolean).join(' \u00b7 ')) : null,
          f.description ? el('p', { class: 'text' }, f.description) : null, out, this.#foot(f)));
      box.addEventListener('click', event => { if (event.target === box) box.close(); });
      box.addEventListener('close', () => box.remove());
      this.#root.querySelector('.wrap').append(box);
      box.showModal();
      if (screen.localName === 'video') screen.play().catch(() => {});
    }
  }
  customElements.define('avalon-flights', AvalonFlights);
})();
