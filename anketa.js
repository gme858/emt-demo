/* Pateiktos nario anketos rodymas: bendras Atrankai ir Personalui.
   Sveikatos dalį duomenų bazė atiduoda tik atskira užklausa ir tik turintiems teisę; atidarymas įrašomas į žurnalą. */
(() => {
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const k = key => esc(T('ank.' + key));
const parts = list => list.map(p => `<h4>${esc(p.name)}</h4><dl class="ans">${p.fields.map(f => { const v = Array.isArray(f.value) ? f.value.join(', ') : f.value; return `<dt>${esc(f.label)}</dt><dd${v ? '' : ' class="mut"'}>${v ? esc(v) : k('empty')}</dd>`; }).join('')}</dl>`).join('');
window.ANKETA = {
  view: f => parts(f.parts || []) + (f.health ? `<h4>${k('health')}</h4><div id="health">${f.see_health ? `<button type="button" class="b" data-do="health" data-id="${esc(f.id)}">${k('healthShow')}</button> <span class="mut">${k('healthLog')}</span>` : `<p class="mut">${k('healthHidden')}</p>`}</div>` : ''),
  health: async b => { b.disabled = true; try { const list = await EMT.form.health(b.dataset.id), box = document.getElementById('health'); if (box) box.innerHTML = parts(list); } catch (e) { b.disabled = false; throw e; } },
};
})();
