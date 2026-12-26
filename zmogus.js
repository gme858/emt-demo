/* Paprasto žmogaus langų dalys: meniu, eilutė, svarbiausias darbas. Naudoja kandidato puslapis (kandidatas.js).
   Tekstai ateina jau apsaugoti (esc), adresai – tik iš kodo. */
window.ZMOGUS = (() => {
const svg = (d, n = 26) => `<svg width="${n}" height="${n}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const ICON = {
  home: '<path d="M3 11l9-7 9 7M6 9.5V20h12V9.5"/>', docs: '<path d="M6 3h8l4 4v14H6ZM14 3v4h4M9 12h6M9 16h6"/>', path: '<path d="M6 21V4M6 5h12l-3 4 3 4H6"/>',
  help: '<circle cx="12" cy="12" r="9"/><path d="M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.7.3-1 .9-1 1.7M12 17h.01"/>', go: '<path d="M9 5l7 7-7 7"/>', ok: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
  photo: '<path d="M4 8h3l2-3h6l2 3h3v11H4Z"/><circle cx="12" cy="13" r="3.5"/>', file: '<path d="M12 16V4M7 9l5-5 5 5M4 16v4h16v-4"/>',
};
const icon = (name, n) => svg(ICON[name], n);
/* list: [adresas, ženklas, pavadinimas] */
const nav = (list, here, name) => `<nav class="znav" aria-label="${name}">${list.map(([href, i, text]) => `<a href="#${href}"${href === here ? ' aria-current="page"' : ''}>${icon(i)}<span>${text}</span></a>`).join('')}</nav>`;
const SIGN = { fix: '!', need: '', wait: '…', ok: '✓', extra: '+' };
/* visa eilutė yra nuoroda, todėl atskirų mygtukų joje nėra; kind – SIGN raktas, sign – kitas ženklas, pvz., dalies numeris, here – atidaryta eilutė */
const row = ({ href, name, text, kind, sign, here }) => `<a class="zrow" href="#${href}"${here ? ' aria-current="step"' : ''}><span class="zi k-${kind}" aria-hidden="true">${sign ?? SIGN[kind]}</span><span class="grow"><b>${name}</b>${text ? `<span class="s${kind === 'fix' ? ' bad' : ''}">${text}</span>` : ''}</span>${icon('go', 20)}</a>`;
const now = ({ kick, title, text, href, button, calm }) => `<section class="znow${calm ? ' calm' : ''}">${kick ? `<p class="k">${kick}</p>` : ''}<h3>${title}</h3>${text ? `<p>${text}</p>` : ''}${button ? `<a class="b" href="${href}">${button}</a>` : ''}</section>`;
return { icon, nav, row, now };
})();
