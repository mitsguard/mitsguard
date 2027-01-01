'use strict';
/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}. BSD 2-Clause licence.
 *
 * {{PRODUCT_NAME}} interface: layout, navigation and shared parts. No external libraries.
 * All data comes from the OPNsense API with the session of the logged-in user, so the
 * firewall itself checks every permission. Pages without a new version yet are the regular
 * OPNsense pages, shown inside this layout (#/p/<address>).
 *
 * h`...` escapes every value. Only values made by h or Safe are inserted as HTML.
 */
class Safe{constructor(s){this.s=s}toString(){return this.s}}
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';');
const out=v=>v instanceof Safe?v.s:Array.isArray(v)?v.map(out).join(''):v===false||v==null?'':esc(v);
const h=(t,...a)=>new Safe(t.reduce((r,s,i)=>r+out(a[i-1])+s));
const $=(q,e=document)=>e.querySelector(q),$$=(q,e=document)=>[...e.querySelectorAll(q)];
const P={dash:'M4 13a8 8 0 1 1 16 0M12 13l4-4M5 18h14',shield:'M12 3l8 3v6c0 5-3.5 8-8 9-4.500-1-8-4-8-9V6z',net:'M9 3h6v5H9zM3 16h6v5H3zM15 16h6v5h-6zM12 8v4M6 16v-4h12v4',policy:'M4 5h16M4 10h16M4 15h10M17 15l2 2 3-4',vpn:'M7 11V8a5 5 0 0 1 10 0v3M5 11h14v9H5zM12 15v2',log:'M6 3h9l4 4v14H6zM9 11h7M9 15h7',cog:'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM12 3v3M12 18v3M3 12h3M18 12h3M5.600 5.600l2.100 2.100M16.300 16.300l2.100 2.100M18.400 5.600l-2.100 2.100M7.700 16.300l-2.100 2.100',search:'M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM16 16l5 5',bell:'M6 16V11a6 6 0 0 1 12 0v5l2 2H4zM10 21h4',user:'M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM4 21c0-4 4-6 8-6s8 2 8 6',help:'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM9.500 9.500a2.500 2.500 0 1 1 3.500 2.300c-.7.4-1 .9-1 1.700M12 17v.1',right:'M9 6l6 6-6 6',down:'M6 9l6 6 6-6',plus:'M12 5v14M5 12h14',edit:'M4 20l1-4L16 5l3 3L8 19z',copy:'M9 9h11v11H9zM5 15H4V4h11v1',del:'M5 7h14M10 7V4h4v3M7 7l1 13h8l1-13',grip:'M9 6v.1M9 12v.1M9 18v.1M15 6v.1M15 12v.1M15 18v.1',ok:'M5 12l5 5 9-10',x:'M6 6l12 12M18 6L6 18',host:'M4 5h16v11H4zM9 20h6M12 16v4',range:'M4 12h16M7 8l-4 4 4 4M17 8l4 4-4 4',globe:'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18',group:'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z',svc:'M4 7h16v10H4zM8 7v10M16 7v10',clock:'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7v5l3 2',refresh:'M20 11a8 8 0 1 0-2 6M20 5v6h-6',more:'M5 12v.1M12 12v.1M19 12v.1',size:'M4 9V4h5M20 15v5h-5M4 4l6 6M20 20l-6-6',menu:'M4 6h16M4 12h16M4 18h16',magic:'M5 19L16 8M14 4v4M12 6h4M19 11v4M17 13h4',bug:'M8 9h8v7a4 4 0 0 1-8 0zM9 9a3 3 0 0 1 6 0M3 13h5M16 13h5M4 7l4 3M20 7l-4 3M4 20l4-3M20 20l-4-3',filter:'M4 5h16l-6 8v6l-4-2v-4z',chart:'M4 20V4M4 20h16M8 16v-4M12 16V8M16 16v-7',disk:'M4 6h16v12H4zM8 14h.1M12 14h4',route:'M6 19a2 2 0 1 0 0-.1M18 5a2 2 0 1 0 0-.1M8 19h8a3 3 0 0 0 0-7H8a3 3 0 0 1 0-7h8',cert:'M5 4h14v11H5zM9 15v6l3-2 3 2v-6',nat:'M4 8h14l-4-4M20 16H6l4 4',lock:'M7 11V8a5 5 0 0 1 10 0v3M5 11h14v9H5z',app:'M4 4h16v16H4zM4 9h16M8 14h8',game:'M7 8h10a4 4 0 0 1 4 5l-1 4a2 2 0 0 1-4 0l-1-2H9l-1 2a2 2 0 0 1-4 0l-1-4a4 4 0 0 1 4-5zM8 10v3M6.500 11.500h3M16 11.500v.1',tools:'M4 7h10M18 7h2M14 5v4M4 17h2M10 17h10M8 15v4'};
const I=n=>h`<svg class="i" viewBox="0 0 24 24" aria-hidden="true" ${(n==='grip'||n==='more')&&new Safe('style="stroke-width:3.2"')}><path d="${P[n]||P.app}"/></svg>`;
/* the same shield as branding/logo/logo-white.svg */
const LOGO=new Safe('<svg viewBox="0 0 64 64" aria-hidden="true"><defs><linearGradient id="lg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{{COLOR_ACCENT}}"/><stop offset="1" stop-color="{{COLOR_PRIMARY_LIGHT}}"/></linearGradient></defs><g fill="none" stroke="url(#lg)" stroke-linejoin="round"><path d="M32 3 57 11.500V30C57 46.500 46.500 56.500 32 61 17.500 56.500 7 46.500 7 30V11.500Z" fill="{{COLOR_DARK_2}}" stroke-width="3.500"/><path d="M20 44V21l12 12 12-12v23" stroke-width="5.500" stroke-linecap="round"/></g><circle cx="32" cy="44" r="3.400" fill="{{COLOR_ACCENT}}"/></svg>');

