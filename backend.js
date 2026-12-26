/* Duomenų sluoksnis: prisijungimas, teisės, įrašai su versijomis, istorija. */
window.EMT = (() => {
  const { url, key } = window.EMT_CONFIG || {};
  if (!url || !key) return null;
  const sb = window.supabase.createClient(url, key);
  let rows = new Map(), subs = [], chan = null, timer = 0, busy = null, again = false;
  const K = r => r.coll + '/' + r.id, split = p => { const i = p.indexOf('/'); return [p.slice(0, i), p.slice(i + 1)]; };
  const fail = (code, message) => Object.assign(new Error(message || code), { code });
  /* naršyklė ne visada perduoda klaidos kodą, tada jis nustatomas pagal atsakymo būseną ir tekstą */
  const authErr = (e, bad) => fail(e.code || (e.status === 429 ? 'over_request_rate_limit' : e.status === 400 && bad ? bad : /different from the old/i.test(e.message) ? 'same_password' : /weak|at least/i.test(e.message) ? 'weak_password' : e.status >= 400 && e.status < 500 ? 'rejected' : 'unreachable'), e.message);
  const ok = ({ data, error }) => {
    if (!error) return data;
    /* duomenų bazės funkcijos klaidos tekste grąžina trumpą kodą, pvz., two_admins */
    throw fail(error.code === '23505' ? 'exists' : error.code === '42501' ? 'denied' : error.code === 'P0001' ? error.message : 'unavailable', error.message);
  };
  /* jautrių duomenų bazė neatiduoda, jei kodas iš telefono įvestas seniau nei prieš 10 min.: tada paprašoma kodo ir kartojama */
  const sure = async ask => { try { return ok(await ask()); } catch (e) { if (e.code !== 'fresh_code' || !window.KODAS) throw e; await window.KODAS(); return ok(await ask()); } };
  /* failai ir anketos bazėje užšifruoti, todėl eina per serverio funkciją „saugykla“: tik ji turi raktą */
  const safe = (fn, args = {}) => sure(async () => {
    const { data, error } = await sb.functions.invoke('saugykla', { body: { fn, args } });
    return error ? { error: { message: error.message } } : data.error ? { error: { code: 'P0001', message: data.error } } : { data: data.data };
  });
  /* vartotojo vardai yra be lietuviškų raidžių, todėl „meškauskas“ ir „meskauskas“ laikomi tuo pačiu */
  const plain = s => s.trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
  const emit = c => { for (const s of subs) if (!c || s.c === c) s.fn(snap(s.c)); };
  const snap = c => { const docs = [...rows.values()].filter(r => r.coll === c).map(r => ({ id: r.id, data: () => structuredClone(r.data) })); return { docs, size: docs.length, metadata: { fromCache: false } }; };

  async function fetchAll() {
    const m = new Map();
    for (let from = 0; ; from += 1000) {
      const d = ok(await sb.from('records').select('*').order('coll').order('id').range(from, from + 999));
      for (const r of d) m.set(K(r), r);
      if (d.length < 1000) break;
    }
    /* perpiešiama tik tada, kai kas nors tikrai pasikeitė */
    const same = m.size === rows.size && [...m].every(([k, r]) => rows.get(k)?.version === r.version && rows.get(k)?.updated_at === r.updated_at);
    rows = m; if (!same) emit();
  }
  /* vienu metu vienas skaitymas; pakeitimas skaitymo metu paleidžia dar vieną */
  function load() {
    if (busy) { again = true; return busy; }
    return busy = (async () => { try { do { again = false; await fetchAll(); } while (again); } finally { busy = null; } })();
  }
  const quiet = () => load().catch(e => console.warn(e));
  const put = r => { rows.set(K(r), r); if (busy) again = true; emit(r.coll); return r; };

  const doc = path => {
    const [coll, id] = split(path);
    return {
      id,
      async create(data) { put(ok(await sb.from('records').insert({ coll, id, data }).select())[0]); },
      async set(data, o = {}) {
        if (!rows.has(path) && !o.ver) return this.create(data);
        let q = sb.from('records').update({ data }).eq('coll', coll).eq('id', id);
        if (o.ver) q = q.eq('version', o.ver);
        const d = ok(await q.select());
        if (!d.length) { await load(); throw fail('conflict'); }
        put(d[0]);
      },
      async update(part, o = {}) {
        for (let n = 0; n < 3; n++) {
          const r = rows.get(path); if (!r) throw fail('conflict');
          try { return await this.set({ ...r.data, ...part }, { ver: o.ver || r.version }); }
          catch (e) { if (e.code !== 'conflict' || o.ver) throw e; }
        }
        throw fail('conflict');
      },
      async delete() {
        const d = ok(await sb.from('records').delete().eq('coll', coll).eq('id', id).select('id'));
        if (!d.length && rows.has(path)) { await load(); if (rows.has(path)) throw fail('denied'); }
        rows.delete(path); if (busy) again = true; emit(coll);
      },
    };
  };
  const db = {
    doc, meta: p => rows.get(p), load,
    collection: c => ({
      doc: id => doc(c + '/' + (id || crypto.randomUUID())),
      onSnapshot(fn) { subs.push({ c, fn }); fn(snap(c)); },
    }),
    async restore(list) { for (let i = 0; i < list.length; i += 200) ok(await sb.from('records').upsert(list.slice(i, i + 200), { onConflict: 'coll,id' })); await load(); },
    dump: () => [...rows.values()].map(({ coll, id, data }) => ({ coll, id, data })),
  };
  /* išvaizda: null – šioje aplinkoje dar neįjungta. Atnaujinama fone: nepavykus lieka paskutinė matyta */
  const look = async (team, known) => { const r = await sb.rpc('my_look', { p_team: team, p_known: known ?? null }); return r.error?.code === 'PGRST202' ? null : ok(r); };
  /* užšaldytos ar archyvuotos aplinkos juosta visuose languose; ką tik skaityti, sprendžia duomenų bazė */
  const frozenBand = a => {
    const state = a?.teams?.[0]?.state, old = document.getElementById('frozenBand'); if (!window.T || !a) return;
    if (!state || state === 'active') return void old?.remove();
    const b = old || Object.assign(document.createElement('div'), { id: 'frozenBand', className: 'frozen' });
    b.innerHTML = '<strong></strong> <span></span>'; b.firstChild.textContent = T('frozenBand.' + state); b.lastChild.textContent = T('frozenNote');
    if (!old) { const demo = document.querySelector('body>.demo'); demo ? demo.after(b) : document.body.prepend(b); }
  };
  const saveLang = async lang => ok(await sb.rpc('save_lang', { p_lang: lang }));
  /* langas perkraunamas, jei jo kalba ne ta (kalba.js) */
  const spoken = a => window.KALBA ? KALBA.take(a, saveLang) : a;
  /* naudojimo skaičiai: kuris modulis atidarytas, vieną kartą per dieną šiame skirtuke; nepavykus tylima */
  const MODULE = { biudzetas: 'proj', personalas: 'kom', misijos: 'mis', dokumentai: 'mis', isvykos: 'mis', sudarymas: 'mis', vykimas: 'mis', uzduotys: 'mis', registras: 'mis', klinika: 'mis', atranka: 'atr', inventorius: 'inv', bendri: 'bib', mokymai: 'mok' };
  const useNote = a => {
    const team = a?.teams?.[0]?.id, module = MODULE[location.pathname.split('/').pop().replace('.html', '')] || null, mark = `lemtis-naudota:${team}:${module || ''}`, day = new Date().toDateString();
    if (!team || a.must_change || a.need_code || window.EMT_CONFIG.base || sessionStorage.getItem(mark) === day) return;
    sessionStorage.setItem(mark, day); sb.rpc('use_note', { p_team: team, p_module: module }).then(() => {}, () => {});
  };
  const refreshLook = a => { frozenBand(a); useNote(a); const team = a?.teams?.[0]?.id; if (team && window.TEMA) look(team, TEMA.look?.team === team ? TEMA.look.version : null).then(r => TEMA.take(r, team)).catch(e => console.warn(e)); };
  function live() {
    chan = sb.channel('emt').on('postgres_changes', { event: '*', schema: 'public', table: 'records' }, () => { clearTimeout(timer); timer = setTimeout(quiet, 250); })
      .subscribe(s => { if (s === 'SUBSCRIBED') quiet(); });
    /* atsarginis kelias, jei tiesioginis ryšys nutrūktų */
    setInterval(() => { if (!document.hidden) quiet(); }, 30000);
    addEventListener('focus', quiet); addEventListener('online', quiet);
  }
  return {
    db, live,
    session: async () => (await sb.auth.getSession()).data.session,
    signIn: async (username, password) => { const { error } = await sb.auth.signInWithPassword({ email: plain(username) + '@emt.invalid', password }); if (!error) return; const e = authErr(error, 'invalid_credentials');
      /* bandymas įrašomas į žurnalą; „Supabase“ pati neteisingų slaptažodžių duomenų bazei neperduoda */
      if (e.code === 'invalid_credentials') sb.rpc('login_failed', { p_username: plain(username) }).then(() => {}, () => {});
      throw e; },
    /* paskyras kuria serverio funkcija: setup, create, reset, code_reset, delete */
    team: async (action, body) => {
      const { data, error } = await sb.functions.invoke('team', { body: { action, ...body } });
      if (error) throw fail('unavailable', error.message);
      if (data.error) throw fail(data.error);
      return data;
    },
    signOut: async () => { await sb.auth.signOut({ scope: 'local' }); location.replace('./'); },
    password: async password => { const { error } = await sb.auth.updateUser({ password }); if (error) throw authErr(error); ok(await sb.rpc('password_changed')); },
    /* ką mato prisijungęs žmogus: komandos, modulių teisės ir ko dar trūksta (must_change, need_code) */
    access: async () => { const a = (await sb.auth.getSession()).data.session && ok(await sb.rpc('my_access')); refreshLook(a); return spoken(a); },
    /* biudžeto langui: žmogus ir jo teisė projekte (viewer, editor, admin arba null) */
    me: async () => {
      const a = (await sb.auth.getSession()).data.session && ok(await sb.rpc('my_access'));
      refreshLook(a);
      const level = Math.max(0, ...(a?.teams || []).flatMap(t => t.items).filter(i => i.id === 'lt-nor').map(i => i.level));
      await spoken(a);
      return a && { ...a, role: [null, 'viewer', 'editor', 'admin'][level] };
    },
    /* kodas iš telefono */
    code: {
      /* ok – kodo nereikia arba jau įvestas, ask – reikia įvesti */
      state: async () => { const { data, error } = await sb.auth.mfa.getAuthenticatorAssuranceLevel(); if (error) throw authErr(error); return data.nextLevel === 'aal2' && data.currentLevel !== 'aal2' ? 'ask' : 'ok'; },
      /* ar kodas įvestas neseniai; minutė paliekama atsargai */
      fresh: async () => { const { data } = await sb.auth.mfa.getAuthenticatorAssuranceLevel(); return !!data?.currentAuthenticationMethods?.some(m => ['totp', 'mfa/webauthn'].includes(m.method) && m.timestamp * 1000 > Date.now() - 540000); },
      enroll: async name => {
        const f = await sb.auth.mfa.listFactors(); if (f.error) throw authErr(f.error);
        /* nebaigtas ankstesnis susiejimas pašalinamas */
        for (const x of f.data.all.filter(x => x.status === 'unverified')) await sb.auth.mfa.unenroll({ factorId: x.id });
        const { data, error } = await sb.auth.mfa.enroll({ factorType: 'totp', friendlyName: name, issuer: name }); if (error) throw authErr(error);
        return { id: data.id, qr: data.totp.qr_code, key: data.totp.secret };
      },
      verify: async (code, id) => {
        if (!id) { const f = await sb.auth.mfa.listFactors(); if (f.error) throw authErr(f.error); id = f.data.totp[0]?.id; }
        const { error } = await sb.auth.mfa.challengeAndVerify({ factorId: id, code }); if (error) throw authErr(error, 'mfa_verification_failed');
      },
    },
    /* administravimas: duomenų bazė grąžina tik tai, ką prisijungęs administratorius gali matyti */
    admin: {
      load: async team => {
        const all = await Promise.all([
          sb.from('team_people').select('user_id,sys,active').eq('team_id', team), sb.from('members').select('user_id,username,name,org,must_change'),
          sb.from('rights').select('user_id,module,level').eq('team_id', team), sb.from('item_rights').select('user_id,item_id,level').eq('team_id', team),
          sb.from('module_items').select('id,module,name').eq('team_id', team).order('sort').order('name'),
        ]);
        const [people, members, rights, exceptions, items] = all.map(ok), byId = new Map(members.map(m => [m.user_id, m]));
        return {
          items,
          people: people.filter(p => byId.has(p.user_id)).map(p => ({
            ...byId.get(p.user_id), ...p,
            levels: Object.fromEntries(rights.filter(r => r.user_id === p.user_id).map(r => [r.module, r.level])),
            exceptions: Object.fromEntries(exceptions.filter(r => r.user_id === p.user_id).map(r => [r.item_id, r.level])),
          })),
        };
      },
      /* kas dabar laikinai padeda šiai komandai */
      helpers: async team => { const r = await sb.rpc('team_helpers', { p_team: team }); return r.error?.code === 'PGRST202' ? [] : ok(r); },
      /* modulių jungikliai; null – šioje aplinkoje dar neįjungti */
      modules: async team => { const r = await sb.rpc('module_state', { p_team: team }); return r.error?.code === 'PGRST202' ? null : ok(r); },
      setModule: async (team, id, on) => ok(await sb.rpc('set_module', { p_team: team, p_module: id, p_on: on })),
      /* „Misijos serveriai“; null – šioje aplinkoje dar neįjungti */
      boxes: async team => { const r = await sb.rpc('base_boxes', { p_team: team }); return r.error?.code === 'PGRST202' ? null : ok(r); },
      boxSyncs: async team => { const r = await sb.rpc('base_syncs', { p_team: team }); return r.error?.code === 'PGRST202' ? {} : ok(r); },
      boxSyncsOlder: async (team, box, before) => ok(await sb.rpc('base_syncs_older', { p_team: team, p_box: box, p_before: before })),
      /* DEMO aplinkoje į debesį keliauja ir (pramanytų) pacientų kortelės; tikroje tam reikia įstaigos sprendimo, bazė neleistų */
      boxPrepare: async (mission, name) => ok(await sb.rpc('base_prepare', { p_id: mission, p_name: name, p_patients: !!window.EMT_CONFIG.demo })),
      boxLost: async mission => ok(await sb.rpc('base_lost', { p_id: mission })),
      /* visų modulių veiksmai; before – paskutinis jau rodomas įrašas. null – šioje aplinkoje dar neįjungta */
      audit: async (team, area, who, from, to, before) => { const r = await sb.rpc('audit_list', { p_team: team, p_area: area, p_who: who, p_from: from, p_to: to, p_before: before }); return r.error?.code === 'PGRST202' ? null : ok(r); },
      auditExport: async (team, area, who, from, to, before) => ok(await sb.rpc('audit_export', { p_team: team, p_area: area, p_who: who, p_from: from, p_to: to, p_before: before })),
      log: async (team, before) => { let q = sb.from('audit_log').select('*').eq('team_id', team).order('id', { ascending: false }).limit(100); if (before) q = q.lt('id', before); return ok(await q); },
      setRight: async (team, user, module, level) => ok(await sb.rpc('set_right', { p_team: team, p_user: user, p_module: module, p_level: level })),
      setItem: async (item, user, level) => ok(await sb.rpc('set_item_right', { p_item: item, p_user: user, p_level: level })),
      setSys: async (team, user, on) => ok(await sb.rpc('set_sys', { p_team: team, p_user: user, p_on: on })),
      setActive: async (team, user, on) => ok(await sb.rpc('set_active', { p_team: team, p_user: user, p_on: on })),
      setPerson: async (team, user, name, org) => ok(await sb.rpc('set_person', { p_team: team, p_user: user, p_name: name, p_org: org })),
    },
    /* pradžios langas: modulių skaičiai pagal teises ir žmogaus išdėstymas; null – šioje aplinkoje dar neįjungta */
    home: {
      load: async (team, mission) => { const r = await sb.rpc('home_state', { p_team: team, ...(mission ? { p_mission: mission } : {}) }); return r.error?.code === 'PGRST202' ? null : ok(r); },
      tick: async (id, ver, done) => ok(await sb.rpc('home_tick', { p_task: id, p_version: ver, p_done: done })),
      save: async (team, l) => ok(await sb.rpc('save_home', { p_team: team, p_order: l.order, p_hidden: l.hidden, p_first: l.first || 'sit' })),
    },
    /* Misijos serveris: kurio laiko duomenis žmogus mato; null – serverio nėra arba jie čia neįjungti */
    base: async id => { const r = await sb.rpc('base_state', { p_id: id }); return r.error?.code === 'PGRST202' ? undefined : ok(r); },
    /* prašymas perduoti misiją misijos serveriui („perimti“), grąžinti („grazinti“) arba atšaukti (null) */
    baseAsk: async (id, want, parts) => ok(await sb.rpc('base_ask', { p_id: id, p_want: want, p_parts: parts })),
    baseAlone: async (id, parts) => ok(await sb.rpc('base_alone', { p_id: id, p_parts: parts })),
    /* misijos: mission_stages laiko etapų eilę, keičiama tik duomenų bazės funkcijomis */
    missions: {
      stages: async () => ok(await sb.from('mission_stages').select('id').order('sort')).map(s => s.id),
      list: async team => ok(await sb.rpc('my_missions', { p_team: team })),
      log: async id => ok(await sb.from('mission_log').select('*').eq('mission_id', id).order('id', { ascending: false }).limit(200)),
      create: async (team, m) => ok(await sb.rpc('create_mission', { p_team: team, p_kind: m.kind, p_name: m.name, p_country: m.country, p_place: m.place, p_notified: m.notified_on, p_situation: m.situation, p_tz: m.tz })),
      createWith: async (team, m, folders, remember) => ok(await sb.rpc('create_mission_folders', { p_team: team, p_kind: m.kind, p_name: m.name, p_country: m.country, p_place: m.place, p_notified: m.notified_on, p_situation: m.situation, p_tz: m.tz, p_folders: folders, p_remember: remember })),
      edit: async (id, version, m) => ok(await sb.rpc('edit_mission', { p_id: id, p_version: version, p_name: m.name, p_country: m.country, p_place: m.place, p_notified: m.notified_on, p_situation: m.situation })),
      comp: async (id, from, comp) => ok(await sb.rpc('save_mission_comp', { p_id: id, p_from: from, p_comp: comp })),
      teamComp: async (team, from, comp) => ok(await sb.rpc('save_team_comp', { p_team: team, p_from: from, p_comp: comp })),
      time: async (id, from, tz, clocks) => ok(await sb.rpc('set_mission_time', { p_id: id, p_from: from, p_tz: tz, p_clocks: clocks })),
      request: async (id, at) => ok(await sb.rpc('set_mission_request', { p_id: id, p_at: at })),
      brief: async id => ok(await sb.rpc('mission_brief', { p_id: id })),
      lead: async (id, from, user) => ok(await sb.rpc('set_mission_lead', { p_id: id, p_from: from || null, p_user: user || null })),
      closings: async team => ok(await sb.rpc('mission_closings', { p_team: team })),
      closing: async id => ok(await sb.rpc('mission_closing', { p_id: id })),
      close: async (id, version, note) => ok(await sb.rpc('close_mission', { p_id: id, p_version: version, p_note: note })),
      reopen: async (id, reason) => ok(await sb.rpc('reopen_mission', { p_id: id, p_reason: reason })),
      stage: async (id, from, to) => ok(await sb.rpc('set_mission_stage', { p_id: id, p_from: from, p_to: to })),
    },
    /* komandų aplinkos: tik platformos administratoriui; svarbiems veiksmams bazė prašo ką tik įvesto kodo */
    env: {
      list: async () => { const r = await sb.rpc('env_list'); return r.error?.code === 'PGRST202' ? null : ok(r); },
      due: async () => ok(await sb.rpc('env_due')),
      create: (name, short, until, keep, org, lang) => sure(() => sb.rpc('env_create', { p_name: name, p_short: short, p_contract: until, p_keep: keep, p_org: org, p_lang: lang })),
      save: async (team, name, until, keep, org) => ok(await sb.rpc('env_save', { p_team: team, p_name: name, p_contract: until, p_keep: keep, p_org: org })),
      state: (team, from, to) => sure(() => sb.rpc('env_set_state', { p_team: team, p_from: from, p_to: to })),
      help: (team, reason) => sure(() => sb.rpc('help_start', { p_team: team, p_reason: reason })),
      end: async id => ok(await sb.rpc('help_end', { p_id: id })),
      bulkOff: (team, keepAdmins) => sure(() => sb.rpc('bulk_off', { p_team: team, p_keep_admins: keepAdmins })),
      bulkUndo: id => sure(() => sb.rpc('bulk_undo', { p_id: id })),
    },
    lang: {
      mine: saveLang,
      team: async (team, lang) => ok(await sb.rpc('save_team_lang', { p_team: team, p_lang: lang })),
    },
    /* sistemos lenta, klausimai ir pasiūlymai; team null – platformos administratoriui. null atsakymas – šioje aplinkoje dar neįjungta */
    lenta: (() => {
      const maybe = async (fn, args) => { const r = await sb.rpc(fn, args); return r.error?.code === 'PGRST202' ? null : ok(r); }, call = async (fn, args) => ok(await sb.rpc(fn, args));
      return {
        board: () => maybe('platform_board'), asks: team => maybe('support_list', { p_team: team }), ideas: team => maybe('idea_list', { p_team: team }), due: () => maybe('support_due'),
        ask: (team, module, title, text) => call('support_ask', { p_team: team, p_module: module, p_title: title, p_text: text }),
        reply: (id, platform, text) => call('support_reply', { p_id: id, p_platform: platform, p_text: text }),
        done: (id, platform, on) => call('support_done', { p_id: id, p_platform: platform, p_done: on }),
        seen: team => call('support_seen', { p_team: team }),
        toIdea: (id, title, text) => call('support_to_idea', { p_id: id, p_title: title, p_text: text }),
        add: (team, module, title, text) => call('idea_add', { p_team: team, p_module: module, p_title: title, p_text: text }),
        vote: (team, id, on) => call('idea_vote', { p_team: team, p_id: id, p_on: on }),
        save: (id, ver, title, text, state, open, note) => call('idea_save', { p_id: id, p_ver: ver, p_title: title, p_text: text, p_state: state, p_public: open, p_note: note }),
      };
    })(),
    look: {
      load: team => look(team),
      save: async (team, version, p) => ok(await sb.rpc('save_look', { p_team: team, p_version: version, p })),
      theme: async theme => ok(await sb.rpc('save_theme', { p_theme: theme })),
    },
    /* projekto eiga: skiltys iškart, maketų vaizdai atskirai, nes jie didesni */
    board: async (team, images) => { const q = sb.from('project_board').select('key,data,updated_at').eq('team_id', team); return ok(await (images ? q.like('key', 'img:%') : q.not('key', 'like', 'img:%'))); },
    /* parengtis: nariai, dokumentai, įranga, rotacijų apklausa */
    ready: {
      load: async team => ok(await sb.rpc('readiness', { p_team: team })),
      doc: async (member, kind, until) => ok(await sb.rpc('check_doc', { p_member: member, p_kind: kind, p_until: until || null })),
      stock: async (team, s) => ok(await sb.rpc('save_stock', { p_team: team, p_id: s.id || null, p_area: s.area, p_name: s.name, p_ok: s.ok, p_note: s.note })),
      stockDelete: async (team, id) => ok(await sb.rpc('delete_stock', { p_team: team, p_id: id })),
      poll: async id => ok(await sb.rpc('mission_poll', { p_id: id })),
      rotation: async (id, no, from, to) => ok(await sb.rpc('save_rotation', { p_id: id, p_no: no, p_from: from || null, p_to: to || null })),
      demoCallout: async (id, channels, message) => ok(await sb.rpc('demo_callout', { p_id: id, p_channels: channels, p_message: message })),
      answer: async (id, no, member, answer) => ok(await sb.rpc('set_answer', { p_id: id, p_no: no, p_member: member, p_answer: answer || null })),
    },
    /* vykimas ir atvykimas: kelionės atkarpos, krepšiai, sąrašai */
    trip: {
      mine: async () => ok(await sb.rpc('my_trips')),
      myPack: async (item, has) => ok(await sb.rpc('my_pack', { p_item: item, p_has: has })),
      state: async id => ok(await sb.rpc('trip_state', { p_id: id })),
      leg: async (id, no, leg, version, p) => ok(await sb.rpc('trip_save_leg', { p_id: id, p_no: no, p_leg: leg, p_version: version, p })),
      mark: async (leg, version, what, at) => ok(await sb.rpc('trip_mark_leg', { p_leg: leg, p_version: version, p_what: what, p_at: at })),
      info: async (id, no, version, text, limit) => ok(await sb.rpc('trip_save_info', { p_id: id, p_no: no, p_version: version, p_info: text, p_limit: limit })),
      bag: async (id, no, crew, bag, version, p) => ok(await sb.rpc('trip_save_bag', { p_id: id, p_no: no, p_crew: crew, p_bag: bag, p_version: version, p })),
      check: async (leg, p) => ok(await sb.rpc('leg_check', { p_leg: leg, p_vehicle: p.vehicle, p_bad: p.bad, p_note: p.note })),
      pack: async (item, crew, has) => ok(await sb.rpc('trip_pack', { p_item: item, p_crew: crew, p_has: has })),
      add: async (id, no, kind, names) => ok(await sb.rpc('trip_add', { p_id: id, p_no: no, p_kind: kind, p_names: names })),
      item: async (item, version, p) => ok(await sb.rpc('trip_save_item', { p_item: item, p_version: version, p })),
      task: async (task, version, p) => ok(await sb.rpc('trip_save_task', { p_task: task, p_version: version, p })),
    },
    /* mokymai: mine ir mark – paties žmogaus kursai, kita – instruktoriui. Migracijos dar nesant, kursų tiesiog nėra */
    training: {
      mine: async () => { const r = await sb.rpc('my_training'); return r.error?.code === 'PGRST202' ? [] : ok(r); },
      mark: async (part, answers) => ok(await sb.rpc('my_training_mark', { p_part: part, p_answers: answers ?? null })),
      going: async (part, on) => ok(await sb.rpc('my_training_going', { p_part: part, p_on: on })),
      file: async part => ok(await sb.rpc('training_file', { p_part: part })),
      member: async crew => { const r = await sb.rpc('member_training', { p_crew: crew }); return r.error?.code === 'PGRST202' ? null : ok(r); },
      state: async team => ok(await sb.rpc('training_state', { p_team: team })),
      save: async (team, id, version, p) => ok(await sb.rpc('training_save', { p_team: team, p_id: id, p_version: version, p })),
      part: async (course, id, version, p, name, data) => ok(await sb.rpc('training_save_part', { p_course: course, p_id: id, p_version: version, p, p_name: name, p_data: data })),
      move: async (id, version, to) => ok(await sb.rpc('training_move_part', { p_id: id, p_version: version, p_to: to })),
      to: async (id, version, state) => ok(await sb.rpc('training_set_state', { p_id: id, p_version: version, p_to: state })),
      remind: async (id, version) => ok(await sb.rpc('training_remind', { p_id: id, p_version: version })),
      programs: async () => ok(await sb.rpc('my_programs')),
      memberPrograms: async crew => ok(await sb.rpc('member_programs', { p_crew: crew })),
      proof: id => safe('training_proof', { p_id: id }),
      proofSend: (course, at, name, data) => safe('my_proof_send', { p_course: course, p_at: at, p_name: name, p_data: data }),
      proofAdd: (pass, name, data) => safe('training_proof_add', { p_pass: pass, p_name: name, p_data: data }),
      proofCheck: async (id, version, yes, note = '') => ok(await sb.rpc('training_proof_check', { p_id: id, p_version: version, p_ok: yes, p_note: note })),
      record: async (course, who, at) => ok(await sb.rpc('training_record', { p_course: course, p_who: who, p_at: at })),
      unrecord: async pass => ok(await sb.rpc('training_unrecord', { p_pass: pass })),
      program: async (team, id, version, p) => ok(await sb.rpc('program_save', { p_team: team, p_id: id, p_version: version, p })),
      programTo: async (id, version, state) => ok(await sb.rpc('program_set_state', { p_id: id, p_version: version, p_to: state })),
    },
    /* kvietimai į mokymus: mine ir answer – paties nario, kita – instruktoriui. Migracijos dar nesant, kvietimų nėra */
    calls: {
      mine: async () => { const r = await sb.rpc('my_calls'); return r.error?.code === 'PGRST202' ? [] : ok(r); },
      answer: async (id, answer, note) => ok(await sb.rpc('my_call_answer', { p_id: id, p_answer: answer, p_note: note })),
      file: async id => ok(await sb.rpc('training_call_file', { p_id: id })),
      state: async team => { const r = await sb.rpc('training_calls_state', { p_team: team }); return r.error?.code === 'PGRST202' ? [] : ok(r); },
      save: async (team, id, version, p, name, data) => ok(await sb.rpc('training_call_save', { p_team: team, p_id: id, p_version: version, p, p_name: name, p_data: data })),
      to: async (id, version, state) => ok(await sb.rpc('training_call_to', { p_id: id, p_version: version, p_to: state })),
      pick: async (id, crew, on) => ok(await sb.rpc('training_call_pick', { p_id: id, p_crew: crew, p_on: on })),
      tell: async (id, version) => ok(await sb.rpc('training_call_tell', { p_id: id, p_version: version })),
      done: async (id, version, who, hours) => ok(await sb.rpc('training_call_done', { p_id: id, p_version: version, p_who: who, p_hours: hours })),
      back: async (id, version, note) => ok(await sb.rpc('training_call_back', { p_id: id, p_version: version, p_note: note })),
      share: async (id, version, on) => ok(await sb.rpc('training_call_share', { p_id: id, p_version: version, p_on: on })),
      guests: async team => { const r = await sb.rpc('training_guests_state', { p_team: team }); return r.error?.code === 'PGRST202' ? [] : ok(r); },
      guestSave: async (team, id, version, p) => ok(await sb.rpc('training_guest_save', { p_team: team, p_id: id, p_version: version, p })),
      guestInvite: async id => ok(await sb.rpc('training_guest_invite', { p_id: id })),
      guestActive: async (id, version, on) => ok(await sb.rpc('training_guest_active', { p_id: id, p_version: version, p_on: on })),
    },
    /* svečias (lektorius, kita organizacija): komandos duomenų nepasiekia, tik savo siūlomus mokymus */
    guest: {
      mine: async () => { const r = await sb.rpc('my_guest'); return r.error?.code === 'PGRST202' ? null : ok(r); },
      save: async (id, version, p, name, data) => ok(await sb.rpc('guest_call_save', { p_id: id, p_version: version, p, p_name: name, p_data: data })),
      to: async (id, version, state) => ok(await sb.rpc('guest_call_to', { p_id: id, p_version: version, p_to: state })),
      file: async id => ok(await sb.rpc('guest_call_file', { p_id: id })),
    },
    /* mokymų grupės iš kandidatų: mato Atranka ir Mokymai. Migracijos dar nesant, grąžinama null */
    group: {
      state: async team => { const r = await sb.rpc('group_state', { p_team: team }); return r.error?.code === 'PGRST202' ? null : ok(r); },
      save: async (team, id, version, p) => ok(await sb.rpc('group_save', { p_team: team, p_id: id, p_version: version, p })),
      mark: async (id, version, p, done, hours) => ok(await sb.rpc('group_mark', { p_id: id, p_version: version, p, p_done: done, p_hours: hours })),
      cancel: async (id, version) => ok(await sb.rpc('group_cancel', { p_id: id, p_version: version })),
      next: async (id, version, who) => ok(await sb.rpc('group_next', { p_id: id, p_version: version, p_who: who })),
      going: async (id, version, on) => ok(await sb.rpc('my_group_going', { p_id: id, p_version: version, p_on: on })),
    },
    job: {
      state: async id => ok(await sb.rpc('job_state', { p_id: id })),
      brief: async id => ok(await sb.rpc('job_brief', { p_id: id })),
      save: async (id, job, version, p) => ok(await sb.rpc('job_save', { p_id: id, p_job: job, p_version: version, p })),
      add: async (id, list) => ok(await sb.rpc('job_add', { p_id: id, p_list: list })),
      templates: async id => ok(await sb.rpc('job_templates', { p_id: id })),
      list: async (id, list, steps) => ok(await sb.rpc('job_list', { p_id: id, p_list: list, p_steps: steps })),
      listAdd: async (id, list, after, p) => ok(await sb.rpc('job_list_add', { p_id: id, p_list: list, p_after: after, p })),
      listOff: async (id, list) => ok(await sb.rpc('job_list_off', { p_id: id, p_list: list })),
      mark: async (job, day, state, note) => ok(await sb.rpc('job_mark', { p_job: job, p_day: day, p_state: state, p_note: note })),
    },
    /* misijos įvykių registras ir incidentai */
    event: {
      state: async (id, day, find) => ok(await sb.rpc('event_state', { p_id: id, p_day: day, p_find: find })),
      brief: async id => ok(await sb.rpc('event_brief', { p_id: id })),
      old: async id => ok(await sb.rpc('event_old', { p_event: id })),
      save: async (id, event, version, p) => ok(await sb.rpc('event_save', { p_id: id, p_event: event, p_version: version, p })),
      incident: async (id, p) => ok(await sb.rpc('incident_add', { p_id: id, p })),
      form: async (id, seen, p) => ok(await sb.rpc('incident_form', { p_incident: id, p_seen: seen, p })),
      book: async id => ok(await sb.rpc('event_book', { p_id: id })),
      act: async (id, what, note) => ok(await sb.rpc('incident_act', { p_incident: id, p_what: what, p_note: note })),
    },
    /* pacientų skundai ir blaivumo patikra */
    complaint: {
      state: async id => ok(await sb.rpc('complaint_state', { p_id: id })),
      add: async (id, p) => ok(await sb.rpc('complaint_add', { p_id: id, p })),
      note: async (complaint, note) => ok(await sb.rpc('complaint_note', { p_complaint: complaint, p_note: note })),
      study: async (complaint, seen, p) => ok(await sb.rpc('complaint_study', { p_complaint: complaint, p_seen: seen, p })),
    },
    sober: {
      state: async id => ok(await sb.rpc('sober_state', { p_id: id })),
      add: async (id, p) => ok(await sb.rpc('sober_add', { p_id: id, p })),
      off: async (check, note) => ok(await sb.rpc('sober_void', { p_check: check, p_note: note })),
    },
    /* vietų planai: bazės ir klinikos brėžiniai, ženklai */
    plan: {
      list: async id => ok(await sb.rpc('plan_list', { p_id: id })),
      state: async (plan, no = null) => ok(await sb.rpc('plan_state', { p_plan: plan, p_no: no })),
      add: async (id, kind, p) => ok(await sb.rpc('plan_add', { p_id: id, p_kind: kind, p })),
      save: async (plan, version, p) => ok(await sb.rpc('plan_save', { p_plan: plan, p_version: version, p })),
      act: async (plan, version, what) => ok(await sb.rpc('plan_act', { p_plan: plan, p_version: version, p_what: what })),
      signs: async (plan, version, p) => ok(await sb.rpc('plan_signs', { p_plan: plan, p_version: version, p })),
      photo: async photo => ok(await sb.rpc('plan_photo', { p_photo: photo })),
      photoAdd: async (plan, data) => ok(await sb.rpc('plan_photo_add', { p_plan: plan, p_data: data })),
      photoOff: async photo => ok(await sb.rpc('plan_photo_off', { p_photo: photo })),
      brief: async id => ok(await sb.rpc('plan_brief', { p_id: id })),
    },
    /* išvykos į užduotis misijos metu */
    outing: {
      state: async id => ok(await sb.rpc('outing_state', { p_id: id })),
      brief: async id => ok(await sb.rpc('outing_brief', { p_id: id })),
      events: async outing => ok(await sb.rpc('outing_events', { p_outing: outing })),
      save: async (id, outing, version, p, ask) => ok(await sb.rpc('outing_save', { p_id: id, p_outing: outing, p_version: version, p, p_ask: ask })),
      act: async (outing, what, p) => ok(await sb.rpc('outing_act', { p_outing: outing, p_what: what, p })),
      duty: async (id, what, user, duty) => ok(await sb.rpc('duty_act', { p_id: id, p_what: what, p_user: user, p_duty: duty })),
      away: async id => ok(await sb.rpc('away_state', { p_id: id })),
      awayStart: async (id, crew, kind, place, note, mins) => ok(await sb.rpc('away_start', { p_id: id, p_crew: crew, p_kind: kind, p_place: place, p_note: note, p_mins: mins })),
      awayAct: async (away, mins = null) => ok(await sb.rpc('away_act', { p_away: away, p_mins: mins })),
      awayRules: async (id, version, p) => ok(await sb.rpc('away_save_rules', { p_id: id, p_version: version, p })),
      rules: async (id, version, p) => ok(await sb.rpc('outing_save_rules', { p_id: id, p_version: version, p })),
    },
    folders: {
      mine: async () => ok(await sb.rpc('folder_missions')),
      template: async team => ok(await sb.rpc('folder_template', { p_team: team })),
      state: async id => ok(await sb.rpc('folder_state', { p_id: id })),
      save: async (id, f) => ok(await sb.rpc('folder_save', { p_id: id, p_folder: f.id ?? null, p_parent: f.parent ?? null, p_version: f.version ?? null, p_name: f.name, p_expected: f.expected })),
      remove: async (folder, version) => ok(await sb.rpc('folder_remove', { p_folder: folder, p_version: version })),
      rights: async (folder, version, base, people) => ok(await sb.rpc('folder_set_rights', { p_folder: folder, p_version: version, p_base: base, p_rights: people })),
      add: (folder, d) => safe('doc_add', { p_folder: folder, p_title: d.title, p_slot: d.slot, p_name: d.name, p_data: d.data }),
      version: (doc, version, name, data) => safe('doc_new_version', { p_doc: doc, p_version: version, p_name: name, p_data: data }),
      saveDoc: async (doc, version, d) => ok(await sb.rpc('doc_save', { p_doc: doc, p_version: version, p_title: d.title, p_slot: d.slot, p_folder: d.folder })),
      removeDoc: async (doc, version) => ok(await sb.rpc('doc_remove', { p_doc: doc, p_version: version })),
      restore: async (doc, version) => ok(await sb.rpc('doc_restore', { p_doc: doc, p_version: version })),
      file: (doc, no) => safe('doc_file', { p_doc: doc, p_no: no }),
      auto: (id, kind, ref) => safe('folder_auto_open', { p_id: id, p_kind: kind, p_ref: ref }),
    },
    /* bendri dokumentai: skaito visa komanda; p – pavadinimas, versija ir iki kada susipažinti */
    lib: {
      state: async team => ok(await sb.rpc('lib_state', { p_team: team })),
      add: (team, p, name, data) => safe('lib_add', { p_team: team, p, p_name: name, p_data: data }),
      version: (doc, version, p, name, data) => safe('lib_new_version', { p_doc: doc, p_version: version, p, p_name: name, p_data: data }),
      save: async (doc, version, p) => ok(await sb.rpc('lib_save', { p_doc: doc, p_version: version, p })),
      active: async (doc, version, on) => ok(await sb.rpc('lib_active', { p_doc: doc, p_version: version, p_on: on })),
      file: (doc, no) => safe('lib_file', { p_doc: doc, p_no: no }),
      read: async (doc, no) => ok(await sb.rpc('lib_read', { p_doc: doc, p_no: no })),
      report: async doc => ok(await sb.rpc('lib_report', { p_doc: doc })),
      remind: async (doc, n) => ok(await sb.rpc('lib_remind', { p_doc: doc, p_n: n })),
    },
    /* inventorius: visas matomas sąrašas vienu skaitymu; from – keičiamo įrašo versija */
    stock: {
      state: async team => ok(await sb.rpc('inv_state', { p_team: team })),
      history: async (team, kind, id) => ok(await sb.rpc('inv_history', { p_team: team, p_kind: kind, p_id: id })),
      product: async (team, id, from, p) => ok(await sb.rpc('inv_save_product', { p_team: team, p_id: id, p_version: from, p })),
      box: async (team, id, from, p) => ok(await sb.rpc('inv_save_box', { p_team: team, p_id: id, p_version: from, p })),
      lot: async (team, id, from, p) => ok(await sb.rpc('inv_save_lot', { p_team: team, p_id: id, p_version: from, p })),
      ship: async (team, id, from, p) => ok(await sb.rpc('inv_save_ship', { p_team: team, p_id: id, p_version: from, p })),
      move: async (id, from, qty, box, place) => ok(await sb.rpc('inv_move_lot', { p_id: id, p_version: from, p_qty: qty, p_box: box, p_place: place })),
      norm: async (box, product, qty, pack) => ok(await sb.rpc('inv_set_norm', { p_box: box, p_product: product, p_qty: qty, p_pack: pack })),
      check: async (id, from, on, seal, gross) => ok(await sb.rpc('inv_check_box', { p_id: id, p_version: from, p_on: on, p_seal: seal, p_gross: gross })),
      load: async (id, from, boxes, pallet, on, force) => ok(await sb.rpc('inv_ship_boxes', { p_id: id, p_version: from, p_boxes: boxes, p_pallet: pallet, p_in: on, p_force: force })),
      scan: async (ship, box, action, place) => ok(await sb.rpc('inv_scan', { p_ship: ship, p_box: box, p_action: action, p_place: place })),
      setup: async (team, from, owners, warn) => ok(await sb.rpc('inv_save_setup', { p_team: team, p_version: from, p_owners: owners, p_warn: warn })),
    },
    /* komandos sudarymas: parinktieji, jų atsakymai, sudėties tvirtinimas (no – rotacija) */
    roster: {
      state: async id => ok(await sb.rpc('team_state', { p_id: id })),
      pick: async (id, no, version, list) => ok(await sb.rpc('team_pick', { p_id: id, p_no: no, p_version: version, p_list: list })),
      unpick: async (id, no, version, crew) => ok(await sb.rpc('team_unpick', { p_id: id, p_no: no, p_version: version, p_crew: crew })),
      answer: async (id, no, version, crew, state) => ok(await sb.rpc('team_answer', { p_id: id, p_no: no, p_version: version, p_crew: crew, p_state: state })),
      demoNotice: async (id, no, version, v) => ok(await sb.rpc('demo_team_notice', { p_id: id, p_no: no, p_version: version, p_channels: v.channels, p_message: v.message, p_rest: v.rest })),
      submit: async (id, no, version) => ok(await sb.rpc('team_submit', { p_id: id, p_no: no, p_version: version })),
      approve: async (id, no, version, v) => ok(await sb.rpc('team_approve', { p_id: id, p_no: no, p_version: version, p_by: v.by, p_doc: v.doc, p_on: v.on || null, p_name: v.name || '', p_data: v.data || '' })),
      reopen: async (id, no, version) => ok(await sb.rpc('team_reopen', { p_id: id, p_no: no, p_version: version })),
      depart: async (id, no, version) => ok(await sb.rpc('team_depart', { p_id: id, p_no: no, p_version: version })),
      undepart: async (id, no, version) => ok(await sb.rpc('team_undepart', { p_id: id, p_no: no, p_version: version })),
      change: async (id, no, version, v) => ok(await sb.rpc('team_change', { p_id: id, p_no: no, p_version: version, p_kind: v.kind, p_crew: v.crew, p_post: v.post || '', p_reason: v.reason })),
      decide: async (id, no, version, change, yes) => ok(await sb.rpc('team_decide', { p_change: change, p_version: version, p_yes: yes })),
      file: async (id, no) => ok(await sb.rpc('team_file', { p_id: id, p_no: no })),
    },
    /* personalas: narių sąrašas matantiems, kortelė su kontaktais – tik galintiems keisti */
    crew: {
      list: async team => ok(await sb.rpc('crew_list', { p_team: team })),
      card: async id => ok(await sb.rpc('crew_card', { p_id: id })),
      photo: async (id, known) => ok(await sb.rpc('crew_photo', { p_id: id, p_known: known })),
      savePhoto: async (id, version, data) => ok(await sb.rpc('save_crew_photo', { p_id: id, p_version: version, p_data: data })),
      files: async id => ok(await sb.rpc('crew_file_list', { p_id: id })),
      file: file => safe('crew_file', { p_file: file }),
      addFile: (id, f) => safe('add_crew_file', { p_id: id, p_kind: f.kind || null, p_title: f.title || '', p_name: f.name, p_data: f.data }),
      dropFile: async file => ok(await sb.rpc('drop_crew_file', { p_file: file })),
      badge: async id => ok(await sb.rpc('crew_badge', { p_id: id })),
      setup: async team => ok(await sb.rpc('crew_setup', { p_team: team })),
      saveRule: async (team, kind, version, p) => ok(await sb.rpc('save_doc_rule', { p_team: team, p_kind: kind, p_version: version, p })),
      badges: async team => ok(await sb.rpc('team_badges', { p_team: team })),
      issueBadge: async (id, version, until) => ok(await sb.rpc('issue_badge', { p_id: id, p_version: version, p_until: until })),
      badgeCards: async team => ok(await sb.rpc('badge_cards', { p_team: team })),
      badgeContact: async (team, version, contact, emergency) => ok(await sb.rpc('save_badge_contact', { p_team: team, p_version: version, p_contact: contact, p_emergency: emergency })),
      account: async (id, from, user) => ok(await sb.rpc('link_crew_account', { p_id: id, p_from: from, p_user: user })),
      myBadge: async photo => ok(await sb.rpc('my_badge', { p_photo: photo })),
      save: async (team, id, from, p) => ok(await sb.rpc('save_crew', { p_team: team, p_id: id, p_from: from, p })),
    },
    /* paties nario profilis; null – paskyra nesusieta su nario kortele arba šioje aplinkoje dar neįjungta */
    profile: {
      /* known – kurią nuotraukos versiją langas jau turi: ta pati iš naujo nesiunčiama */
      photo: async known => ok(await sb.rpc('my_photo', { p_known: known })),
      savePhoto: async (version, data) => ok(await sb.rpc('save_my_photo', { p_version: version, p_data: data })),
      results: async () => ok(await sb.rpc('my_results')),
      mine: async () => { const r = await sb.rpc('my_profile'); return r.error?.code === 'PGRST202' ? null : ok(r); },
      save: async (from, part, p) => ok(await sb.rpc('save_my_card', { p_from: from, p_part: part, p })),
      send: f => safe('send_my_crew_doc', { p_from: f.from || null, p_kind: f.kind || null, p_title: f.title || '', p_until: f.until || null, p_name: f.name, p_data: f.data }),
      takeBack: async id => ok(await sb.rpc('take_back_doc', { p_send: id })),
      /* Personalui: kas laukia patikros */
      sends: async team => { const r = await sb.rpc('crew_sends', { p_team: team }); return r.error?.code === 'PGRST202' ? [] : ok(r); },
      sentFile: id => safe('crew_sent_file', { p_send: id }),
      check: async (id, good, until, comment) => ok(await sb.rpc('check_crew_send', { p_send: id, p_ok: good, p_until: until || null, p_comment: comment })),
    },
    /* atranka: kandidatai, jų dokumentai ir komandos nustatymai */
    selection: {
      list: async team => ok(await sb.rpc('selection_list', { p_team: team })),
      card: async id => ok(await sb.rpc('candidate_card', { p_id: id })),
      setup: async (team, from, p) => ok(await sb.rpc('save_selection', { p_team: team, p_from: from, p })),
      save: async (team, id, from, p) => ok(await sb.rpc('save_candidate', { p_team: team, p_id: id, p_from: from, p })),
      stage: async (id, from, to) => ok(await sb.rpc('set_candidate_stage', { p_id: id, p_from: from, p_to: to })),
      end: async (id, on) => ok(await sb.rpc('end_candidate', { p_id: id, p_on: on })),
      talk: {
        plan: async (id, version, p) => ok(await sb.rpc('plan_talk', { p_id: id, p_version: version, p })),
        skip: async (id, version, reason) => ok(await sb.rpc('skip_talk', { p_id: id, p_version: version, p_reason: reason })),
        miss: async (id, version) => ok(await sb.rpc('miss_talk', { p_id: id, p_version: version })),
        save: async (id, version, p, done) => ok(await sb.rpc('save_talk', { p_id: id, p_version: version, p, p_done: done })),
      },
      invite: async id => ok(await sb.rpc('invite_candidate', { p_id: id })),
      check: async (id, doc, version, good, until, comment) => ok(await sb.rpc('check_candidate_doc', { p_id: id, p_doc: doc, p_version: version, p_ok: good, p_until: until || null, p_comment: comment })),
      file: (id, doc) => safe('candidate_file', { p_id: id, p_doc: doc }),
      member: async (id, by, on) => ok(await sb.rpc('make_member', { p_id: id, p_approved_by: by, p_approved_on: on })),
      /* paties kandidato puslapis */
      mine: async () => ok(await sb.rpc('my_selection')),
      send: (doc, version, v) => safe('send_my_doc', { p_doc: doc, p_version: version, p_answer: v.answer || '', p_until: v.until || null, p_name: v.name || '', p_data: v.data || '' }),
    },
    /* pilna nario anketa: pildo kandidatas, tikrina vedantis atranką; sveikatos dalis atiduodama atskirai */
    form: {
      mine: () => safe('my_form'),
      save: (version, answers, send) => safe('save_my_form', { p_version: version, p_answers: answers, p_send: send }),
      candidate: id => safe('candidate_form', { p_id: id }),
      check: async (id, version, good, comment) => ok(await sb.rpc('check_form', { p_id: id, p_version: version, p_ok: good, p_comment: comment })),
      crew: async id => ok(await sb.rpc('crew_form', { p_crew: id })),
      parts: id => safe('crew_form_parts', { p_crew: id }),
      health: id => safe('form_health', { p_form: id }),
    },
    /* klinika: lentelės tiesiogiai neskaitomos, duomenų bazė atiduoda tik tai, ką žmogui leidžia jo pareigos klinikoje */
    clinic: {
      state: async id => ok(await sb.rpc('clinic_state', { p_id: id })),
      card: async visit => ok(await sb.rpc('clinic_card', { p_visit: visit })),
      history: async id => ok(await sb.rpc('clinic_history', { p_id: id })),
      open: async (id, code, lead) => ok(await sb.rpc('clinic_open', { p_id: id, p_code: code, p_lead: lead })),
      staff: async (id, user, from, to) => ok(await sb.rpc('set_clinic_staff', { p_id: id, p_user: user, p_from: from, p_role: to })),
      fields: async (id, from, fields) => ok(await sb.rpc('save_clinic_fields', { p_id: id, p_from: from, p_fields: fields })),
      /* key sugalvojamas prieš siunčiant, todėl pakartota užklausa antro paciento nesukuria */
      register: async (id, key, template, p) => ok(await sb.rpc('clinic_register', { p_id: id, p_key: key, p_template: template, p })),
      urgent: async (id, key) => ok(await sb.rpc('clinic_urgent', { p_id: id, p_key: key })),
      saveReg: async (visit, version, p) => ok(await sb.rpc('clinic_save_reg', { p_visit: visit, p_version: version, p })),
      saveTriage: async (visit, version, p) => ok(await sb.rpc('clinic_save_triage', { p_visit: visit, p_version: version, p })),
      move: async (visit, version, to) => ok(await sb.rpc('clinic_move', { p_visit: visit, p_version: version, p_to: to })),
      screen: async (visit, version, p) => ok(await sb.rpc('clinic_screen', { p_visit: visit, p_version: version, p })),
      saveDoc: async (visit, version, p) => ok(await sb.rpc('clinic_save_doc', { p_visit: visit, p_version: version, p })),
      add: async (visit, version, what, key, at, p) => ok(await sb.rpc('clinic_add', { p_visit: visit, p_version: version, p_what: what, p_key: key, p_at: at, p })),
      void: async (visit, version, what, entry, reason) => ok(await sb.rpc('clinic_void', { p_visit: visit, p_version: version, p_what: what, p_entry: entry, p_reason: reason })),
      meds: async id => ok(await sb.rpc('clinic_meds', { p_id: id })),
      checkDrug: async (visit, version, entry, good, note) => ok(await sb.rpc('clinic_cd_check', { p_visit: visit, p_version: version, p_entry: entry, p_ok: good, p_note: note })),
      saveRef: async (visit, version, p) => ok(await sb.rpc('clinic_save_ref', { p_visit: visit, p_version: version, p })),
      refStep: async (visit, version, step, at, text) => ok(await sb.rpc('clinic_ref_step', { p_visit: visit, p_version: version, p_step: step, p_at: at, p_text: text })),
      ctrlDone: async (visit, version, entry, res, note) => ok(await sb.rpc('clinic_ctrl_done', { p_visit: visit, p_version: version, p_entry: entry, p_res: res, p_note: note })),
      newborn: async (visit, version, entry, key) => ok(await sb.rpc('clinic_newborn', { p_visit: visit, p_version: version, p_entry: entry, p_key: key })),
      registers: async id => ok(await sb.rpc('clinic_registers', { p_id: id })),
      follow: async id => ok(await sb.rpc('clinic_followup', { p_id: id })),
      finish: async (visit, version, rows) => ok(await sb.rpc('clinic_finish', { p_visit: visit, p_version: version, p_rows: rows })),
      mds: async (id, kind, extra) => ok(await sb.rpc('set_clinic_mds', { p_id: id, p_kind: kind, p_extra: extra })),
      report: async (id, day) => ok(await sb.rpc('clinic_report', { p_id: id, p_day: day || null })),
      approve: async (id, day, hash, note, reason) => ok(await sb.rpc('clinic_report_approve', { p_id: id, p_day: day, p_hash: hash, p_note: note, p_reason: reason })),
    },
    /* kas laukia mano sprendimo; null – šioje aplinkoje dar neįjungta */
    work: async team => { const r = await sb.rpc('my_work', { p_team: team }); return r.error?.code === 'PGRST202' ? null : ok(r); },
    notices: async () => ok(await sb.from('notices').select('id,audit_log(*)').is('read_at', null).order('id', { ascending: false })),
    noticeRead: async id => ok(await sb.rpc('notice_read', { p_id: id })),
    history: async before => { let q = sb.from('history').select('*').order('id', { ascending: false }).limit(100); if (before) q = q.lt('id', before); return ok(await q); },
  };
})();
