/* Mokymų kortelė pradžios lange ir kandidato puslapyje: ką dar reikia baigti.
   list – api.training.mine(), always – rodyti ir tada, kai nieko daryti nereikia (žmogui, kuris Mokymų sąraše aplikacijų nemato). */
window.MOKYMAI = (list, always) => {
  const todo = MOKYMAI.todo(list); if (!todo.length && !(always && list.length)) return '';
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  return `<a class="wait" href="mokymai"><b>${esc(T('train.title'))}</b><span>${todo.map(c => esc(MOKYMAI.line(c))).join('<br>') || esc(T(list.some(c => c.must) ? 'train.fine' : 'train.free'))}</span></a>`;
};
/* ką baigti ir ką apie tai parašyti – atskirai, kad nario langas galėtų rodyti savo eilutes */
{
  const dead = c => c.pass?.until && c.pass.until < c.today, back = c => c.open && c.cert?.status === 'back';
  /* prisegtas pažymėjimas laukia instruktoriaus: žmogui nieko daryti nereikia */
  const sent = c => c.cert?.status === 'sent' && !c.cert.kept;
  MOKYMAI.todo = list => list.filter(c => back(c) || c.must && c.open && !sent(c) && (!c.pass || dead(c)));
  const line = c => T('train.' + (back(c) ? 'back' : dead(c) ? 'renew' : c.due < c.today ? 'late' : 'due'), { name: c.title, date: dead(c) ? c.pass.until : c.due }) + (c.reminded ? '. ' + T('train.reminded') : '');
  Object.assign(MOKYMAI, { line, due: c => dead(c) ? c.pass.until : c.due, late: c => dead(c) || c.due < c.today });
}
/* Kvietimai į mokymus, į kuriuos dar neatsakyta arba kuriuose žmogus atrinktas; list – api.calls.mine() */
window.KVIETIMAS = list => {
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const { ask, go } = KVIETIMAS, rows = list.filter(c => ask(c) || go(c)); if (!rows.length) return '';
  return `<a class="wait" href="mokymai${rows.length === 1 ? '#i/' + encodeURIComponent(rows[0].id) : '#mano'}"><b>${esc(T('train.calls'))}</b><span>${rows.map(c => esc(T('train.' + (ask(c) ? c.stale ? 'callMoved' : 'callAsk' : 'callGo'), { name: c.title, date: ask(c) ? c.by : c.from }))).join('<br>')}</span></a>`;
};
/* ask – laukia atsakymo, go – žmogus atrinktas ir vyks */
Object.assign(KVIETIMAS, { ask: c => c.can && (!c.answer || c.stale), go: c => c.state === 'open' && c.picked && c.from >= c.today });