/* ---------- API ---------- */
class ApiError extends Error{constructor(status,data){super(status===403?'Your account has no permission for this.':data?.errorMessage||'The firewall did not answer correctly ('+status+').');this.status=status;this.data=data}}
let ctl=new AbortController(),saving=0;
/* questions of a page the user has left are cancelled, so the next page does not wait for them */
const READ=/\/(search|get|list|query|status|show|totals|top)[a-z_]*(\/|\?|$)/i;
let busyN=0;const queue=[];
async function api(url,body,keep){
 const o={credentials:'same-origin',headers:{'X-CSRFToken':BOOT.csrf,'X-Requested-With':'XMLHttpRequest'}};
 if(body!==undefined){o.method='POST';o.headers['Content-Type']='application/json';o.body=JSON.stringify(body)}
 if(!keep&&(body===undefined||READ.test(url)))o.signal=ctl.signal;
 /* few questions at a time: the firewall answers them faster, and clicks do not wait behind them */
 const slot=!!o.signal;if(slot&&busyN>=3)await new Promise(ok=>queue.push(ok));if(slot)busyN++;
 let r;try{if(o.signal?.aborted)throw new DOMException('','AbortError');r=await fetch(url,o)}catch(e){if(e.name==='AbortError')throw new ApiError(-1,{errorMessage:'Stopped'});throw new ApiError(0,{errorMessage:'The firewall cannot be reached. Check the connection.'})}finally{if(slot){busyN--;queue.shift()?.()}}
 if(r.status===401){location.href='/';throw new ApiError(401)}
 /* without permission OPNsense sends the user to the start page; after a logout to the login page */
 if(r.redirected){const t=await r.text();if(t.includes('usernamefld')){location.href='/';throw new ApiError(401)}throw new ApiError(403)}
 let d=null;try{d=await r.json()}catch{if(r.ok)throw new ApiError(r.status)}
 if(!r.ok)throw new ApiError(r.status,d);
 return d;
}
const store={get(k,d){try{return JSON.parse(localStorage.getItem('mg.'+k))??d}catch{return d}},set(k,v){try{localStorage.setItem('mg.'+k,JSON.stringify(v))}catch{}},del(k){try{localStorage.removeItem('mg.'+k)}catch{}}};
/* numbers */
const num=n=>Number(n||0).toLocaleString('en-US');
const size=(b,u=['B','KB','MB','GB','TB'],k=1024)=>{let i=0;b=+b||0;while(b>=k&&i<u.length-1){b/=k;i++}return(b<10&&i?b.toFixed(1):Math.round(b))+' '+u[i]};
const rate=b=>size(b,['bit/s','kbit/s','Mbit/s','Gbit/s'],1000);
/* the API gives translated texts with HTML entities in some places */
const plain=s=>new DOMParser().parseFromString(String(s??''),'text/html').body.textContent;

