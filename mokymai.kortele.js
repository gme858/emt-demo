/* Mokymų kortelė pradžios lange ir kandidato puslapyje: ką dar reikia baigti.
   list – api.training.mine(), always – rodyti ir tada, kai nieko daryti nereikia (žmogui, kuris Mokymų sąraše aplikacijų nemato). */
window.MOKYMAI = (list, always) => {
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const dead = c => c.pass?.until && c.pass.until < c.today, back = c => c.open && c.cert?.status === 'back';
  /* prisegtas pažymėjimas laukia instruktoriaus: žmogui nieko daryti nereikia */
  const sent = c => c.cert?.status === 'sent' && !c.cert.kept, todo = list.filter(c => back(c) || c.must && c.open && !sent(c) && (!c.pass || dead(c)));
  if (!todo.length && !(always && list.length)) return '';
  const line = c => T('train.' + (back(c) ? 'back' : dead(c) ? 'renew' : c.due < c.today ? 'late' : 'due'), { name: c.title, date: dead(c) ? c.pass.until : c.due }) + (c.reminded ? '. ' + T('train.reminded') : '');
  return `<a class="wait" href="mokymai"><b>${esc(T('train.title'))}</b><span>${todo.map(c => esc(line(c))).join('<br>') || esc(T(list.some(c => c.must) ? 'train.fine' : 'train.free'))}</span></a>`;
};
