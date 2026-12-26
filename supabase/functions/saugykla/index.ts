// Jautrių duomenų šifravimas. Raktas yra tik šios funkcijos aplinkoje (LEMTIS_RAKTAS), duomenų bazė jo neturi.
// Teisių funkcija nesprendžia: užklausa į duomenų bazę eina prisijungusio žmogaus vardu, ir bazė atiduoda arba atmeta.
// Užšifruoto įrašo sandara: „LXS1“, 4 baitai rakto atpažinimo, 1 baitas rūšies, 12 baitų iv, AES-256-GCM turinys. Pirmi 9 baitai patvirtinti (AAD).
import { createClient } from 'npm:@supabase/supabase-js@2';
import { Buffer } from 'node:buffer';

const url = Deno.env.get('SUPABASE_URL')!, plain = { auth: { persistSession: false, autoRefreshToken: false } };
const db = createClient(url, JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS')!)['default'], plain);
const cors = {
  'Access-Control-Allow-Origin': 'https://demo.emtmanager.com',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-supabase-api-version',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const reply = (o: unknown) => new Response(JSON.stringify(o), { headers: { ...cors, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' } });
const stop = (code: string) => { throw Object.assign(new Error(code), { code }); };
type Obj = Record<string, any>;

/* ---------- raktas ---------- */
const MAGIC = Buffer.from('LXS1'), HEAD = 9, IV = 12;
type Key = { id: Buffer; key: CryptoKey };
async function readKey(name: string): Promise<Key | null> {
  const raw = Buffer.from((Deno.env.get(name) || '').trim(), 'base64');
  if (raw.length !== 32) return null;
  return { id: Buffer.from(await crypto.subtle.digest('SHA-256', raw)).subarray(0, 4), key: await crypto.subtle.importKey('raw', raw, 'AES-GCM', false, ['encrypt', 'decrypt']) };
}
// Keičiant raktą, ankstesnis laikomas LEMTIS_RAKTAS_SENAS, kol seni įrašai peršifruojami
const keys = Promise.all([readKey('LEMTIS_RAKTAS'), readKey('LEMTIS_RAKTAS_SENAS')]);

async function seal(data: Uint8Array, kind: string): Promise<string> {
  const [now] = await keys; if (!now) stop('no_key');
  const head = Buffer.concat([MAGIC, now!.id, Buffer.from(kind)]), iv = crypto.getRandomValues(new Uint8Array(IV));
  const body = await crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: head }, now!.key, data);
  return Buffer.concat([head, iv, Buffer.from(body)]).toString('base64');
}
// kinds: kokių rūšių įrašas čia leistinas, kad, pvz., sveikatos dalis nebūtų atiduota kaip bendra
async function unseal(sealed: string, kinds: string): Promise<{ kind: string; data: Buffer }> {
  const b = Buffer.from(sealed, 'base64'), kind = String.fromCharCode(b[8]);
  if (b.length < HEAD + IV + 16 || !b.subarray(0, 4).equals(MAGIC) || !kinds.includes(kind)) stop('sealed_bad');
  const k = (await keys).find((k) => k?.id.equals(b.subarray(4, 8))); if (!k) stop('no_key');
  try { return { kind, data: Buffer.from(await crypto.subtle.decrypt({ name: 'AES-GCM', iv: b.subarray(HEAD, HEAD + IV), additionalData: b.subarray(0, HEAD) }, k!.key, b.subarray(HEAD + IV))) }; }
  catch { return stop('sealed_bad') as never; }
}
const sealJson = (o: Obj, kind: string) => seal(Buffer.from(JSON.stringify(o)), kind);
const openJson = async (s: string | null, kind: string): Promise<Obj> => s ? JSON.parse((await unseal(s, kind)).data.toString()) : {};

/* ---------- failai ---------- */
const TYPES: Record<string, string> = { p: 'application/pdf', j: 'image/jpeg', n: 'image/png' }, OFFICE = 'application/vnd.openxmlformats-officedocument.', MAX = 5242880;
// Tipas nustatomas pagal turinį, ne pagal pavadinimą. „z“ – Word, Excel arba PowerPoint: kuris, pagal pavadinimą nustato ir kur jie leidžiami, sprendžia duomenų bazė
async function sealFile(text: unknown): Promise<string> {
  if (typeof text !== 'string' || !text) return '';
  if (text.length > 7000000) stop('big_file');
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(text)) stop('bad_file');
  const b = Buffer.from(text, 'base64'), h = b.subarray(0, 8).toString('hex');
  if (b.length > MAX) stop('big_file');
  const kind = h.startsWith('255044462d') ? 'p' : h.startsWith('ffd8ff') ? 'j' : h === '89504e470d0a1a0a' ? 'n' : h.startsWith('504b0304') ? 'z' : stop('bad_file') as never;
  return await seal(b, kind);
}
async function openFile(r: Obj): Promise<Obj> {
  const f = await unseal(r.data, 'pjnz'), type = TYPES[f.kind] || (String(r.type).startsWith(OFFICE) ? r.type : 'application/octet-stream');
  return { ...r, type, data: f.data.toString('base64') };
}