/* ---------- pages and navigation ---------- */
const pages={},after={},PARENT={};
let route='dash',arg='',nav='dash',run=0,timers=[],sources=[],hist=null;
const frameUrl=u=>'#/p'+u.replace('#','~');
const href=i=>i.native?'#/'+i.id:frameUrl(i.url);
/* the edition's own page for an OPNsense address, if there is one */
const pageUrl=u=>{const i=allItems().find(x=>x.url===u&&u!=='/ui/edition/app');return i?href(i):frameUrl(u)};
const allItems=()=>BOOT.menu.flatMap(g=>g.items.map(i=>({...i,group:g.name})));
/* the menu entry an OPNsense page belongs to, also for its sister pages */
const framed=u=>{const l=allItems().filter(i=>!i.native);return l.find(i=>i.url===u)||l.find(i=>i.url.split('#')[0]===u.split('#')[0])||l.find(i=>i.also?.some(p=>u.startsWith(p)))};
const every=(sec,f)=>{const id=run;timers.push(setInterval(()=>{if(id===run&&!document.hidden)f()},sec*1000))};
const stream=(url,f)=>{const s=new EventSource(url),id=run;sources.push(s);s.onmessage=e=>{if(id!==run)return s.close();try{f(JSON.parse(e.data))}catch{}};return s};

function sidebar(){
 const s=BOOT.setup,done=s?Object.values(s).filter(x=>x==='done').length:0,all=s?Object.keys(s).length:0;
 return h`${s&&h`<a class="guide ${route==='setup'&&'on'}" href="#/setup" title="Setup guide">${I('magic')}<div class="t">Setup guide<small>${done===all?'All steps done':`${done} of ${all} steps done`}</small><i><u style="width:${100*done/all}%"></u></i></div></a>`}
 ${BOOT.menu.map(g=>h`<div class="grp ${g.items.some(x=>x.id===nav)&&'open'}"><button title="${g.name}" aria-expanded="${g.items.some(x=>x.id===nav)}">${I(g.icon)}<span class="t">${g.name}</span>${new Safe(I('right').s.replace('class="i"','class="i ch"'))}</button><nav>${g.items.map(i=>h`<a href="${href(i)}" class="${i.id===nav&&'on'}">${I(i.icon)}<span class="t">${i.label}</span></a>`)}</nav></div>`)}
 <div class="foot"><a href="#/advanced" class="${route==='advanced'&&'on'}" title="Advanced settings">${I('tools')}<span class="t">Advanced settings</span></a></div>`}
const shell=()=>h`<header class="top"><a class="logo" href="#/dash" style="color:#fff;text-decoration:none">${LOGO}<span>{{NAME_BOLD}}<b>{{NAME_LIGHT}}</b></span></a><button class="ib" data-mini title="Compact menu" aria-label="Compact menu">${I('menu')}</button>
 <div class="dev">${BOOT.host}<small>${BOOT.version} (${BOOT.base})</small></div>${BOOT.readonly&&h`<span class="sample">Read only</span>`}
 <div class="search">${I('search')}<input placeholder="Search pages and settings" aria-label="Search pages and settings" id="q" autocomplete="off"><div id="qr"></div></div>
 <span class="hm"><button class="ib" data-drop="bell" aria-label="Notifications" title="Notifications">${I('bell')}<span id="bn"></span></button></span>
 <span class="hm"><button class="ib" data-drop="help" aria-label="Help" title="Help">${I('help')}</button></span>
 <span class="hm"><button class="ib" data-drop="user" aria-label="Account">${I('user')} ${BOOT.user}</button></span></header>
 <aside class="side"></aside><main></main>`;

