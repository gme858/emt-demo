/* Pristatymo puslapis. Produkto vardas keičiamas čia (NAME) ir index.html faile (title, description). */
{
/* senos nuorodos į prisijungimo langą (./#administravimas ir pan.) nukreipiamos į app.html */
if(['#pradzia','#darbai','#administravimas','#zurnalas','#d4shboard','#apzvalga','#planas','#prekes','#istorija'].includes(location.hash))location.replace('app'+location.hash);
const NAME='EMT Manager';
document.querySelectorAll('[data-n]').forEach(e=>e.textContent=NAME);
const $=i=>document.getElementById(i);
const row=(n,w,v,c)=>`<div class="row"><span>${n}</span><i style="--w:${w}%;--c:${c||'var(--mid)'}"></i><span>${v}</span></div>`;
$('call').innerHTML=[['Team leads',2,1],['Doctors',5,6],['Nurses',12,10],['Logistics',7,7],['Water and sanitation',1,2]].map(([n,y,k])=>row(n,Math.min(100,y/k*100),`${y} of ${k}`,y<k?'#e2611b':'')).join('');
$('stock').innerHTML=[['Box 03, fluids',60,60],['Box 07, dressings',120,120],['Box 14, airway',42,45],['Box 21, water tests',8,10],['Box 26, lighting',16,16]].map(([n,h,t])=>row(n,h/t*100,`${h} of ${t}`,h<t?'#e2611b':'')).join('')+'<p style="margin-top:18px"><b>To refill:</b> 3 items in box 14, 2 in box 21. <b>Next to expire:</b> box 03, in 11 weeks.</p>';
$('budget').innerHTML=[['Still to itemise',90],['Collecting quotes',110],['Ready to buy',60],['Being purchased',45],['Delivered',95]].map(([n,v])=>row(n,v/110*100,`€${v},000`)).join('');
let back=false;
const moves=()=>{
 const out=back?5:9;
 $('moves').innerHTML=`<div class="big"><div><b>${32-out}</b>at base</div><div><b>${out}</b>out</div><div><b>32</b>in the team</div></div>
 <div class="mv ${back?'':'late'}"><div><b>Group 2, coordination meeting</b>4 people, due back 14:00. ${back?'Returned 14:25.':'<strong>25 minutes overdue</strong>'}</div><button id="ret">${back?'Undo':'Mark as returned'}</button></div>
 <div class="mv"><div><b>Group 1, water point survey</b>5 people, on site, due back 16:00</div></div>
 <div class="mv"><div><b>Group 3, supply pick-up</b>3 people, planned to leave 15:30</div></div>`;
 $('ret').onclick=()=>{back=!back;moves();$('ret').focus()};
};
moves();
const tabs=[...document.querySelectorAll('[role=tab]')],bar=[['Sample mission','Local time 14:25'],['Sample call-out','60 people asked, 26 needed'],['Sample store','5 boxes shown'],['Sample project','Including VAT']];
const show=k=>tabs.forEach((t,i)=>{t.setAttribute('aria-selected',i===k);t.tabIndex=i===k?0:-1;$('p'+i).hidden=i!==k;if(i===k)[$('wt').textContent,$('ws').textContent]=bar[i]});
tabs.forEach((t,i)=>{t.onclick=()=>show(i);t.onkeydown=e=>{const d={ArrowRight:1,ArrowLeft:-1}[e.key];if(d){const k=(i+d+4)%4;show(k);tabs[k].focus()}}});
$('mods').innerHTML=[
['Projects','Yearly budget, purchases, supplier quotes and progress. Deadlines, delivery evidence and several projects side by side come later.','on','Works today'],
['Sign-in and access','One account for all parts, with a menu that shows only what you may use. Administrators confirm with a code from their phone.','on','Works in the demo'],
['Missions','Creating a mission or exercise, its stages and a log already run in the demo. Call-out, daily tasks, trips, documents and spending are being designed.','de','First part in demo'],
['Stock','Boxes, quantities, expiry dates, issue and return.','','Prototype'],
['Team','Members, skills, certificates and availability.','','Planned'],
['Partners','Other teams, working contacts and shared history.','','Planned'],
['Calendar','Missions, exercises, courses and deadlines from all parts together.','','Planned']
].map(([n,t,c,s])=>`<li><h3>${n}</h3><p>${t}</p><span class="st ${c}">${s}</span></li>`).join('');
/* jau prisijungusiam mygtukas atidaro aplikacijas; čia tik užrašas, prieigą tikrina app.html ir duomenų bazė */
try{if(Object.keys(localStorage).some(k=>/^sb-.*-auth-token$/.test(k)))document.querySelectorAll('[data-in]').forEach(e=>e.textContent='Open the demo')}catch{}
}