/* ---------- anketa ---------- */
type Ask = (fn: string, args: Obj) => Promise<any>;
// Duomenų bazė atiduoda klausimus ir užšifruotus atsakymus; reikšmės sudedamos čia, o šifruotas tekstas naršyklei nebesiunčiamas
async function fill({ parts, sealed, sealed_health }: Obj, health: boolean): Promise<Obj[]> {
  const v = { ...await openJson(sealed, 'g'), ...health ? await openJson(sealed_health, 'h') : {} } as Obj;
  return parts.map((p: Obj) => ({ name: p.name, fields: p.fields.map(({ id, ...f }: Obj) => ({ ...f, value: v[id] ?? null })) }));
}

/* Leidžiamos užklausos. Naujas modulis savo funkciją įrašo čia:
   file – atsakymo „data“ iššifruojamas, put – siunčiamas „p_data“ užšifruojamas. */
const file = async (ask: Ask, fn: string, a: Obj) => openFile(await ask(fn, a));
const put = async (ask: Ask, fn: string, a: Obj) => ask(fn, { ...a, p_data: await sealFile(a.p_data) });
const DO: Record<string, (ask: Ask, fn: string, a: Obj, token: string) => Promise<unknown>> = {
  crew_file: file, candidate_file: file, add_crew_file: put, send_my_doc: put, send_my_crew_doc: put, crew_sent_file: file,
  doc_file: file, doc_add: put, doc_new_version: put,
  lib_file: file, lib_add: put, lib_new_version: put,
  training_proof: file, my_proof_send: put, training_proof_add: put,
  // Pasirašytas sudėties lapas (team) bazėje nešifruotas
  folder_auto_open: (ask, fn, a) => a.p_kind === 'team' ? ask(fn, a) : file(ask, fn, a),
  candidate_form: async (ask, fn, a) => { const { sealed, ...r } = await ask(fn, a); return { ...r, parts: await fill({ parts: r.parts, sealed }, false) }; },
  crew_form_parts: async (ask, fn, a) => fill(await ask(fn, a), false),
  form_health: async (ask, fn, a) => fill(await ask(fn, a), true),
  my_form: async (ask, fn, a) => { const { sealed, sealed_health, ...r } = await ask(fn, a); return { ...r, answers: { ...await openJson(sealed, 'g'), ...await openJson(sealed_health, 'h') } }; },
  save_my_form: async (ask, _fn, a, token) => {
    if (!(await keys)[0]) stop('no_key');
    // Atsakymus patikrina ir sutvarko duomenų bazė, bet neįrašo; įrašomi tik užšifruoti
    const c = await ask('check_my_form', a);
    const { data: u } = await db.auth.getUser(token); if (!u?.user) stop('denied');
    const { data, error } = await db.rpc('store_form', { p_user: u!.user!.id, p_version: a.p_version, p_open: c.open, p_send: a.p_send === true,
      p_sealed: Object.keys(c.data).length ? await sealJson(c.data, 'g') : null, p_health: Object.keys(c.health).length ? await sealJson(c.health, 'h') : null });
    if (error) { if (error.code !== 'P0001') console.error(error.code, error.message); stop(error.code === 'P0001' ? error.message : 'server'); }
    return data;
  },
};

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    if (req.method !== 'POST') stop('bad_request');
    const b = await req.json().catch(() => null) as Obj | null, token = (req.headers.get('Authorization') || '').replace(/^Bearer /, '');
    if (!b || typeof b.fn !== 'string' || !Object.hasOwn(DO, b.fn) || !b.args || typeof b.args !== 'object') stop('bad_request');
    const caller = createClient(url, req.headers.get('apikey') || '', { ...plain, global: { headers: { Authorization: 'Bearer ' + token } } });
    const ask: Ask = async (fn, args) => {
      const { data, error } = await caller.rpc(fn, args);
      if (error) { if (!['P0001', '42501'].includes(error.code)) console.error(fn, error.code); stop(error.code === 'P0001' ? error.message : error.code === '42501' ? 'denied' : 'server'); }
      return data;
    };
    return reply({ data: await DO[b!.fn](ask, b!.fn, b!.args, token) });
  } catch (e) {
    // Į žurnalą turinys niekada nerašomas
    const code = (e as { code?: string }).code;
    if (!code) console.error((e as Error).name);
    return reply({ error: code || 'server' });
  }
});