/* first login: nothing else opens before the first password is replaced */
function firstPassword(){
 document.title='Choose your password | {{PRODUCT_NAME}}';
 document.body.innerHTML=out(h`<div class="fp"><section class="card"><div class="fl">${LOGO}<span>{{NAME_BOLD}}<b>{{NAME_LIGHT}}</b></span></div><form class="b"><h1>Choose your own password</h1><p>You are logged in with the first password. Replace it now. The setup guide opens next.</p>
  <label>User<input value="${BOOT.user}" autocomplete="username" readonly></label><label>New password<input type="password" name="password" autocomplete="new-password" autofocus><small>At least 10 characters. A short sentence is easy to remember.</small></label><div class="fe" data-e="password"></div>
  <label>Repeat it<input type="password" name="confirm" autocomplete="new-password"></label><div class="fe" data-e="confirm"></div><div class="fe" data-e=""></div><button class="btn p">Save password</button><p class="mut">The first password then disappears from the screen of the firewall. Use the new one there too.</p></form></section></div>`);
 const f=$('.fp form'),err=(k,t)=>{($(`[data-e="${k}"]`,f)||$('[data-e=""]',f)).textContent=t};f.password.focus();
 f.onsubmit=async e=>{e.preventDefault();$$('.fe',f).forEach(x=>x.textContent='');const b=$('button',f);b.disabled=true;b.textContent='Saving';
  try{const r=await api('/api/edition/setup/password',{password:f.password.value,confirm:f.confirm.value});if(r.result==='saved'){BOOT.newpw=false;if(r.steps)BOOT.setup=r.steps;document.body.innerHTML='';if(BOOT.setup&&BOOT.setup.backup!=='done'&&location.hash!=='#/setup')location.hash='#/setup';else go();return}for(const[k,t]of Object.entries(r.validations||{'':'The password could not be saved.'}))err(k,plain(t))}
  catch(x){err('',x.message)}b.disabled=false;b.textContent='Save password'}
}
/* the menu: compact on tablets until somebody opens it, a drawer on phones */
const MQ=[matchMedia('(max-width:767px)'),matchMedia('(max-width:1023px)')];
const menuSize=()=>document.body.classList.toggle('mini',MQ[0].matches?false:MQ[1].matches?!store.get('wide',false):store.get('mini',false));
const setMini=on=>{MQ[1].matches?store.set('wide',!on):store.set('mini',on);menuSize()};
MQ.forEach(m=>m.addEventListener('change',()=>{document.body.classList.remove('side-open');menuSize()}));
addEventListener('keydown',e=>{if(e.key==='Escape')document.body.classList.remove('side-open')});
async function go(){
 if(BOOT.newpw&&!BOOT.readonly)return firstPassword();
 const id=++run;timers.forEach(clearInterval);timers=[];sources.forEach(s=>s.close());sources=[];/* a save that is still running goes on in the background */if(!saving)ctl.abort();ctl=new AbortController();$('.panel')?.remove();
 const p=location.hash.slice(2)||'dash';
 if(p.startsWith('p/')){route='p';arg=p.slice(1).replace('~','#')}else[route,arg='']=p.split('/');
 const f=route==='p'&&framed(arg);
 nav=f?f.id:PARENT[route]||route;
 menuSize();document.body.classList.remove('side-open');
 if(!$('main')){document.body.innerHTML=out(shell());notices()}
 $('.side').innerHTML=out(sidebar());closeDrops();
 const m=$('main');
 try{
  if(route!=='p')m.innerHTML=out(h`<div class="load">Loading</div>`);
  const html=await(pages[route]||pages.none)(arg);
  if(id!==run)return;
  m.innerHTML=out(html);charts_(m);await after[route]?.(arg);
 }catch(e){if(id===run)m.innerHTML=out(h`${errorBox(e)}`);if(!(e instanceof ApiError))console.error(e)}
 const t=f?f.label:$('main h1')?.textContent;document.title=(t?t+' | ':'')+'{{PRODUCT_NAME}}';
}
addEventListener('hashchange',()=>{if(hist===location.hash){hist=null;return}go()});
const errorBox=e=>e.status===404?h`<div class="err">This page needs a plugin that is not installed.<br><a class="btn s" href="#/plugins">Go to Plugins</a></div>`:h`<div class="err">${e.message}<br><button class="btn s" data-again>Try again</button></div>`;

