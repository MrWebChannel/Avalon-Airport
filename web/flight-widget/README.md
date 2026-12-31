# Flight widget

Shows an Airport's upcoming flights on any website.

**The easy way:** open `index.html` (the adjusting page), set the look, edit your flights and press **Copy the code**. Paste it into an "HTML", "Embed" or "Custom code" block on your website.

**By hand:**

```html
<avalon-flights src="https://your-site.com/flights.json" layout="cards" accent="#ffc72c"></avalon-flights>
<script async src="https://cdn.jsdelivr.net/gh/MrWebChannel/Avalon-Airport@main/web/flight-widget/avalon-flights.js"></script>
```

That address follows `main`, and changes can take up to a day to reach websites. For paying customers, use a fixed version instead of `@main`, so an update can't change their site unannounced.

## Settings

| Setting | Values |
|---|---|
| `src` | Address of the flight list. Leave it out to keep the list inside the tag. |
| `layout` | `cards`, `list`, `board` |
| `size` | `small`, `medium`, `large` |
| `image` | `wide`, `square`, `tall`, `none` |
| `font`, `font-size` | A font your page has loaded; 12 to 28 |
| `accent`, `card`, `text`, `background` | Any CSS color |
| `corners` | 0 to 40 |
| `heading`, `button` | Your words. `heading=""` hides the heading. |
| `popup` | `off` to have no pop-up |
| `filter` | `on` to let visitors choose an airline |
| `airline` | Show one airline only (its id or name) |
| `limit` | Show at most this many |
| `status` | `off` hides on time, delayed and boarding. A cancelled flight always says so. |
| `countdown` | `off` hides "Boards in 3 days 4 hours" |
| `seats` | `off` hides seats left |
| `demo` | `on` plays a fast clock and simulated seats, with a label. Never for a real site. |
| `badge` | `off` hides "Flight board by Avalon Airport" |
| `lang` | Language for dates, such as `es` |

Designers can also style `avalon-flights::part(heading)`, `part(flight)`, `part(flights)`, `part(button)` and `part(wrap)`.

## Flight list

See `flights.sample.json` (sample dates, prices and video). Only `title` is required for a flight. Pictures, videos and booking links must be https. Videos: YouTube, Vimeo, or an `.mp4`, `.m4v`, `.mov` or `.webm` file. A list on another website must allow other sites to read it (CORS).

**Board fields:** `delayedTo` (the new starting time), `boardingMinutes` (how long before the start boarding opens), `status` (`open`, `full`, `cancelled`), `seats` and `seatsLeft`.

**Changes for one website:** with `src`, put `{"format":"avalon-flight-changes/1","flights":[{"id":"...","title":"..."},{"id":"...","hidden":true}]}` in a `<script type="application/json">` inside the tag. Only wording, price, pictures and links can change. Times, delays, seats and cancellations always come from the list.

**Everything in a flight list is public.** No guest names, private addresses or contact details.

## Limits

- In the app: Hub, an airport, **Flights on your website**. Publish there, and copy the code or the list's address (build 48). Websites follow within a few minutes.
- Seats left go down by themselves only for payments through the airport's connected Stripe. Otherwise whoever runs the airport changes the number.
- Some website builders allow custom code only on paid plans.
