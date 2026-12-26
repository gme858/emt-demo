/* Nario nuotraukos parinkimas ir apkarpymas: Personalas (personalas.js) ir pats narys (mano.js). Tekstai – kom.photo.
   Apkarpoma čia, į duomenų bazę siunčiamas tik rezultatas: 1000 × 1000 taškų JPG, be originale buvusių vietos ir telefono duomenų.
   form – lango dialogo funkcija, has – ar nuotrauka jau yra (rodomas mygtukas data-do="photoOff"), save(base64) – išsaugo */
window.NUOTRAUKA = ({ form, has, save }) => {
  const $ = id => document.getElementById(id), k = key => T('kom.photo.' + key).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const PW = 1000, PH = 1000, MIN = 450; /* 450 taškų – apie 38 mm spausdinant 300 taškų colyje */
  let img = null, x = 0, y = 0, turn = 0;
  form(T('kom.photo.title'), `<p class="mut">${k('demo')}</p><p>${k('tips')}</p><label>${k('file')}<input class="f" style="padding-top:10px" type="file" id="pfile" accept="image/jpeg,image/png,image/webp"></label>
    <div class="crop" id="crop" hidden><p class="mut" id="cropNote">${k('move')}</p><div><canvas id="cut" width="${PW}" height="${PH}" tabindex="0" role="img" aria-label="${k('area')}" aria-describedby="cropNote"></canvas><i></i></div>
      <label>${k('zoom')}<input type="range" id="zoom" min="1" max="4" step="0.02" value="1"></label><p class="tip warn" style="margin:0" id="small" role="status" hidden>${k('small')}</p></div>
    ${has ? `<button type="button" class="b t bad" style="justify-self:start" data-do="photoOff">${k('remove')}</button>` : ''}`, T('save'), async () => {
    if (!img) return T('errors.need_photo');
    const url = $('cut').toDataURL('image/jpeg', .9); await save(url.slice(url.indexOf(',') + 1));
  });
  const cut = $('cut'), g = cut.getContext('2d'), scale = () => Math.max(PW / img.width, PH / img.height) * $('zoom').value;
  const paint = () => {
    const s = scale(), keep = (v, half, all) => Math.min(Math.max(v, half), all - half);
    x = keep(x, PW / 2 / s, img.width); y = keep(y, PH / 2 / s, img.height);
    g.imageSmoothingQuality = 'high'; g.drawImage(img, PW / 2 - x * s, PH / 2 - y * s, img.width * s, img.height * s); $('small').hidden = PW / s >= MIN;
  };
  const move = (dx, dy) => { const s = scale(); x -= dx / s; y -= dy / s; paint(); };
  $('pfile').onchange = async e => {
    const file = e.target.files[0], my = ++turn, err = $('derr'); if (!file) return; err.hidden = true;
    let next; try { next = await IKELIMAS.picture(file); } catch (w) { console.warn(w); }
    if (my !== turn || !cut.isConnected) return;
    img = next || null; $('crop').hidden = !img;
    if (!img) { err.textContent = T('errors.bad_photo'); err.hidden = false; return; }
    $('zoom').value = 1; x = img.width / 2; y = img.height / 2; paint();
  };
  $('zoom').oninput = paint;
  cut.onpointerdown = e => cut.setPointerCapture(e.pointerId);
  cut.onpointermove = e => { if (cut.hasPointerCapture(e.pointerId) && e.isPrimary) { const r = PW / cut.clientWidth; move(e.movementX * r, e.movementY * r); } };
  cut.onkeydown = e => { const d = { ArrowLeft: [-20, 0], ArrowRight: [20, 0], ArrowUp: [0, -20], ArrowDown: [0, 20] }[e.key]; if (d) { e.preventDefault(); move(...d); } };
};