/* OPNsense's own page inside this layout; the theme script hides its menu there */
pages.p=a=>h`<div class="frame"><div class="fh" id="fh"><a href="#/advanced">Advanced settings</a></div><iframe title="Settings page" src="${/^\/(?![\/\\])/.test(a)?a:'/ui/core/dashboard'}"></iframe></div>`;
/* the name of the page above it, and its sister pages as tabs */
async function frameHead(u){const e=$('#fh'),t=await getTree().catch(()=>[]);if(!e||!e.isConnected)return;const x=t.find(p=>p.url===u)||t.find(p=>p.url.split('#')[0]===u.split('#')[0]);if(!x){e.innerHTML=out(h`<a href="#/advanced">Advanced settings</a>`);return}
 const up=x.path.slice(0,-1).join('|'),l=x.path.length>2?t.filter(p=>p.path.length===x.path.length&&p.path.slice(0,-1).join('|')===up):[],tabs=advLinks(l),here=x.url.split('#')[0],me=framed(u);
 const crumb=h`<div>${me?h`${me.group}<i>›</i>${me.label}`:h`<a href="#/advanced">Advanced settings</a><i>›</i>${advName(x.path[0])}${x.path.slice(1).map(p=>h`<i>›</i>${p}`)}`}</div>`;
 e.innerHTML=out(h`<h1>${me?me.label:x.path.length>2?(/^(Settings|Diagnostics)$/.test(x.path.slice(1,-1).join())?x.path[0]+' '+x.path[1].toLowerCase():x.path.slice(1,-1).join(' ')):x.path.at(-1)}</h1>${crumb}${tabs.length>1&&h`<nav class="tabs">${tabs.map(([k,n])=>h`<a href="${frameUrl(k)}" class="${(k===x.url||k===here)&&'on'}">${n.split(', ').at(-1)}</a>`)}</nav>`}`)}
after.p=()=>{const f=$('iframe');f.onload=()=>{let u;try{const l=f.contentWindow.location;u=l.pathname+l.search+l.hash;if(l.pathname.startsWith('/ui/edition/app')){f.contentWindow.location.replace('about:blank');location.hash=l.hash||'#/dash';return}}catch{return}
  if(u==='about:blank'||u==='blank')return;frameHead(u);const n=frameUrl(u);if(n!==location.hash){hist=n;history.replaceState(null,'',n);const i=framed(u);if(i&&i.id!==nav){nav=i.id;$('.side').innerHTML=out(sidebar())}hist=null}}};
pages.none=()=>h`${ph('Page not found')}<a href="#/dash">Go to the dashboard</a>`;

/* every page of OPNsense that this user may open */
let tree;
const getTree=async()=>tree??=(await api('/api/core/menu/search',undefined,true)).filter(x=>x.Url).map(x=>({url:plain(x.Url),path:plain(x.breadcrumb).split(/\s*:\s+/)}));
const ADV={Services:'Services and plugins',Reporting:'Reports',Lobby:'Account'},advName=n=>ADV[n]||n;let advG='';
/* sections of one page (address with #) become one link, the page has its own tabs */
const advLinks=l=>{const m=new Map;for(const x of l){const b=x.url.split('#')[0],same=l.filter(y=>y.url.split('#')[0]===b),n=same.length>2?(x.path.length>3?x.path.slice(2,-1).join(', '):'Settings'):x.path.slice(2).join(', ')||'Open',k=same.length>2?b:x.url;if(!m.has(k))m.set(k,[k,n])}return[...m.values()]};
pages.advanced=async()=>{const own=new Set(allItems().filter(i=>i.native&&!i.url.startsWith('/ui/edition/')).map(i=>i.url)),g={};
 for(const x of await getTree()){if(x.path[0]==='{{PRODUCT_NAME}}'||/logout|initial_setup|core\/dashboard|halt|reboot/.test(x.url)||own.has(x.url)||x.path.length<2)continue;const k=x.path[1]==='Diagnostics'||x.path[0]==='Firewall'&&x.path[1]==='Diagnostics'?'Tools':x.path[0];((g[k]??={})[k==='Tools'?x.path[0]:x.path[1]]??=[]).push(x)}
 const names=['Services','Tools',...Object.keys(g).filter(k=>k!=='Services'&&k!=='Tools')].filter(k=>g[k]);if(!g[advG])advG=names[0];
 return h`${ph('Advanced settings','Functions you rarely need, and the settings of plugins. The usual ones are in the menu on the left.')}<div class="adv"><section class="card"><div class="f">${I('search')}<input id="af" placeholder="Search" aria-label="Search advanced settings"></div><nav>${names.map(n=>h`<button type="button" data-ag="${n}" class="${n===advG&&'on'}">${advName(n)}<small>${Object.keys(g[n]).length}</small></button>`)}</nav></section>
 <div>${names.map(n=>h`<section class="card" data-ac="${n}" ${n!==advG&&new Safe('hidden')}><header>${advName(n)}</header>${Object.entries(g[n]).map(([t,l])=>h`<div class="ar"><b>${t}</b><div>${advLinks(l).map(([u,n])=>h`<a href="${frameUrl(u)}">${n}</a>`)}</div></div>`)}</section>`)}<div class="none" id="an" hidden>Nothing found.</div></div></div>`};
