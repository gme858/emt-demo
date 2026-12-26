// Paskyrų valdymas. Slaptas raktas lieka serveryje, naršyklė jo negauna.
import { createClient } from 'npm:@supabase/supabase-js@2';

const db = createClient(Deno.env.get('SUPABASE_URL')!, JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS')!)['default'], {
  auth: { persistSession: false, autoRefreshToken: false },
});
const cors = {
  'Access-Control-Allow-Origin': 'https://demo.emtmanager.com',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-supabase-api-version',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const reply = (o: unknown) => new Response(JSON.stringify(o), { headers: { ...cors, 'Content-Type': 'application/json' } });
const stop = (code: string) => { throw Object.assign(new Error(code), { code }); };
const sha = async (s: string) => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)))].map((b) => b.toString(16).padStart(2, '0')).join('');
const text = (v: unknown, n: number) => (typeof v === 'string' ? v.trim().slice(0, n) : '');

type Body = Record<string, unknown>;
async function create(b: Body, o: { team_id: string; sys: boolean; must_change: boolean; by_user: string | null }) {
  const username = text(b.username, 60).toLowerCase(), name = text(b.name, 100), org = text(b.org, 120), password = typeof b.password === 'string' ? b.password : '';
  if (!/^[a-z0-9][a-z0-9._-]{2,39}$/.test(username)) stop('bad_username');
  if (!name) stop('bad_name');
  if (password.length < 10 || password.length > 72) stop('bad_password');
  const { data: taken } = await db.from('members').select('user_id').eq('username', username);
  if (taken?.length) stop('taken');
  const { error: e1 } = await db.from('invites').upsert({ username, name, org, ...o });
  if (e1) { console.error(e1.message); stop('server'); }
  return await account(username, password);
}
// Paskyra kuriama tik turint leidimą (invites); nepavykus leidimas pašalinamas
async function account(username: string, password: string) {
  const { data, error } = await db.auth.admin.createUser({ email: username + '@emt.invalid', password, email_confirm: true });
  if (error) {
    await db.from('invites').delete().eq('username', username);
    console.error(error.code, error.message);
    stop(error.code === 'weak_password' ? 'bad_password' : error.code === 'email_exists' ? 'taken' : 'server');
  }
  return { username, user_id: data.user!.id };
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    if (req.method !== 'POST') stop('bad_request');
    const b: Body = await req.json().catch(() => stop('bad_request'));

    // Pirmasis administratorius: tik su vienkartiniu kodu ir tik kol nėra nė vienos paskyros
    if (b.action === 'setup') {
      const { count } = await db.from('members').select('user_id', { count: 'exact', head: true });
      if (count !== 0) stop('setup_done');
      const hash = await sha(text(b.code, 100));
      const { data: ok } = await db.from('setup_codes').delete().eq('hash', hash).select();
      if (!ok?.length) stop('bad_code');
      try { return reply(await create(b, { team_id: 'lt-emt', sys: true, must_change: false, by_user: null })); }
      catch (e) { await db.from('setup_codes').upsert({ hash }); throw e; }
    }

    // Kandidatas su vienkartine nuoroda. Ar ji galioja ir kam priklauso, sprendžia duomenų bazė.
    if (b.action === 'join_info' || b.action === 'join') {
      const p_hash = await sha(text(b.key, 100));
      const ask = async (fn: string, args: Body) => {
        const { data, error } = await db.rpc(fn, args);
        if (error) { if (error.code !== 'P0001') console.error(error.message); stop(error.code === 'P0001' ? error.message : 'server'); }
        return data;
      };
      if (b.action === 'join_info') return reply(await ask('join_info', { p_hash }));
      const password = typeof b.password === 'string' ? b.password : '';
      if (password.length < 10 || password.length > 72) stop('bad_password');
      const who = await ask('join_start', { p_hash, p_username: text(b.username, 60).toLowerCase() });
      if (!who.user_id) return reply({ username: (await account(who.username, password)).username });
      const { error } = await db.auth.admin.updateUserById(who.user_id, { password });
      if (error) { console.error(error.message); stop(error.code === 'weak_password' ? 'bad_password' : 'server'); }
      await ask('join_reset', { p_hash });
      return reply({ username: who.username });
    }

    // Visa kita – tik komandos sistemos administratoriui. Ar jis toks ir ar įvedė kodą iš telefono, sprendžia duomenų bazė.
    const token = (req.headers.get('Authorization') || '').replace(/^Bearer /, ''), team_id = text(b.team_id, 80);
    const { data: u } = token ? await db.auth.getUser(token) : { data: null };
    if (!u?.user || !team_id) stop('denied');
    const me = u!.user!.id;
    const asCaller = createClient(Deno.env.get('SUPABASE_URL')!, req.headers.get('apikey') || '', { auth: { persistSession: false, autoRefreshToken: false }, global: { headers: { Authorization: 'Bearer ' + token } } });
    const { data: sys } = await asCaller.rpc('am_sys', { p_team: team_id });
    if (sys !== true) stop('denied');

    if (b.action === 'create') return reply(await create(b, { team_id, sys: false, must_change: true, by_user: me }));

    const id = text(b.user_id, 40);
    const { data: places } = await db.from('team_people').select('team_id, sys').eq('user_id', id);
    const here = places?.find((x) => x.team_id === team_id);
    if (!here) stop('not_found');
    if (id === me) stop('self');
    // Paskyra viena visoms komandoms, todėl vienos komandos administratorius jos netvarko, jei žmogus yra ir kitoje
    if (places!.length > 1) stop('other_team');
    const { data: m } = await db.from('members').select('name, username').eq('user_id', id).single();
    const log = async (p_action: string) => {
      const { error } = await db.rpc('log_account', { p_team: team_id, p_by: me, p_user: id, p_name: m!.name || m!.username, p_action });
      if (error) console.error(error.message);
    };
    const check = (error: { message: string; code?: string } | null) => { if (error) { console.error(error.message); stop(error.code === 'weak_password' ? 'bad_password' : 'server'); } };

    if (b.action === 'reset') {
      if (typeof b.password !== 'string' || b.password.length < 10 || b.password.length > 72) stop('bad_password');
      check((await db.from('members').update({ must_change: true }).eq('user_id', id)).error);
      check((await db.auth.admin.updateUserById(id, { password: b.password as string })).error);
      await log('password_reset');
      return reply({ ok: true });
    }
    if (b.action === 'code_reset') {
      const { data: f, error } = await db.auth.admin.mfa.listFactors({ userId: id });
      check(error);
      for (const x of f!.factors) check((await db.auth.admin.mfa.deleteFactor({ id: x.id, userId: id })).error);
      await log('code_reset');
      return reply({ ok: true });
    }
    if (b.action === 'delete') {
      if (here!.sys) stop('is_sys');
      check((await db.auth.admin.deleteUser(id)).error);
      await log('account_deleted');
      return reply({ ok: true });
    }
    stop('bad_request');
  } catch (e) {
    const code = (e as { code?: string }).code;
    if (!code) console.error(e);
    return reply({ error: code || 'server' });
  }
});
