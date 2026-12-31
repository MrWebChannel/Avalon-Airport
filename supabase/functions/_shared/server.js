// Shared by Avalon's server functions: calling the database, and writing a public flight list.
const url = Deno.env.get('SUPABASE_URL');
/** The server's own key, given to every function by Supabase. Never leaves the server. */
const key = (() => {
  try { return JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') ?? '{}').default; } catch { return undefined; }
})() ?? Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
const own = () => key.startsWith('eyJ') ? { apikey: key, Authorization: `Bearer ${key}` } : { apikey: key };

/** A refusal from the database, in words for the person. */
export class Refused extends Error {}

/** Calls one database function, as the server or as the person whose headers are given. */
export async function call(name, body, person) {
  const answer = await fetch(`${url}/rest/v1/rpc/${name}`, { method: 'POST', headers: { ...(person ?? own()), 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const text = await answer.text();
  if (!answer.ok) {
    let said; try { said = JSON.parse(text); } catch { said = {}; }
    if (person && answer.status < 500) throw new Refused(said.message ?? 'Not allowed');
    throw new Error(`${name} answered ${answer.status} ${said.code ?? ''}`);
  }
  return text ? JSON.parse(text) : null;
}

/** Writes the public file as the database says it should be now, or removes it. */
export async function writeBoard(list) {
  const file = `${url}/storage/v1/object/flight-lists/${list}.json`;
  let done;
  // If a seat was sold while the file was being written, it is written again, so the last one is never an old one.
  for (let i = 0; i < 5; i++) {
    const [board] = await call('flight_board', { p_id: list }) ?? [];
    const version = board?.version ?? 'none';
    if (version === done) return;
    const answer = board
      ? await fetch(file, { method: 'POST', headers: { ...own(), 'Content-Type': 'application/json', 'x-upsert': 'true', 'cache-control': 'max-age=60' }, body: JSON.stringify(board.body) })
      : await fetch(file, { method: 'DELETE', headers: own() });
    await answer.body?.cancel();
    if (!answer.ok && !(!board && [400, 404].includes(answer.status))) throw new Error(`The public file answered ${answer.status}`);
    done = version;
  }
}