after.advanced=()=>{const show=q=>{let n=0;$$('[data-ac]').forEach(c=>{let k=0;$$('.ar',c).forEach(r=>{const y=!q||(c.dataset.ac+' '+r.textContent).toLowerCase().includes(q);r.hidden=!y;k+=y});c.hidden=q?!k:c.dataset.ac!==advG;n+=!c.hidden});$('#an').hidden=n>0;$$('[data-ag]').forEach(b=>b.classList.toggle('on',!q&&b.dataset.ag===advG))};
 $('#af').oninput=e=>show(e.target.value.trim().toLowerCase());$$('[data-ag]').forEach(b=>b.onclick=()=>{advG=b.dataset.ag;$('#af').value='';show('')})};

/* ---------- header ---------- */
let notes=[];
async function notices(){
 const l=[];
 try{const d=await api('/api/core/system/status',undefined,true);for(const[k,x]of Object.entries(d.subsystems||{}))if(x.status&&x.status!=='OK')l.push({t:plain(x.title||k),d:plain(x.message),u:x.location,c:x.status==='ERROR'?'bad':'warn'})}catch{}
 notes=l;const b=$('#bn');if(b)b.innerHTML=out(l.length?h`<span class="n">${l.length}</span>`:'');
}
const DROPS={
 bell:()=>notes.length?h`${notes.map(n=>h`<a href="${n.u?pageUrl(n.u):'#/dash'}">${st(n.c,n.t)}<small>${n.d}</small></a>`)}`:h`<div class="it">${st('good','Everything is fine')}</div>`,
 help:()=>h`<a href="{{SITE_URL}}" target="_blank" rel="noopener">{{PRODUCT_NAME}} website</a><a href="{{GITHUB_URL}}/issues" target="_blank" rel="noopener">Report a problem<small>Opens GitHub</small></a><a href="https://docs.opnsense.org/" target="_blank" rel="noopener">OPNsense manual<small>For the advanced settings</small></a><div class="it"><small>{{PRODUCT_NAME}} by {{COMPANY_NAME}}. Based on OPNsense. Not affiliated with Deciso B.V.</small></div>`,
 user:()=>h`<div class="it"><b>${BOOT.user}</b></div><a href="${frameUrl('/ui/user_portal')}">My account</a><a href="/index.php?logout">Log out</a>`};
