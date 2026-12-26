/* DEMO juosta. Rodoma tik tada, kai config.js įrašyta demo: true. */
if (window.EMT_CONFIG?.demo) {
  const b = document.createElement('div');
  b.className = 'demo';
  /* įkeliama po kalba.js; testavimo puslapis be jos, todėl lietuviškas */
  const say = (key, lt) => window.KALBA ? T('demo.' + key) : lt;
  b.innerHTML = `<strong>DEMO</strong> <span>${say('note', 'Duomenys pramanyti, tikrų čia neveskite.')}</span>`;
  /* testuotojams: pramanyti žmonės, dokumentai, nuotraukos ir QR kodai; naujame skirtuke, kad nedingtų pildoma forma. Misijos serveryje jų nėra */
  if (!window.EMT_CONFIG.base && !/\/testavimas(\.html)?$/.test(location.pathname)) b.insertAdjacentHTML('beforeend', ` <a href="testavimas.html" target="_blank" rel="noopener" style="color:inherit;font-weight:700">${say('tools', 'Testavimo įrankiai')}</a>`);
  document.body.prepend(b);
  document.title = 'DEMO – ' + document.title;
}
