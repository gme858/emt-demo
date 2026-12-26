/* Kalba: kokia kalba rodomi langų užrašai. Įkeliama iškart po visų *tekstai.js failų, prieš kitus lango failus.
   Eilė: žmogaus pasirinkta kalba, jos nesant – aplinkos (komandos) kalba. Paskutinė galiojusi prisimenama naršyklėje, todėl
   vertimai įkeliami dar prieš prisijungiant; pasikeitus kalbai langas perkraunamas.
   Lietuviškas rinkinys yra *tekstai.js failuose, kitos kalbos – kalbos/<kalba>/<tas pats vardas>.js. Ko ten nėra, rodoma lietuviškai. */
window.KALBA = (() => {
  const KEY = 'lemtis-kalba', PICKED = 'lemtis-kalba-pasirinkta', NAMES = { lt: 'Lietuvių', en: 'English', de: 'Deutsch' }, LOCALE = { lt: 'lt-LT', en: 'en-GB', de: 'de-DE' };
  const read = () => { try { return localStorage.getItem(KEY); } catch { return null; } };
  const now = NAMES[read()] ? read() : 'lt', plain = x => x && typeof x === 'object' && !Array.isArray(x);
  /* vertimas uždedamas ant lietuviško rinkinio: raktų tvarka lieka ta pati, o ko trūksta, lieka lietuviškai.
     Sąraše vertime gali būti mažiau tekstų (daugiskaita: [1, daugiau]); ne tekstai, pvz., lentelių vardai, paimami iš lietuviško */
  const over = (lt, x) => plain(lt) ? Object.fromEntries(Object.entries(lt).map(([k, v]) => [k, plain(x) && k in x ? over(v, x[k]) : v])) : Array.isArray(lt) && Array.isArray(x) ? [...x, ...lt.slice(x.length).filter(v => typeof v !== 'string')] : x;
  const join = (to, from) => { for (const [k, v] of Object.entries(from)) if (plain(v) && plain(to[k])) join(to[k], v); else to[k] = v; return to; };
  const words = {};
  /* kviečia vertimų failai */
  const add = (lang, part) => { join(words, part); TEKSTAI[lang] = over(TEKSTAI.lt, words); };
  if (now !== 'lt') {
    document.documentElement.lang = TKalba = now; TEKSTAI[now] = TEKSTAI.lt;
    /* įrašoma į dar skaitomą puslapį, kad vertimai būtų paruošti anksčiau nei kiti lango failai */
    const mine = new URL(document.currentScript.src).search.slice(3);
    for (const s of document.querySelectorAll('script[src*="tekstai.js"]')) {
      const [, name, v] = s.getAttribute('src').match(/^(?:([\w-]+)\.)?tekstai\.js(?:\?v=(\w+))?$/) || [];
      document.write(`<script src="kalbos/${now}/${name || 'bendra'}.js?v=${v || 0}-${mine}"><\/script>`);
    }
  }
  /* kalba įrašoma ir langas perkraunamas; jei naršyklė nieko neprisimena, lieka kaip buvo */
  function set(lang) {
    if (!NAMES[lang] || lang === now) return false;
    try { localStorage.setItem(KEY, lang); } catch { return false; }
    if (read() !== lang) return false;
    location.reload(); return true;
  }
  /* prisijungimo lange pasirinkta kalba tampa asmenine, jei žmogus savos dar neturi */
  const pick = lang => { try { sessionStorage.setItem(PICKED, lang); } catch { /* liks aplinkos kalba */ } if (!set(lang)) forget(); };
  const forget = () => { const x = (() => { try { return sessionStorage.getItem(PICKED); } catch { return null; } })(); try { sessionStorage.removeItem(PICKED); } catch { /* nėra ko */ } return x; };
  const own = a => NAMES[a?.lang] ? a.lang : null, env = a => NAMES[a?.teams?.[0]?.lang] ? a.teams[0].lang : 'lt';
  /* access – my_access() atsakymas. Jei kalba kita, langas perkraunamas ir atsakymo toliau nebelaukiama */
  async function take(access, save) {
    if (!access || access.must_change || access.need_code) return access;
    const picked = forget();
    if (NAMES[picked] && !own(access) && picked !== env(access) && 'lang' in access) { try { await save(picked); access.lang = picked; } catch (e) { console.warn(e); } }
    return set(own(access) || env(access)) ? new Promise(() => {}) : access;
  }
  return { NAMES, now, locale: LOCALE[now], add, set, pick, take, own, env,
    /* skaičius iš laukelio ar bazės („36.6“) rodomas su tos kalbos dešimtainiu ženklu */
    dec: s => now === 'en' ? String(s) : String(s).replace('.', ','),
    /* užrašas sakinio viduryje: vokiečių kalba daiktavardžiai lieka didžiąja raide */
    low: s => now === 'de' ? s : s.toLowerCase(),
    /* pavadinimas kabutėse */
    q: s => now === 'en' ? `“${s}”` : `„${s}“`,
    num: (n, digits = 1) => new Intl.NumberFormat(LOCALE[now], { maximumFractionDigits: digits }).format(n) };
})();
