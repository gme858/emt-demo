/* Išvaizda: šviesi ar tamsi tema (kiekvieno žmogaus) ir organizacijos logotipas bei spalvos (visos komandos).
   Įkeliama <head> dalyje po stilių, kad langas iškart būtų reikiamų spalvų. Paskutinė matyta išvaizda prisimenama
   naršyklėje, o prisijungus ją atnaujina backend.js (funkcija my_look). Neutralios spalvos yra lemtis.css ir app.css. */
window.TEMA = (() => {
  const KEY = 'lemtis-isvaizda', root = document.documentElement, night = matchMedia('(prefers-color-scheme: dark)');
  const NEUTRAL = { brand: '#0b5d4b', bar: '#14211c' }, INK = '#17201c', WHITE = '#ffffff';

  /* ---------- spalvų skaičiavimas (WCAG kontrastas) ---------- */
  const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16)), hex = a => '#' + a.map(x => Math.round(x).toString(16).padStart(2, '0')).join('');
  const mix = (a, b, part) => { const x = rgb(a), y = rgb(b); return hex(x.map((v, i) => v + (y[i] - v) * part)); };
  const light = h => { const [r, g, b] = rgb(h).map(v => (v /= 255) <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4); return .2126 * r + .7152 * g + .0722 * b; };
  const contrast = (a, b) => { const x = light(a), y = light(b); return (Math.max(x, y) + .05) / (Math.min(x, y) + .05); };
  /* spalva keičiama link „to“ tik tiek, kiek reikia, kad skirtųsi nuo visų fonų */
  const until = (c, to, need, ...on) => { for (let p = 0; p < 1; p += .02) { const x = mix(c, to, p); if (on.every(o => contrast(x, o) >= need)) return x; } return to; };
  const textOn = c => contrast(c, WHITE) >= 4.5 ? WHITE : contrast(c, INK) >= 4.5 ? INK : '#000000';

  /* look: { brand, bar }, tuščia – neutrali. Grąžina, ką pakeisti vienoje temoje */
  function vars(look, dark) {
    const v = {}; if (!look?.brand && !look?.bar) return v;
    const card = dark ? '#1a2320' : WHITE, page = dark ? '#0f1513' : '#eef0ec';
    const own = look.brand || NEUTRAL.brand, brand = dark ? until(own, WHITE, 3, card) : own, on = textOn(brand);
    const mut = dark ? '#a3b0aa' : '#56625c';
    /* fonas su spalvos atspalviu: jo tiek, kad ir pilkas tekstas liktų įskaitomas */
    let part = dark ? .3 : .14; while (part > .02 && contrast(mix(card, own, part), mut) < 4.5) part -= .02;
    const pale = mix(card, own, part), green = until(own, dark ? WHITE : '#000000', 4.5, card, page, pale);
    const bar = dark ? until(look.bar || NEUTRAL.bar, '#000000', 4.5, WHITE) : look.bar || NEUTRAL.bar, onBar = textOn(bar), over = onBar === WHITE;
    /* juostos paviršiai (užvesta, pasirinkta) šviesėja arba tamsėja į tą pusę, kurioje tekstas lieka įskaitomas */
    const face = part => { const x = mix(bar, onBar, part); return contrast(x, onBar) >= 4.5 ? x : mix(bar, over ? '#000000' : WHITE, part); };
    const barMut = until(mix(onBar, bar, .3), onBar, 4.5, bar, face(.14));
    if (look.brand) Object.assign(v, { brand, onBrand: on, brandH: mix(brand, on === WHITE ? '#000000' : WHITE, .22), green, pale, deep: until(own, '#000000', 7, WHITE), focus: until(own, dark ? WHITE : '#000000', 3, card, page) });
    if (look.bar) Object.assign(v, { dark: bar, onDark: onBar, darkM: barMut, darkL: mix(bar, onBar, .45), darkH: face(.12), darkN: face(.18), darkA: over ? WHITE : INK, onDarkA: over ? INK : WHITE, darkE: until('#ff9b70', onBar, 4.5, bar) });
    /* biudžeto langas (app.css) turi savo spalvų vardus */
    /* juostelės „detalizuota“ ir „suplanuota“ turi skirtis ir nuo juostos, ir viena nuo kitos */
    const plan = mix(bar, onBar, .32); let line = until(own, onBar, 3, bar); if (contrast(line, plan) < 2) line = until(line, onBar, 2, plan);
    return Object.assign(v, { sea: bar, onSea: onBar, seaLine: mix(bar, onBar, .25), seaMut: barMut, seaH: face(.1), seaOn: face(.14), seaPlan: plan, sky: line, over: until('#ff5c8a', onBar, 4.5, bar),
      tint: pale, btn: brand, btnInk: on, chart: green });
  }

  /* ---------- taikymas ---------- */
  const CLEAN = /^#[0-9a-f]{6}$/, PNG = /^[A-Za-z0-9+/=]+$/;
  const clean = l => l && { version: l.version | 0, team: l.team || null, brand: CLEAN.test(l.brand) ? l.brand : null, bar: CLEAN.test(l.bar) ? l.bar : null, plate: l.plate !== false, logo: PNG.test(l.logo || '') ? l.logo : null };
  /* PNG plotis ir aukštis įrašyti failo pradžioje */
  function size(logo) { const b = atob(logo.slice(0, 44)), n = i => (b.charCodeAt(i) << 24 | b.charCodeAt(i + 1) << 16 | b.charCodeAt(i + 2) << 8 | b.charCodeAt(i + 3)) >>> 0; return [n(16), n(20)]; }
  const css = v => Object.entries(v).map(([k, x]) => `--${k}:${x}`).join(';');
  let state = { theme: 'light', look: null };
  try { const s = JSON.parse(localStorage.getItem(KEY)); if (s) state = { theme: s.theme, look: clean(s.look) }; } catch { /* sugadintas įrašas – neutrali išvaizda */ }
  const sheet = document.createElement('style'); document.head.append(sheet);
  function logoCss(l) {
    if (!l?.logo) return '';
    const [w, h] = size(l.logo), high = 34, wide = Math.min(190, Math.round(high * w / h));
    return `--logo:url(data:image/png;base64,${l.logo});--logoW:${wide}px;--logoH:${high}px;--plate:${l.plate ? '#fff' : 'transparent'};--platePad:${l.plate ? 5 : 0}px`;
  }
  function apply() {
    const l = state.look, dark = state.theme === 'dark' || (state.theme === 'auto' && night.matches);
    root.dataset.theme = dark ? 'dark' : 'light';
    root.classList.toggle('logo', !!l?.logo);
    sheet.textContent = l ? `:root{${css(vars(l, false))};${logoCss(l)}}@media screen{:root[data-theme=dark]{${css(vars(l, true))}}}` : '';
  }
  const keep = () => { try { localStorage.setItem(KEY, JSON.stringify(state)); } catch { /* be atminties veikia tik šiame lange */ } };
  apply(); night.addEventListener('change', apply);
  addEventListener('storage', e => { if (e.key === KEY && e.newValue) { try { const s = JSON.parse(e.newValue); state = { theme: s.theme, look: clean(s.look) }; apply(); } catch { /* lieka kaip buvo */ } } });

  return {
    NEUTRAL, vars, contrast, size, css, logoCss, light,
    get theme() { return state.theme; }, get look() { return state.look; },
    setTheme(theme) { state.theme = ['light', 'dark', 'auto'].includes(theme) ? theme : 'light'; keep(); apply(); },
    /* bazės atsakymas: { theme, look }; look.same – versija nepasikeitė, todėl logotipas nesiųstas iš naujo */
    take(r, team = state.look?.team) {
      if (!r) return;
      state = { theme: ['light', 'dark', 'auto'].includes(r.theme) ? r.theme : 'light', look: r.look?.same ? state.look : clean(r.look && { ...r.look, team }) }; keep(); apply();
    },
  };
})();
