/* Įkeliamo dokumento paruošimas: bendras Personalui ir „Mano profiliui“ */
window.IKELIMAS = (() => {
  async function picture(file, max = 3000) {
    const b = await createImageBitmap(file), s = Math.min(1, max / Math.max(b.width, b.height)), e = document.createElement('canvas');
    e.width = Math.max(1, Math.round(b.width * s)); e.height = Math.max(1, Math.round(b.height * s));
    const g = e.getContext('2d'); g.imageSmoothingQuality = 'high'; g.fillStyle = '#fff'; g.fillRect(0, 0, e.width, e.height); g.drawImage(b, 0, 0, e.width, e.height); b.close();
    return e;
  }
  const base64 = file => new Promise((yes, no) => { const r = new FileReader(); r.onload = () => yes(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = no; r.readAsDataURL(file); });
  /* nuotrauka sumažinama iki skaitomo dydžio ir netenka vietos duomenų, PDF siunčiamas toks, koks yra; klaidos kodas – bad_photo arba big_file */
  async function read(file) {
    const stop = code => { throw Object.assign(new Error(code), { code }); };
    if (!file.type.startsWith('image/')) return file.size > 5242880 ? stop('big_file') : { name: file.name, data: await base64(file) };
    let url; try { url = (await picture(file, 2200)).toDataURL('image/jpeg', .85); } catch (e) { console.warn(e); stop('bad_photo'); }
    return { name: file.name.replace(/\.\w+$/, '') + '.jpg', data: url.slice(url.indexOf(',') + 1) };
  }
  return { picture, read };
})();
