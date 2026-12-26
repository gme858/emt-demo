/* Paties nario langas: jo pažymėjimas. Duomenų bazė atiduoda tik prisijungusio nario duomenis, kandidatui – nieko. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), m = (key, v) => t('mine.' + key, v);
async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    const access = await api.access(); if (!access || access.must_change || access.need_code) return location.replace('app');
    const lang = access.teams[0]?.lang; if (window.TEKSTAI[lang]) window.TKalba = document.documentElement.lang = lang;
    const [b] = await Promise.all([api.crew.myBadge(true), PAZYMEJIMAS.ready()]); if (!b) return location.replace('app');
    $('app').innerHTML = `<header class="top"><a class="b" style="display:flex;align-items:center;text-decoration:none;color:inherit" href="app">${t('home')}</a><h1>${m('title')}</h1><button class="b" data-do="out">${t('signOut')}</button></header><main style="max-width:860px">
      ${!b.code ? `<section class="box"><h2>${m('none')}</h2><p>${m('noneText')}</p></section>` : `<p class="box can ${b.valid ? 'yes' : 'no'}"><b>${m(b.valid ? 'valid' : 'over', { date: b.until })}</b></p>
      <div class="badges"><figure>${PAZYMEJIMAS.front(b)}<figcaption>${m('front')}</figcaption></figure><figure>${PAZYMEJIMAS.back(b)}<figcaption>${m('back')}</figcaption></figure></div>`}</main>`;
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button></div></main>`;
  }
}
const DO = { start, out: () => api.signOut() };
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (b) DO[b.dataset.do](); });
start();
})();
