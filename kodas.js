/* Kodas iš telefono prieš atidarant jautrius duomenis. KODAS() baigiasi, kai kodas priimtas; uždarius langą – klaida „cancelled“.
   Ar kodas neseniai įvestas, sprendžia duomenų bazė; čia tik paprašoma jį įvesti. */
(() => {
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])), t = key => esc(T(key));
let open = null;
window.KODAS = () => open ||= new Promise((yes, no) => {
  const d = document.createElement('dialog'); let done = false;
  d.className = 'kodas';
  d.setAttribute('aria-labelledby', 'kodasT');
  d.innerHTML = `<div class="in"><h2 id="kodasT">${t('codeTitle')}</h2><p>${t('codeText')}</p><p class="mut">${t(window.KODAS.why || 'codeWhy')}</p><form novalidate style="display:grid;gap:14px"><label>${t('code')}<input class="f code" inputmode="numeric" autocomplete="one-time-code" maxlength="7"></label>
    <p class="err" role="alert" hidden></p><div class="ft"><button type="button" class="b">${t('cancel')}</button><button class="b p">${t('confirm')}</button></div></form></div>`;
  const input = d.querySelector('input'), err = d.querySelector('.err'), [off, send] = d.querySelectorAll('button');
  off.onclick = () => d.close();
  d.addEventListener('close', () => { d.remove(); open = null; if (done) yes(); else no(Object.assign(new Error('cancelled'), { code: 'cancelled' })); });
  d.querySelector('form').onsubmit = async e => {
    e.preventDefault(); const code = input.value.replace(/\s/g, ''); err.hidden = true; send.disabled = true;
    try { if (!/^\d{6}$/.test(code)) throw { code: 'mfa_verification_failed' }; await EMT.code.verify(code); done = true; d.close(); return; }
    catch (x) { console.warn(x); err.textContent = T('errors.' + x?.code) || T('errors.other'); err.hidden = false; input.select(); }
    send.disabled = false;
  };
  document.body.append(d); d.showModal(); input.focus();
});
})();