const closeDrops=()=>$$('.hm .drop,#qr .drop').forEach(x=>x.remove());
let qi=0;
async function search(q){
 const box=$('#qr');q=q.trim().toLowerCase();if(q.length<2){box.innerHTML='';return}
 let l=allItems().map(i=>({u:href(i),t:i.label,g:i.group}));try{l=l.concat((await getTree()).filter(x=>x.path[0]!=='{{PRODUCT_NAME}}').map(x=>({u:frameUrl(x.url),t:x.path.at(-1),g:x.path.slice(0,-1).join(' › ')})))}catch{}
 const w=q.split(/\s+/),seen=new Set;l=l.filter(x=>w.every(y=>(x.g+' '+x.t).toLowerCase().includes(y))&&!seen.has(x.u)&&seen.add(x.u)).slice(0,12);
 if($('#q').value.trim().toLowerCase()!==q)return;qi=0;
 box.innerHTML=out(h`<div class="drop">${l.length?l.map((x,i)=>h`<a href="${x.u}" class="${!i&&'sel'}">${x.t}<small>${x.g}</small></a>`):h`<div class="it">Nothing found</div>`}</div>`);
}
document.addEventListener('input',e=>{if(e.target.id==='q')search(e.target.value)});
document.addEventListener('keydown',e=>{
 if(e.key==='Escape'){closeDrops();$('.shade [data-no]')?.click()}
 if(e.target.id==='q'){const a=$$('#qr a');if(!a.length)return;if(e.key==='Enter'){location.hash=a[qi].getAttribute('href');e.target.value='';e.target.blur();closeDrops()}
  if(e.key==='ArrowDown'||e.key==='ArrowUp'){e.preventDefault();a[qi].classList.remove('sel');qi=(qi+(e.key==='ArrowDown'?1:a.length-1))%a.length;a[qi].classList.add('sel');a[qi].scrollIntoView({block:'nearest'})}}
});
document.addEventListener('click',e=>{
 const T=q=>e.target.closest?.(q);
 if(T('[data-mini]')){if(innerWidth<768)document.body.classList.toggle('side-open');else setMini(!document.body.classList.contains('mini'));return}
 if(document.body.classList.contains('side-open')&&!T('.side')){document.body.classList.remove('side-open');return}
 const g=T('.grp>button');if(g){if(document.body.classList.contains('mini')){setMini(false);g.parentNode.classList.add('open')}else g.parentNode.classList.toggle('open');g.setAttribute('aria-expanded',g.parentNode.classList.contains('open'));return}
 if(T('[data-again]')){go();return}
 const d=T('[data-drop]');const was=d&&$('.drop',d.parentNode);closeDrops();if(d&&!was)d.insertAdjacentHTML('afterend',out(h`<div class="drop">${DROPS[d.dataset.drop]()}</div>`));
});

