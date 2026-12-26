/* Jautraus dokumento atidarymas. Pirma paprašoma kodo iš telefono, tada nuotrauka parodoma #dlg lange, o PDF – naujame skirtuke.
   FAILAS(mygtukas, { title, type, note, box, get }): get – užklausa, grąžinanti { name, type, data }; box – atidaryto #dlg vieta, kur nuotrauka parodoma jo neuždarant. Klaidą išmeta kviečiančiajam. */
window.FAILAS = async (b, { title, type, note, box, get }) => {
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])), dlg = document.getElementById('dlg');
  /* kodo paprašoma prieš atidarant skirtuką, kad langas liktų matomas */
  if (!await window.EMT.code.fresh()) try { await window.KODAS(); } catch { return; }
  const tab = type === 'application/pdf' ? window.open('', '_blank') : null; b.disabled = true;
  try {
    const r = await get();
    const img = r.type.startsWith('image/') && `<img class="scan" alt="${esc(r.name)}" src="data:${esc(r.type)};base64,${esc(r.data)}">`;
    if (img && box?.isConnected) { box.innerHTML = img; dlg.className = 'wide'; }
    else if (img) {
      dlg.className = 'wide'; dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><p class="mut">${esc(note)}</p>${img}<div class="ft"><button class="b p" data-do="close">${esc(T('done'))}</button></div></div>`;
      dlg.showModal(); dlg.scrollTop = 0;
    } else {
      const url = URL.createObjectURL(new Blob([Uint8Array.from(atob(r.data), x => x.charCodeAt(0))], { type: 'application/pdf' }));
      if (tab) tab.location = url; else location.assign(url);
      setTimeout(() => URL.revokeObjectURL(url), 60000);
    }
  } catch (e) { tab?.close(); throw e; } finally { b.disabled = false; }
};
