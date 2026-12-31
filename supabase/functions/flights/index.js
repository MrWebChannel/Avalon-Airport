// Avalon: publishing an airport's flights (build 51). The app sends the list here with the person's own sign-in.
// The database decides (rights, public or private, seats); this only passes the question on and writes the public file.
import { call, writeBoard, Refused } from '../_shared/server.js';

const say = (status, message) => new Response(JSON.stringify({ message }), { status, headers: { 'Content-Type': 'application/json' } });

Deno.serve(async request => {
  if (request.method !== 'POST') return say(405, 'Only Avalon uses this address');
  const person = { apikey: request.headers.get('apikey') ?? '', Authorization: request.headers.get('Authorization') ?? '' };
  try {
    const text = await request.text();
    if (text.length > 400_000) return say(400, 'That list is too large');
    let asked; try { asked = JSON.parse(text); } catch { return say(400, 'That could not be read'); }
    const { action, list } = asked ?? {};
    if (!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(list ?? '')) return say(400, 'Which airport?');
    if (action === 'publish') await call('publish_put', { p_id: list, p_body: asked.body }, person);
    else if (action === 'remove') await call('publish_remove', { p_id: list }, person);
    else if (action === 'decide') await call('publish_decide', { p_id: list, p_name: asked.name, p_status: asked.status }, person);
    else return say(400, 'Unknown request');
    await writeBoard(list);
    return say(200, 'Done');
  } catch (error) {
    if (error instanceof Refused) return say(403, error.message);
    console.error('flights:', error.message);
    return say(500, 'The server had a problem. Try again in a moment.');
  }
});