/* ---------- shared parts ---------- */
function toast(t,bad){$$('.toast').forEach(x=>x.remove());document.body.insertAdjacentHTML('beforeend',out(h`<div class="toast ${bad&&'bad'}" role="status">${I(bad?'x':'ok')}<span>${t}</span></div>`));const x=$('.toast');setTimeout(()=>x.remove(),bad?9000:4500)}
const ask=(title,body,yes,no='Cancel')=>new Promise(r=>{$('.shade')?.remove();document.body.insertAdjacentHTML('beforeend',out(h`<div class="shade"><section class="card dlg" role="dialog" aria-modal="true" aria-label="${title}"><header>${title}</header><div class="b">${body}</div><div class="ff"><button class="btn" data-no>${no}</button><button class="btn p" data-yes>${yes}</button></div></section></div>`));const s=$('.shade');$('[data-yes]',s).focus();s.onclick=e=>{if(e.target.closest('[data-yes]')){s.remove();r(true)}else if(e.target.closest('[data-no]')){s.remove();r(false)}}});
const ph=(t,sub,...b)=>h`<div class="ph"><h1>${t}</h1><span class="sp"></span>${b}${sub&&h`<p>${sub}</p>`}</div>`;
const btn=(t,ic,c='',x='')=>h`<button type="button" class="btn ${c}" ${new Safe(x)}>${ic&&I(ic)}${t}</button>`;
const card=(t,b,w='',x)=>h`<section class="card ${w}"><header>${t}<span class="sp"></span>${x}</header><div class="b">${b}</div></section>`;
const st=(c,t)=>h`<span class="st ${c}">${t}</span>`,tag=(c,t,i)=>h`<span class="tag ${c}">${i&&I(i)}${t}</span>`;
const obj=(i,t)=>h`<span class="obj">${I(i)}${t}</span>`;
const meter=(t,v,txt)=>h`<div class="meter ${v>90?'bad':v>75?'warn':''}"><p><span>${t}</span><b class="num">${txt||Math.round(v)+'%'}</b></p><i><u style="width:${Math.min(100,v)}%"></u></i></div>`;
const bars=(r,fmt=num,link)=>{if(!r.length)return h`<div class="empty">Nothing to show right now</div>`;const m=Math.max(...r.map(x=>x[1]),1);return h`<div class="hb">${r.map(([n,v,t])=>h`<${new Safe(link?`a href="${esc(link(n))}"`:'span')} title="${t||n}">${n}</${new Safe(link?'a':'span')}><i><u style="width:${100*v/m}%"></u></i><span class="num">${fmt(v)}</span>`)}</div>`};
const stat=(ic,v,l,c)=>h`<section class="card w3"><div class="stat"><span class="ic">${I(ic)}</span><div><strong class="num">${v}</strong><span class="mut">${l}</span>${c}</div></div></section>`;
const rows=(head,body,none='Nothing to show')=>body.length?h`<table>${head&&h`<thead><tr>${head.map(c=>h`<th>${c}</th>`)}</tr></thead>`}<tbody>${body.map(r=>h`<tr>${r.map(c=>h`<td>${c}</td>`)}</tr>`)}</tbody></table>`:h`<div class="empty">${none}</div>`;
const nice=v=>{const p=10**Math.floor(Math.log10(v||1)),m=v/p;return p*(m<=1?1:m<=2?2:m<=5?5:10)};
/* line chart: one axis, 2px lines, crosshair with values */
const charts={};let cid=0;
const chart=o=>{charts[++cid]=o;return h`${o.series.length>1&&h`<div class="lg">${o.series.map(s=>h`<span style="--c:${s.color}">${s.name}</span>`)}</div>`}<div class="ch" data-chart="${cid}"></div>`};
function lineChart(e,o){
 const W=e.clientWidth,H=o.h||170,L=38,B=20,n=o.series[0].data.length,top=Math.max(...o.series.flatMap(s=>s.data),1),step=o.step=o.auto?nice(top*1.12/4):o.step,max=o.max||Math.ceil(Math.max(...o.series.flatMap(s=>s.data))*1.12/o.step)*o.step||o.step;
 const x=i=>L+i*(W-L-8)/Math.max(1,n-1),y=v=>8+(H-B-8)*(1-v/max);let g='';
 for(let v=0;v<=max;v+=o.step)g+=`<line x1="${L}" x2="${W-8}" y1="${y(v)}" y2="${y(v)}" stroke="${v?'#e7e7e7':'#c2c2c2'}"/><text x="${L-6}" y="${y(v)+4}" text-anchor="end">${v}</text>`;
 o.labels.forEach((t,i)=>{const k=o.labels.length>1?i*(n-1)/(o.labels.length-1):0;g+=`<text x="${x(k)}" y="${H-4}" text-anchor="${i?i===o.labels.length-1?'end':'middle':'start'}">${esc(t)}</text>`});
 o.series.forEach((s,k)=>{const p=s.data.map((v,i)=>`${x(i).toFixed(1)},${y(v).toFixed(1)}`).join(' ');if(!k)g+=`<polygon points="${x(0)},${y(0)} ${p} ${x(n-1)},${y(0)}" fill="${s.color}" opacity=".1"/>`;g+=`<polyline points="${p}" fill="none" stroke="${s.color}" stroke-width="2" stroke-linejoin="round"/>`});
 e.innerHTML=`<svg viewBox="0 0 ${W} ${H}" height="${H}" role="img" aria-label="${esc(o.series.map(s=>s.name).join(', '))}">${g}<line class="cr" y1="8" y2="${H-B}" stroke="#666" visibility="hidden"/></svg><div class="tip"></div>`;
 const tip=$('.tip',e),cr=$('.cr',e);
 e.onmousemove=m=>{const i=Math.max(0,Math.min(n-1,Math.round((m.offsetX-L)/(W-L-8)*(n-1))));cr.setAttribute('x1',x(i));cr.setAttribute('x2',x(i));cr.setAttribute('visibility','visible');tip.style.cssText=`display:block;top:10px;left:${Math.min(x(i)+10,W-150)}px`;tip.textContent=o.series.map(s=>`${s.name}: ${s.data[i]} ${o.unit}`).join('  ')};
 e.onmouseleave=()=>{tip.style.display='none';cr.setAttribute('visibility','hidden')};
}const charts_=(e=document)=>$$('[data-chart]',e).forEach(x=>lineChart(x,charts[x.dataset.chart]));
