/* Paprasto žmogaus langų dalys: meniu, eilutė, svarbiausias darbas, failo pasirinkimas. Naudoja kandidato puslapis (kandidatas.js) ir nario langas (mano.js).
   Tekstai ateina jau apsaugoti (esc), adresai – tik iš kodo. Failo pasirinkimo tekstai – mano.tekstai.js, zm. */
window.ZMOGUS = (() => {
const svg = (d, n = 26) => `<svg width="${n}" height="${n}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const ICON = {
  home: '<path d="M3 11l9-7 9 7M6 9.5V20h12V9.5"/>', docs: '<path d="M6 3h8l4 4v14H6ZM14 3v4h4M9 12h6M9 16h6"/>', path: '<path d="M6 21V4M6 5h12l-3 4 3 4H6"/>',
  trips: '<path d="M3 7h11v9H3ZM14 10h4l3 3v3h-7"/><circle cx="7" cy="18" r="2"/><circle cx="17" cy="18" r="2"/>', me: '<circle cx="12" cy="8" r="4"/><path d="M4 21c1-5 4-7 8-7s7 2 8 7"/>', set: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
  help: '<circle cx="12" cy="12" r="9"/><path d="M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.7.3-1 .9-1 1.7M12 17h.01"/>', go: '<path d="M9 5l7 7-7 7"/>', ok: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
  photo: '<path d="M4 8h3l2-3h6l2 3h3v11H4Z"/><circle cx="12" cy="13" r="3.5"/>', file: '<path d="M12 16V4M7 9l5-5 5 5M4 16v4h16v-4"/>',
};
const icon = (name, n) => svg(ICON[name], n);
/* list: [adresas, ženklas, pavadinimas] */
const nav = (list, here, name) => `<nav class="znav" aria-label="${name}">${list.map(([href, i, text]) => `<a href="#${href}"${href === here ? ' aria-current="page"' : ''}>${icon(i)}<span>${text}</span></a>`).join('')}</nav>`;
const SIGN = { fix: '!', soon: '!', need: '', wait: '…', ok: '✓', extra: '+' };
/* visa eilutė yra nuoroda, todėl atskirų mygtukų joje nėra; kind – SIGN raktas, sign – kitas ženklas, pvz., dalies numeris, here – atidaryta eilutė, url – kitas langas */
const row = ({ href, name, text, kind, sign, here, url }) => `<a class="zrow" href="${url || '#' + href}"${here ? ' aria-current="step"' : ''}><span class="zi k-${kind}" aria-hidden="true">${sign ?? SIGN[kind]}</span><span class="grow"><b>${name}</b>${text ? `<span class="s${kind === 'fix' ? ' bad' : ''}">${text}</span>` : ''}</span>${icon('go', 20)}</a>`;
const now = ({ kick, title, text, href, button, calm, bad }) => `<section class="znow${calm ? ' calm' : bad ? ' bad' : ''}">${kick ? `<p class="k">${kick}</p>` : ''}<h3>${title}</h3>${text ? `<p>${text}</p>` : ''}${button ? `<a class="b" href="${href}">${button}</a>` : ''}</section>`;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])), z = (key, v) => esc(T('zm.' + key, v)), $ = id => document.getElementById(id);
/* „Fotografuoti“ siūloma tik lietimui valdomuose įrenginiuose: kompiuteryje mygtukas tiesiog atvertų failus, todėl ten – vieta failui atitempti. main – ar tai pagrindinis lango mygtukas */
function choose(main) {
  const button = (key, act, name, cls) => `<button class="b big ${cls}" type="button" id="${act}B">${name && icon(name, 22)}${z(key)}</button>`, p = main ? 'p' : '';
  return (matchMedia('(pointer:coarse)').matches ? button('photo', 'cam', 'photo', p) + button('chooseFile', 'pic', 'file', '') + `<p class="mut">${z('fileNote')}</p>` : `<div class="zdrop" id="drop">${icon('file', 40)}<b>${z('drop')}</b><p class="mut">${z('fileNote')}</p>${button('chooseFile', 'pic', '', p)}</div>`)
    + '<input type="file" id="cam" accept="image/*" capture="environment" hidden><input type="file" id="pic" accept="application/pdf,image/jpeg,image/png" hidden>';
}
function onFile(go) {
  for (const id of ['cam', 'pic']) { if ($(id)) $(id).onchange = e => go(e.target.files[0]); if ($(id + 'B')) $(id + 'B').onclick = () => $(id).click(); }
  const drop = $('drop'); if (!drop) return;
  drop.ondragover = e => { e.preventDefault(); drop.classList.add('on'); }; drop.ondragleave = () => drop.classList.remove('on'); drop.ondrop = e => { e.preventDefault(); drop.classList.remove('on'); go(e.dataTransfer.files[0]); };
}
/* nuotrauka sumažinama ir netenka vietos duomenų (ikelimas.js); url – tai, kas bus išsiųsta */
async function read(f) {
  if (!/^(application\/pdf|image\/)/.test(f.type)) throw Object.assign(new Error('bad_file'), { code: 'bad_file' });
  const x = await window.IKELIMAS.read(f); return { ...x, url: f.type.startsWith('image/') ? 'data:image/jpeg;base64,' + x.data : '' };
}
const chosen = (x, note = '') => `<section class="box"><div class="zpick">${x.url ? `<img src="${x.url}" alt="${z('chosenAlt')}">` : '<span>PDF</span>'}<div class="grow"><p><b>${esc(x.name)}</b></p><p class="mut">${z(x.url ? 'lookPhoto' : 'lookPdf')}</p></div></div>${note && `<p class="tip">${note}</p>`}</section>`;
/* narys be jokių modulių teisių: jo pradžia yra „Mano profilis“, ne aplikacijų langas */
const plain = team => !!team && !team.sys && !team.none && !Object.values(team.levels || {}).some(Boolean) && !team.items?.length;
return { icon, nav, row, now, choose, onFile, read, chosen, plain };
})();
