/* Transporto patikra ir eismo įvykis: tie patys dialogai išvykose, komandos kelionėje ir nario lange.
   Tekstai imami iš isvykos.tekstai.js (isv.car) ir registras.tekstai.js (reg.crash). Langui reikia elemento #dlg. */
(() => {
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const C = (key, v) => T('isv.car.' + key, v), R = (key, v) => T('reg.' + key, v), K = key => T('reg.crash.' + key), dlg = document.getElementById('dlg');
const field = (name, label, value = '', extra = 'maxlength="200"', note = '') => `<label>${esc(label)}<input class="f" name="${name}" value="${esc(value)}" autocomplete="off" ${extra}>${note ? `<span class="mut">${esc(note)}</span>` : ''}</label>`;
const area = (name, label, max, note = '') => `<label>${esc(label)}<textarea class="f" name="${name}" maxlength="${max}">${''}</textarea>${note ? `<span class="mut">${esc(note)}</span>` : ''}</label>`;
const pick = (name, label, all) => `<label>${esc(label)}<select class="f" name="${name}"><option value="">${esc(K('unknown'))}</option>${Object.entries(all).map(([v, x]) => `<option value="${esc(v)}">${esc(x)}</option>`).join('')}</select></label>`;
/* go grąžina klaidos tekstą arba nieko (langas užsidaro) */
function form(title, body, button, go, cls = 'p') {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-pat="close">${esc(T('cancel'))}</button><button class="b ${cls}">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; const f = document.getElementById('dform'), err = document.getElementById('derr');
  f.onsubmit = async e => {
    e.preventDefault(); const all = f.querySelectorAll('.ft button'); all.forEach(b => { b.disabled = true; }); err.hidden = true;
    let r; try { r = await go(new FormData(f)); } catch (x) { console.warn(x); r = T('errors.' + x?.code) || T('errors.other'); }
    all.forEach(b => { b.disabled = false; }); if (r) { err.textContent = r; err.hidden = false; err.scrollIntoView({ block: 'nearest' }); } else dlg.close();
  };
}
dlg.addEventListener('click', e => {
  const b = e.target.closest('[data-pat]'); if (!b) return; if (b.dataset.pat === 'close') return dlg.close();
  b.disabled = true; navigator.geolocation.getCurrentPosition(p => { b.disabled = false; const f = dlg.querySelector('[name=c_gps]'); if (f) f.value = `${p.coords.latitude.toFixed(5)}, ${p.coords.longitude.toFixed(5)}`; },
    () => { b.disabled = false; const x = document.getElementById('derr'); if (x) { x.textContent = T('isv.f.hereFail'); x.hidden = false; } }, { timeout: 15e3, enableHighAccuracy: true });
});
const names = bad => bad.map(k => C('items')[k] || C('first')[k]).join('; ');
/* o.vehicle – automobilis jau žinomas; o.ask – įrašomas čia; o.first – ir nuomojamo automobilio punktai; o.skip – kurių klausti nereikia */
function check(o, send) {
  const list = all => Object.entries(all).filter(([k]) => !o.skip?.includes(k)), main = list(C('items')), first = o.first ? list(C('first')) : [], ticks = all => all.map(([k, x]) => `<label><input type="checkbox" name="good" value="${k}"><span>${esc(x)}</span></label>`).join('');
  form(C('title'), `${o.ask ? field('vehicle', C('which'), o.vehicle, 'maxlength="120" list="cars"') + `<datalist id="cars">${(o.cars || []).map(x => `<option value="${esc(x)}">`).join('')}</datalist>` : ''}<p>${!o.ask && o.vehicle ? `<b>${esc(o.vehicle)}</b>. ` : ''}${esc(C('tick'))}</p><fieldset class="pick">${ticks(main)}</fieldset>${first.length ? `<fieldset class="pick"><legend><b>${esc(C(o.ask ? 'stateTitle' : 'firstTitle'))}</b></legend>${ticks(first)}</fieldset>` : ''}${area('note', C('reason'), 500)}`, C('save'), d => {
    const good = d.getAll('good'), bad = [...main, ...first].map(([k]) => k).filter(k => !good.includes(k)), note = d.get('note').trim(), vehicle = o.ask ? d.get('vehicle').trim() : o.vehicle;
    if (o.ask && !vehicle) return T('errors.need_vehicle'); if (bad.length && !note) return `${bad.length > 3 ? C('left', { n: bad.length }) : `${C('badList')}: ${names(bad)}`}. ${T('errors.need_reason')}`;
    return send({ vehicle, bad, note });
  });
}
/* Pirmiausia tik tai, ką žmogus gali parašyti kelkraštyje; visa kita suskleista ir gali būti papildyta vėliau */
function crash(o, send) {
  const f = k => K('f')[k], yn = K('yn'), tz = o.tz || LAIKAS.HOME;
  form(R('crash.quick'), `<p class="tip warn" style="margin:0"><b>${esc(R('inc.first'))}</b> ${esc(R('crash.quickNote'))}</p>${area('what', R('inc.what'), 5000)}${field('place', R('inc.place'))}${navigator.geolocation ? `<button type="button" class="b" data-pat="here">${esc(T('isv.f.here'))}</button>` : ''}${field('c_gps', f('gps'))}
    ${field('hurt', R('inc.hurt'), '', 'type="number" min="0" max="1000" inputmode="numeric"', R('inc.hurtNote'))}${area('help', R('inc.help'), 1000, R('inc.helpNote'))}${field('c_vehicle', f('vehicle'), o.vehicle)}${pick('c_type', f('type'), K('types'))}${area('damage', R('inc.damage'), 1000)}${area('c_others', f('others'), 1000)}${pick('c_police', f('police'), yn)}
    <details><summary><b>${esc(R('crash.more'))}</b></summary><div style="display:grid;gap:14px;margin-top:14px">${field('at', R('f.at'), LAIKAS.toField(o.now || Date.now(), tz), 'type="datetime-local"', R('f.atNote'))}${field('c_driver', f('driver'), '', 'maxlength="200"', K('notes').driver)}${field('c_staff', f('staff'), o.staff)}${pick('c_weather', f('weather'), K('weathers'))}${pick('c_road', f('road'), K('roads'))}${pick('c_medical', f('medical'), yn)}${field('c_medical_by', f('medical_by'))}${field('c_police_by', f('police_by'))}${pick('c_report', f('report'), yn)}${pick('c_photos', f('photos'), yn)}${area('witnesses', R('inc.witnesses'), 1000, R('crash.witnessesNote'))}${area('c_measures', f('measures'), 1000)}</div></details>`, R('inc.send'), d => {
    if (!d.get('what').trim()) return T('errors.incident_what'); if (!d.get('at')) return T('errors.event_at');
    const p = { kind: 'traffic', crash: {} }; for (const [k, v] of d) if (k.startsWith('c_')) p.crash[k.slice(2)] = v; else p[k] = v;
    p.at = LAIKAS.fromField(p.at, tz); return send(p);
  }, 'bad');
}
/* kelionės atkarpos automobilių patikros */
const list = (checks, tz = LAIKAS.HOME) => checks.map(c => `<p>${esc(C('title'))}: <b>${esc(c.vehicle)}</b> <span class="tag ${c.bad.length ? 'soon' : 'good'}">${esc(c.bad.length ? C('bad', { n: c.bad.length }) : C('good'))}</span>${c.bad.length ? `<br>${esc(names(c.bad))}. ${esc(c.note)}` : ''}<br><span class="mut">${esc(c.by)}, ${esc(LAIKAS.show(c.at, tz))}</span></p>`).join('');
const ROAD = ['car', 'bus', 'truck'];
window.PATIKRA = { check, crash, list, ROAD, legCheck: (g, send) => check({ ask: true, first: true, skip: ['time'], cars: g.checks.map(c => c.vehicle), vehicle: '' }, send) };
})();
