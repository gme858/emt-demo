/* Aplikacijų perjungėjas: kokias aplikacijas mato žmogus. Naudoja pradžios langas ir kiekviena aplikacija. */
(() => {
  /* aplikacijos, kurios jau veikia; kitos rodomos kaip dar kuriamos */
  const PAGES = { proj: 'biudzetas.html', kom: 'personalas.html', mis: 'misijos.html', atr: 'atranka.html', inv: 'inventorius.html', bib: 'bendri.html', mok: 'mokymai.html' };
  /* atidaromos ir tuščios: pirmą įrašą sukuria pats žmogus */
  const EMPTY = ['mis', 'kom', 'atr', 'inv', 'bib', 'mok'];

  /* teisės be savo lango: jos tik atveria daugiau duomenų kitose aplikacijose */
  const RIGHTS = ['svk', 'kvs'];

  /* ar modulis arba misijos dalis komandai išjungti (Administravimas → Moduliai); duomenų jų bazė vis tiek neatiduotų */
  window.ISJUNGTA = (team, id) => (team.off || []).includes(id);

  /* team – viena my_access() komanda: { sys, levels: {modulis: 0–3}, items: [{module, name, level}] } */
  window.APLIKACIJOS = team => {
    const out = [];
    for (const [id, [name, about]] of Object.entries(T('modules'))) {
      /* bendrus dokumentus skaito visa komanda (team.lib), teisė reikalinga tik juos kelti; į misijos serverį jie nekeliauja */
      if (id === 'bib' && window.EMT_CONFIG?.base) continue;
      const level = team.levels[id] || (id === 'bib' && team.lib ? 1 : 0), items = team.items.filter(i => i.module === id), see = items.filter(i => i.level === 1), edit = items.filter(i => i.level === 2);
      if (RIGHTS.includes(id) || (!level && !items.length)) continue;
      const names = a => a.map(i => i.name).join(', ');
      const can = level === 3 ? T('canAdmin')
        : level === 2 ? T('canEdit')
        : level === 1 ? (edit.length ? T('canSeeAllEdit', { edit: names(edit) }) : T('canSee'))
        : see.length && edit.length ? T('canSeeEdit', { see: names(see), edit: names(edit) })
        : edit.length ? T('canOnlyEdit', { edit: names(edit) })
        : T('canSome', { see: names(see) });
      /* jei išimtys paslepia visus projektus, atidaryti nėra ko */
      out.push({ id, name, about, can, href: PAGES[id] && (items.length || EMPTY.includes(id)) ? PAGES[id] : null });
    }
    const adm = Object.keys(T('modules')).filter(m => team.levels[m] === 3);
    if (team.sys || adm.length) out.push({ id: 'admin', name: T('admin'), about: T('adminAbout'), can: team.sys ? T('allModules') : T('onlyModules', { list: adm.map(m => T('modules')[m][0]).join(', ') }), href: './app#administravimas' });
    return out;
  };

  /* meniu biudžeto lango antraštėje */
  window.PERJUNGEJAS = access => {
    const box = document.getElementById('am'), btn = document.getElementById('apb'), menu = document.getElementById('apm');
    const show = on => { menu.hidden = !on; btn.setAttribute('aria-expanded', on); };
    const link = (text, href, current) => { const a = document.createElement('a'); a.href = href; a.textContent = text; if (current) a.setAttribute('aria-current', 'page'); menu.append(a); };
    menu.replaceChildren();
    link(T('home'), 'app');
    for (const a of APLIKACIJOS(access.teams[0])) if (a.href) link(a.name, a.href, a.id === 'proj');
    box.hidden = false;
    btn.onclick = () => show(menu.hidden);
    addEventListener('click', e => { if (!box.contains(e.target)) show(false); });
    addEventListener('keydown', e => { if (e.key === 'Escape' && !menu.hidden) { show(false); btn.focus(); } });
  };
})();
