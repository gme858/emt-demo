/* Šifravimo rakto sukūrimas: 256 atsitiktiniai bitai. Ženklas – tie patys 4 baitai, kuriuos „saugykla“ įrašo prie kiekvieno įrašo. */
(() => {
const $ = id => document.getElementById(id);
$('make').onclick = async () => {
  const raw = crypto.getRandomValues(new Uint8Array(32)), hash = new Uint8Array(await crypto.subtle.digest('SHA-256', raw));
  $('key').textContent = btoa(String.fromCharCode(...raw));
  $('mark').textContent = [...hash.subarray(0, 4)].map(b => b.toString(16).padStart(2, '0')).join('');
  $('out').hidden = false; $('make').hidden = true;
};
$('copy').onclick = () => navigator.clipboard.writeText($('key').textContent).then(() => { $('copy').textContent = 'Nukopijuota'; }, () => { $('copy').textContent = 'Pažymėkite ir kopijuokite ranka'; });
$('print').onclick = () => print();
})();
