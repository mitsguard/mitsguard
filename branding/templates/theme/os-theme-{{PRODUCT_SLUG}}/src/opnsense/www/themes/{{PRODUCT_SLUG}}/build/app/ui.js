'use strict';
/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}. BSD 2-Clause licence.
 *
 * Shared parts of all setting pages: tables, forms, pickers, side panel.
 *
 * A page is described once with crud({...}) or settings({...}). Values, choices and
 * validation messages come from the OPNsense API, so the rules stay in one place.
 */
const isOpt=v=>!!v&&typeof v==='object'&&!Array.isArray(v)&&Object.values(v).every(x=>x&&typeof x==='object'&&'selected'in x);
const getp=(o,k)=>k.split('.').reduce((a,b)=>a?.[b],o);
const setp=(o,k,v)=>{const p=k.split('.'),l=p.pop();p.reduce((a,b)=>a[b]??={},o)[l]=v};
/* the value of a field as OPNsense wants it back */
const val=(v,sep=',')=>isOpt(v)?Object.keys(v).filter(k=>+v[k].selected&&k!=='').join(sep):v==null||typeof v==='object'?'':String(v);
const flat=(o,p='',r={})=>{for(const[k,v]of Object.entries(o||{})){if(k[0]==='%')continue;if(v&&typeof v==='object'&&!Array.isArray(v)&&!isOpt(v))flat(v,p+k+'.',r);else r[p+k]=val(v)}return r};
const F=(k,l,d,x)=>({k,l,d,...x});
const fid=k=>'f-'+k.replace(/[^\w-]/g,'-');
let FM=null;const PK={};let pn=0;

/* ---------- fields ---------- */
const optsOf=(f,data)=>{const raw=getp(data,f.k),o=typeof f.o==='function'?f.o(data):f.o;
 if(Array.isArray(o))return o;if(o)return Object.entries(o).filter(([k])=>!isOpt(raw)||f.any||k===''||k in raw);
 return isOpt(raw)?Object.entries(raw).map(([k,x])=>[k,plain(x.value)||(k===''?f.none||'Default':k)]):[]};
const typeOf=(f,raw,cur)=>f.t||(f.o||(isOpt(raw)&&Object.keys(raw).some(k=>k!==''))?(isOpt(raw)&&f.multi?'pick':'sel'):/^[01]$/.test(cur)&&!f.num?'sw':'text');
const hid=(k,v)=>h`<input type="hidden" data-f="${k}" value="${v}">`;
const sw=(on,x='')=>h`<button type="button" class="sw ${on&&'on'}" role="switch" aria-checked="${!!on}" ${new Safe(x)}></button>`;
function field(f,data){
 if(f instanceof Safe)return f;if(f.note)return h`<div class="fr nt" data-k="" data-w="${FM.when.push(f.note)-1}">${f.b}</div>`;
 const raw=getp(data,f.k),cur=f.v!==undefined&&(FM.isNew||f.force)?f.v:val(raw,f.sep),t=typeOf(f,raw,cur);let c;
 if(t==='sw')c=h`${sw(cur===(f.on||'1'),`data-sw="${f.on||'1'}|${f.off||'0'}" aria-label="${esc(f.l)}"`)}${hid(f.k,cur)}`;
 else if(t==='seg'){const o=optsOf(f,data);c=h`<div class="seg">${o.map(([v,l,cl])=>h`<button type="button" data-seg="${v}" data-c="${cl||'o'}" class="${v===cur&&(cl||'o')}">${l}</button>`)}</div>${hid(f.k,cur)}`}
 else if(t==='sel'){const o=optsOf(f,data);if(!o.some(([v])=>v===cur))o.unshift([cur,cur||f.none||'Choose…']);c=h`<select id="${fid(f.k)}" data-f="${f.k}">${o.map(([v,l])=>h`<option value="${v}" ${v===cur&&new Safe('selected')}>${l}</option>`)}</select>`}
 else if(t==='pick')c=picker({...f,groups:f.groups||(()=>[['',optsOf(f,data).filter(([v])=>v!=='').map(([v,l])=>[v,l,f.ic||'net'])]])},cur);
 else if(t==='area')c=h`<textarea id="${fid(f.k)}" data-f="${f.k}" rows="${f.rows||4}" placeholder="${f.p||''}" spellcheck="false">${cur}</textarea>`;
 else c=h`<input id="${fid(f.k)}" data-f="${f.k}" type="${t==='pw'?'password':t==='date'?'date':'text'}" value="${cur}" placeholder="${f.p||''}" ${new Safe(t==='pw'?'autocomplete="new-password"':'autocomplete="off"')}>`;
 if(f.x)c=h`<div class="ix">${c}${f.x}</div>`;
 const w=f.when?FM.when.push(f.when)-1:'';
 return h`<div class="fr" data-k="${f.k}" data-w="${w}"><label for="${fid(f.k)}">${f.l}</label><div>${c}</div>${f.d&&h`<small>${f.d}</small>`}</div>`;
}
const group=(g,data)=>{const[t,...l]=g,b=h`<div>${l.filter(Boolean).map(f=>field(f,data))}</div>`;return t[0]==='+'?h`<details class="fs"><summary>${t.slice(1)}</summary>${b}</details>`:h`<fieldset>${t&&h`<legend>${t}</legend>`}${b}</fieldset>`};
/* o: {groups,data,isNew,save(values),back,side,label,extra} */
function form(o){
 FM={...o,when:[]};
 return h`<div class="form ${!o.side&&'one'}"><form class="card" id="fm" autocomplete="off">${o.groups.filter(Boolean).map(g=>group(g,o.data))}<div class="fe b0" id="fe"></div><div class="ff">${o.extra}<span style="flex:1"></span>${o.back&&h`<a class="btn" href="${o.back}">Cancel</a>`}<button class="btn p" ${BOOT.readonly&&new Safe('disabled')}>${I('ok')}${o.label||'Save'}</button></div></form>${o.side&&h`<div class="sd">${o.side}</div>`}</div>`;
}
const values=(e=$('#fm'))=>{const r={};$$('[data-f]',e).forEach(x=>{if(!x.closest('.fr.hide'))r[x.dataset.f]=x.type==='password'?x.value:x.value.trim()});return r};
const setv=(k,v,e=$('#fm'))=>{$$(`[data-f="${k}"]`,e).forEach(x=>{x.value=v;const f=x.closest('.fr'),s=$('[data-sw]',f);if(s){const on=v===s.dataset.sw.split('|')[0];s.classList.toggle('on',on);s.setAttribute('aria-checked',on)}$$('[data-seg]',f).forEach(b=>{b.className=b.dataset.seg===v?b.dataset.c:''});const p=$('.pick',f);if(p)chips(p)});refresh(e)};
function refresh(e=$('#fm')){if(!e)return;for(let i=0;i<2;i++){const v=values(e);$$('[data-w]',e).forEach(x=>{if(x.dataset.w!==''&&x.closest('#fm,#pf')===e){const w=(e.id==='pf'?PF:FM)?.when[x.dataset.w];if(w)x.classList.toggle('hide',!w({...rawv(e),...v}))}})}(e.id==='pf'?PF:FM)?.on?.(values(e),e)}
const rawv=e=>{const r={};$$('[data-f]',e).forEach(x=>r[x.dataset.f]=x.value.trim());return r};
/* put the messages of the firewall next to their fields */
function invalid(e,m,root){
 $$('.fr.bad',e).forEach(x=>{x.classList.remove('bad');$('.fe',x)?.remove()});const box=$('.b0',e);box.textContent='';let rest=[];
 for(let[k,t]of Object.entries(m||{})){t=[].concat(t).map(plain).join(' ');const n=root&&k.startsWith(root+'.')?k.slice(root.length+1):k,x=$$('.fr',e).find(y=>y.dataset.k===n&&!y.classList.contains('hide'));if(x){if(!x.classList.contains('bad')){x.classList.add('bad');x.insertAdjacentHTML('beforeend',out(h`<div class="fe">${t}</div>`))}x.closest('details')?.setAttribute('open','')}else rest.push(t)}
 box.textContent=rest.join(' ');($('.fr.bad',e)||(rest.length?box:null))?.scrollIntoView({block:'center',behavior:'smooth'});
}
async function busy(b,f,t='Saving…'){const o=b.innerHTML,t0=Date.now(),n=setInterval(()=>{const s=Math.round((Date.now()-t0)/1000);if(s>3)b.textContent=`${t} ${s} s`},1000);b.disabled=true;b.textContent=t;saving++;try{return await f()}finally{saving--;clearInterval(n);if(b.isConnected){b.disabled=false;b.innerHTML=o}}}
function wireForm(e=$('#fm'),o=FM){
 if(!e)return;refresh(e);
 e.onsubmit=async ev=>{ev.preventDefault();invalid(e,{});const b=$('.btn.p:not([data-new])',e)||$('.btn.p',e.parentNode);
  try{await busy(b,()=>o.save(values(e),e),o.wait)}catch(x){if(x.invalid)invalid(e,x.invalid,x.root);else invalid(e,{'':x.message});if(!(x instanceof ApiError))console.error(x)}};
}
class Invalid extends ApiError{constructor(m,root){super(200,{errorMessage:'Please check the marked fields.'});this.invalid=m||{'':'The firewall did not save this. Try again.'};this.root=root}}
const saved=(r,root)=>{if(r?.result==='saved'||r?.result==='ok')return r;throw new Invalid(r?.validations,root)};
/* OPNsense ignores a reload of the DNS lists while one is running: one after the other */
let dnsQ=Promise.resolve();
const inTurn=f=>{const p=dnsQ.then(f);dnsQ=p.catch(()=>{});return p};
async function applyAll(u){for(const x of [].concat(u||[])){const r=await(x.endsWith('/dnsbl')?inTurn(()=>api(x,{})):api(x,{})),s=String(r?.status??r?.result??'ok');if(/fail|error/i.test(s))throw new ApiError(200,{errorMessage:'Saved, but not active yet: '+plain(r?.message||s)})}}

/* ---------- picker: chips, search, create new ---------- */
function picker(f,cur){const id='pk'+ ++pn;PK[id]={sep:',',...f};const p=PK[id];return h`<div class="pick" id="${id}"><button type="button" class="box" aria-haspopup="listbox" aria-label="${f.l}">${chipHtml(p,cur)}</button>${hid(f.k,cur)}</div>`}
const items=p=>p.groups().flatMap(g=>g[1]);
const chipHtml=(p,cur)=>{const l=cur?cur.split(p.sep):[],m=new Map(items(p).map(x=>[x[0],x]));return h`${l.map(v=>{const x=m.get(v);return h`<span class="chip">${I(x?.[2]||p.ic||'host')}${x?x[1]:v}<span data-un="${v}" title="Remove" class="un">×</span></span>`})}<span class="mut">${l.length?p.max===1?'':'+':p.empty||'Any'}</span>`};
const chips=e=>{$('.box',e).innerHTML=out(chipHtml(PK[e.id],$('[data-f]',e).value))};
function popList(e){const p=PK[e.id],q=$('.q input',e).value.trim(),s=q.toLowerCase(),cur=new Set($('[data-f]',e).value.split(p.sep)),g=p.groups().map(([t,l])=>[t,l.filter(x=>!s||(x[1]+' '+x[0]+' '+(x[3]||'')).toLowerCase().includes(s)).slice(0,250)]).filter(x=>x[1].length),known=items(p).some(x=>x[0]===q);
 $('ul',e).innerHTML=out(h`${p.free&&q&&!known&&h`<li data-v="${q}">${I('plus')}Use “${q}”</li>`}${g.map(([t,l])=>h`${t&&h`<li class="h">${t}</li>`}${l.map(([v,n,ic,d])=>h`<li data-v="${v}" class="${cur.has(v)&&'on'}">${I(cur.has(v)?'ok':ic||'host')}${n}<small>${d}</small></li>`)}`)}${!g.length&&!(p.free&&q)&&h`<li class="h">${p.free?'Nothing found. Type an address to use it directly.':'Nothing found'}</li>`}`)}
function choose(e,v){const p=PK[e.id],x=$('[data-f]',e);let l=x.value?x.value.split(p.sep):[];if(l.includes(v))l=l.filter(y=>y!==v);else if(p.max===1)l=[v];else{l=l.filter(y=>y!=='any');l=v==='any'?['any']:[...l,v]}x.value=l.join(p.sep);if(!l.length&&p.fallback)x.value=p.fallback;chips(e);if(p.max===1)closePops();else popList(e);refresh(e.closest('#fm,#pf'))}
const closePops=x=>$$('.pick.open').forEach(p=>{if(p!==x){p.classList.remove('open');$('.pop',p)?.remove()}});
document.addEventListener('click',e=>{
 const T=q=>e.target.closest?.(q),un=T('[data-un]');
 if(un){e.preventDefault();e.stopPropagation();const p=un.closest('.pick');choose(p,un.dataset.un);return}
 const li=T('.pop li[data-v]');if(li){choose(li.closest('.pick'),li.dataset.v);return}
 const nw=T('.pop [data-new]');if(nw){const p=nw.closest('.pick');closePops();PK[p.id].create().then(v=>{if(v)choose(p,v)});return}
 const box=T('.pick .box');if(box){const p=box.parentNode,o=p.classList.contains('open');closePops();if(!o){const k=PK[p.id];p.classList.add('open');p.insertAdjacentHTML('beforeend',out(h`<div class="pop"><div class="q"><input placeholder="${k.free||'Search'}" aria-label="Search">${k.create&&btn('Create new','plus','p','data-new')}</div><ul role="listbox"></ul></div>`));popList(p);const q=$('.q input',p);q.oninput=()=>popList(p);q.onkeydown=ev=>{if(ev.key==='Enter'){ev.preventDefault();const f=$('li[data-v]',p);if(f){q.value='';choose(p,f.dataset.v);if(q.isConnected)popList(p)}}if(ev.key==='Escape')closePops()};q.focus()}return}
 if(!T('.pop'))closePops();
 const s=T('[data-sw]');if(s&&s.closest('#fm,#pf')){const[a,b]=s.dataset.sw.split('|'),on=!s.classList.contains('on'),f=s.closest('.fr');setv(f.dataset.k,on?a:b,s.closest('#fm,#pf'));return}
 const g=T('[data-seg]');if(g&&g.closest('.fr')){setv(g.closest('.fr').dataset.k,g.dataset.seg,g.closest('#fm,#pf'))}
});
document.addEventListener('change',e=>{const f=e.target.closest?.('#fm,#pf');if(f)refresh(f)});

/* ---------- side panel: create something without leaving the page ---------- */
let PF=null;
const panel=(title,groups,data,save,label='Save and select')=>new Promise(done=>{
 const old=FM;FM={when:[],isNew:true};const html=h`<aside class="panel" role="dialog" aria-label="${title}"><header>${title}<button type="button" data-x aria-label="Close">${I('x')}</button></header><form id="pf" autocomplete="off"><div class="b">${groups.map(g=>group(g,data))}<div class="fe b0"></div></div><footer>${btn('Cancel','','','data-x')}<button class="btn p">${I('ok')}${label}</button></footer></form></aside>`;
 PF=FM;FM=old;$('.panel')?.remove();document.body.insertAdjacentHTML('beforeend',out(html));
 const e=$('.panel'),close=v=>{e.remove();PF=null;done(v)};$$('[data-x]',e).forEach(b=>b.onclick=()=>close(null));
 PF.save=async v=>close(await save(v));wireForm($('#pf'),PF);$('input:not([type=hidden])',e)?.focus();
});
/* ---------- addresses and services ---------- */
const NAMES={any:'Any',lan:'LAN network',wan:'WAN network',lanip:'This firewall on LAN',wanip:'Internet address (WAN)','(self)':'This firewall'};
let NET=null,PORT=null;
const loadNet=async()=>{const[a,b]=await Promise.all([once('/api/firewall/filter/list_network_select_options',300),once('/api/firewall/filter/list_port_select_options',300)]);
 const al=o=>Object.entries(o?.aliases?.items||{}).filter(([k])=>!/^(__|bogons|sshlockout|virusprot|crowdsec)/.test(k)).map(([k,n])=>[k,plain(n)]);
 NET=[['Networks',Object.entries(a.networks?.items||{}).filter(([k])=>k!=='lo0').map(([k,n])=>[k,NAMES[k]||plain(n),k==='any'?'globe':'net'])],['Your addresses',al(a).map(x=>[...x,'group'])]];
 const top={'':1,http:1,https:1,domain:1,ssh:1,'ms-wbt-server':1,smtp:1,imaps:1,ntp:1,openvpn:1},nm={http:'HTTP',https:'HTTPS',domain:'DNS',ssh:'SSH','ms-wbt-server':'Remote Desktop'},pt=Object.entries(b.ports?.items||{}).filter(([k])=>k).map(([k,n])=>{const m=/^(.*?)\s*\((.+)\)$/.exec(plain(n));return[k,nm[k]||m?.[1]||plain(n),'svc',m?.[2]]});
 PORT=[['Your services',al(b).map(x=>[...x,'svc'])],['Common',pt.filter(x=>top[x[0]])],['More',pt.filter(x=>!top[x[0]])]]};
const dropNet=()=>{for(const k of Object.keys(shared))if(/select_options/.test(k))delete shared[k]};
const ATYPE={host:'Device or website name',network:'Network or range',geoip:'Countries',networkgroup:'Group of addresses',urltable:'List from the internet'};
const aliasFields=(kind,ct)=>[['',
 F('name','Name','Letters, numbers and underscore. Used in policies.',{p:kind==='port'?'Web_Ports':'Accounting_PC'}),
 kind==='port'?F('type','Type','',{t:'sel',o:[['port','Ports']],v:'port'}):F('type','Type','',{t:'sel',o:ATYPE,v:'host'}),
 F('content','Addresses','One per line, for example 192.168.1.34 or printer.example.com.',{t:'area',sep:'\n',when:v=>v.type==='host',p:'192.168.1.34'}),
 F('content','Networks or ranges','One per line, for example 192.168.50.0/24 or 192.168.1.10-192.168.1.20.',{t:'area',sep:'\n',when:v=>v.type==='network',p:'192.168.50.0/24'}),
 F('content','Ports','One per line. A range uses a colon, for example 27015:27030.',{t:'area',sep:'\n',when:v=>v.type==='port',p:'443\n27015:27030'}),
 F('content','Countries','',{t:'pick',sep:'\n',when:v=>v.type==='geoip',empty:'Choose countries',ic:'globe',groups:()=>[['',Object.entries(ct||{}).map(([k,x])=>[k,plain(x.name),'globe',x.region]).sort((a,b)=>a[1].localeCompare(b[1]))]]}),
 F('content','Addresses in this group','',{t:'pick',sep:'\n',when:v=>v.type==='networkgroup',empty:'Choose addresses',groups:()=>[['',NET?.[1][1]||[]]]}),
 F('content','Address of the list','The firewall downloads it again regularly.',{t:'area',sep:'\n',rows:2,when:v=>v.type==='urltable',p:'https://example.com/list.txt'}),
 F('updatefreq','Download again after','Days.',{when:v=>v.type==='urltable',v:'1',num:1}),
 F('description','Comment','',{p:'Optional'})]];
const countries=()=>once('/api/firewall/alias/list_countries',3600).catch(()=>({}));
async function newAlias(kind){
 const[d,ct]=await Promise.all([api('/api/firewall/alias/get_item'),kind==='port'?null:countries()]);
 return panel(kind==='port'?'New service':'New address',aliasFields(kind,ct),d.alias,async v=>{saved(await api('/api/firewall/alias/add_item',{alias:{enabled:'1',...v}}),'alias');await applyAll('/api/firewall/alias/reconfigure');dropNet();delete mem['/api/firewall/alias/search_item'];await loadNet();toast(v.name+' saved and selected');return v.name});
}
const netF=(k,l,d,x)=>F(k,l,d,{t:'pick',groups:()=>NET,free:'Search, or type an address',create:()=>newAlias('host'),empty:'Any',fallback:'any',...x});
const portF=(k,l,d,x)=>F(k,l,d,{t:'pick',max:1,ic:'svc',groups:()=>PORT,free:'Search, or type a port',create:()=>newAlias('port'),empty:'Any',...x});

/* ---------- tables ---------- */
const mem={};
const PAGE=100;
/* numbers to the right, switches in the middle; cut-off text shows itself on hover */
const NR=/^[\d.,]+( ?(%|ms|s|[KMGT]?B|[KMG]?bit\/s))?$/,aligns=(c,l)=>c.cols.map(x=>{const v=l.slice(0,30).map(r=>out(x[1](r)).trim()).filter(Boolean);return!v.length?'':v.every(y=>/^<button[^>]*class="sw[^>]*><\/button>$/.test(y))?'cc':v.every(y=>NR.test(plain(y)))?'nr':''}),tips=e=>$$('td:not(.act)',e).forEach(d=>{if(!d.title&&d.scrollWidth>d.clientWidth+1)d.title=d.textContent.trim()});
/* c: {rows,cols:[label,fn],sec,act,ph,filters,q,empty} drawn into element e */
function table(e,c){
 const q=(c.q||'').toLowerCase().split(/\s+/).filter(Boolean),txt=r=>r._t??=(c.text?c.text(r):plain(c.cols.map(x=>out(x[1](r))).join(' '))).toLowerCase();
 let l=c.rows.filter(r=>(!c.flt||c.flt(r))&&q.every(w=>txt(r).includes(w)));
 if(c.sort!=null){const f=c.cols[c.sort][1],s=r=>plain(out(f(r)));l=[...l].sort((a,b)=>s(a).localeCompare(s(b),undefined,{numeric:true})*(c.desc?-1:1))}
 const al=aligns(c,l);const n=Math.max(1,Math.ceil(l.length/PAGE)),p=c.page=Math.min(c.page||0,n-1);let last;
 e.innerHTML=out(l.length?h`<div class="scroll"><table><thead><tr>${c.drag&&h`<th></th>`}${c.cols.map(([t],i)=>h`<th data-so="${i}" class="${al[i]}">${t}${c.sort===i&&(c.desc?' ↓':' ↑')}</th>`)}${c.act&&h`<th></th>`}</tr></thead><tbody>${l.slice(p*PAGE,p*PAGE+PAGE).map(r=>{const s=c.sec&&c.sort==null&&c.sec(r),head=s&&s!==last&&h`<tr class="sec"><td colspan="30">${s}</td></tr>`;last=s;return h`${head}<tr data-u="${r.uuid}" class="${c.off?.(r)&&'off'}" ${c.drag?.(r)&&new Safe('draggable="true"')}>${c.drag&&h`<td>${c.drag(r)&&h`<span class="gr">${I('grip')}</span>`}</td>`}${c.cols.map((x,i)=>h`<td class="${al[i]}">${x[1](r)}</td>`)}${c.act&&h`<td class="act">${c.act(r)}</td>`}</tr>`})}</tbody></table></div>
 <div class="pg"><span>${l.length===1?'1 entry':num(l.length)+' entries'}${l.length!==c.rows.length&&` of ${num(c.rows.length)}`}</span><span class="sp"></span>${n>1&&h`${btn('Previous','','s',p?'data-pg="-1"':'disabled')}<span>Page ${p+1} of ${n}</span>${btn('Next','','s',p<n-1?'data-pg="1"':'disabled')}`}</div>`
 :h`<div class="none">${c.rows.length?'Nothing matches your search.':c.empty||'Nothing here yet.'}</div>`);
 $$('[data-pg]',e).forEach(b=>b.onclick=()=>{c.page+=+b.dataset.pg;table(e,c)});$$('[data-so]',e).forEach(b=>b.onclick=()=>{const i=+b.dataset.so;if(c.sort===i){if(c.desc){c.sort=null;c.desc=false}else c.desc=true}else{c.sort=i;c.desc=false}table(e,c)});tips(e);c.drawn?.(e);
}
const tools=(c,extra)=>h`<div class="tb"><div class="f">${I('search')}<input data-q placeholder="Search" aria-label="Search"></div>${extra}<span class="sp"></span>${btn('Refresh','refresh','','data-re')}</div>`;
const tabs=(on,...l)=>h`<nav class="tabs">${l.map(([r,t])=>h`<a href="#/${r}" class="${r===on&&'on'}">${t}</a>`)}</nav>`;
const yes=v=>v==='1'||v===1||v===true;
const actBtns=(r,c)=>BOOT.readonly?'':h`<button type="button" data-ed title="Edit" aria-label="Edit">${I('edit')}</button>${!c.noClone&&h`<button type="button" data-cl title="Copy" aria-label="Copy">${I('copy')}</button>`}<button type="button" data-rm title="Delete" aria-label="Delete">${I('del')}</button>`;
/* a list with create, edit, copy, switch and delete */
function crud(c){
 const n=c.n===undefined?'item':c.n,u=k=>c.api+(c.u?.[k]||(n?k+'_'+n:k)),name=r=>plain(c.name?c.name(r):r.description||r.descr||r.name)||'this entry',search=u('search');c.search=search;
 c.on='on' in c?c.on:null;PARENT[c.one]=c.nav||PARENT[c.id]||c.id;
 pages[c.id]=async()=>h`${ph(c.title,c.sub,c.head?.(),c.create&&!BOOT.readonly&&h`<a class="btn p" href="#/${c.one}/new">${I('plus')}${c.create}</a>`)}${c.tabs?.()}<div id="top"></div><section class="card">${tools(c,c.filters?.())}<div id="cl"><div class="load" style="padding:18px">Loading</div></div></section>`;
 after[c.id]=async()=>{
  const e=$('#cl'),t={cols:c.cols,sec:c.sec,off:c.off,text:c.text,empty:c.empty,drag:c.drag&&!BOOT.readonly?c.drag:null,flt:c.flt,act:c.noAct?null:r=>c.fixed?.(r)?h`<span class="mut">${c.fixedText||'Built in'}</span>`:c.act?.(r)??actBtns(r,c),rows:[]};
  t.drawn=()=>c.drawn?.(e,t);
  const id=run,load=async()=>{let d=await api(search,c.get?undefined:{current:1,rowCount:-1,searchPhrase:''});let l=d.rows||d.items||[];if(c.rows)l=await c.rows(l);if(run!==id)return;mem[search]=l;t.rows=l;table(e,t)};
  if(c.pre)await c.pre();if(run!==id)return;
  if(mem[search]){t.rows=mem[search];table(e,t)}
  $('[data-q]').oninput=x=>{t.q=x.target.value;t.page=0;table(e,t)};
  $('[data-re]').onclick=x=>busy(x.target.closest('button'),()=>load().catch(m=>toast(m.message,true)),'Loading…');
  $$('.tb select').forEach(s=>s.onchange=()=>{t.page=0;table(e,t)});
  const act=async(f,ok)=>{e.classList.add('wait');saving++;try{try{await f();await applyAll(c.apply)}finally{saving--}await load();c.changed?.();toast(ok)}catch(x){toast(/interface locked/i.test(x.message)?'This interface is protected. Open it and switch off "Protect against deleting" first.':x.message,true);await load().catch(()=>{})}e.classList.remove('wait')};c.act_=act;
  e.onclick=async x=>{const T=q=>x.target.closest(q),tr=T('tr[data-u]');if(!tr)return;const r=t.rows.find(y=>String(y.uuid)===tr.dataset.u);if(!r)return;
   if(T('[data-ed]'))location.hash=`#/${c.one}/${encodeURIComponent(r.uuid)}`;
   else if(T('[data-cl]'))location.hash=`#/${c.one}/copy~${encodeURIComponent(r.uuid)}`;
   else if(T('[data-tg]')&&!BOOT.readonly)act(()=>api(u('toggle')+'/'+encodeURIComponent(r.uuid),{}),'Changed');
   else if(T('[data-rm]')&&await ask('Delete '+name(r)+'?',c.delText?.(r)||h`<p style="margin:0">This cannot be undone here. You can go back to an older state under Change history.</p>`,'Delete'))act(async()=>{const d=await api(u('del')+'/'+encodeURIComponent(r.uuid),{});if(d.result&&!/delet|ok/i.test(d.result))throw new ApiError(200,{errorMessage:'This entry could not be deleted.'});await c.deleted?.(r)},'Deleted');
   else c.click?.(x,r,act)};
  c.wire?.(e,t,act);await load();c.changed?.();
 };
 if(!c.groups)return;
 pages[c.one]=async a=>{
  const copy=a.startsWith('copy~'),uuid=decodeURIComponent(copy?a.slice(5):a),isNew=copy||a==='new'||!a;
  const[d]=await Promise.all([api(u('get')+(a==='new'||!a?'':'/'+encodeURIComponent(uuid)+(copy?'?fetchmode=copy':''))),c.pre?.(),c.load?.()]);const data=c.root?d[c.root]:d;
  if(!data)throw new ApiError(200,{errorMessage:'This entry does not exist any more.'});
  if(copy&&c.copy)c.copy(data);
  return h`${ph((isNew?c.create||'Create':'Edit '+(name(flat(data))||'')))}${form({groups:c.groups(data,isNew,uuid),data,isNew:isNew&&!copy,back:'#/'+c.id,side:c.side?.(data,isNew,uuid),on:c.onchange,label:c.label,
   save:async(v,e)=>{v=c.before?await c.before(v,data,isNew)||v:v;const b={};if(copy)for(const[k,x]of Object.entries(flat(data)))if(x!=='')setp(b,k,x);for(const[k,x]of Object.entries(v))setp(b,k,x);
    const r=saved(await api(isNew?u('add'):u('set')+'/'+encodeURIComponent(uuid),c.root?{[c.root]:b}:b),c.root);await c.saved?.(r.uuid||uuid,v,data,isNew);delete mem[search];await applyAll(c.apply);toast(c.done||'Saved and active');if(e.isConnected)location.hash='#/'+(c.next?.(r.uuid||uuid,v,isNew)||c.id)}})}`};
 after[c.one]=()=>{wireForm();c.formWire?.($('#fm'));if(!arg||arg==='new')$('#fm input:not([type=hidden])')?.focus()};
}
/* a page with one form */
function settings(c){
 if(c.nav)PARENT[c.id]=c.nav;
 pages[c.id]=async()=>{const[d]=await Promise.all([api(c.get),c.pre?.()]),data=c.root?d[c.root]:d;return h`${ph(c.title,c.sub)}${c.tabs?.()}${form({groups:c.groups(data,d),data,side:c.side?.(data,d),on:c.onchange,extra:c.extra,save:async v=>{v=c.before?await c.before(v,data)||v:v;const b={};for(const[k,x]of Object.entries(v))setp(b,k,x);saved(await api(c.set,c.root?{[c.root]:b}:b),c.root);await c.saved?.(v);await applyAll(c.apply);toast('Saved and active');go()}})}`};
 after[c.id]=()=>{wireForm();return c.wire?.()};
}
const toggle=(r,k='enabled')=>sw(k==='disabled'?!yes(r.disabled):yes(r[k]),`data-tg aria-label="On or off" ${BOOT.readonly?'disabled':''}`);
const edit=(c,r,t)=>h`<a href="#/${c}/${encodeURIComponent(r.uuid)}"><b>${t||'No name'}</b></a>`;
const service=async n=>(await api(`/api/${n}/service/status`)).status;
const svcState=s=>s==='running'?st('good','Running'):s==='disabled'?st('','Off'):st('bad','Stopped');
const download=(name,text,type='text/plain')=>{const a=document.createElement('a');a.href=URL.createObjectURL(new Blob([text],{type}));a.download=name;a.click();setTimeout(()=>URL.revokeObjectURL(a.href),5000)};
/* OPNsense's own QR code library, loaded only when it is needed */
const script=u=>new Promise((y,n)=>{if($(`script[src="${u}"]`))return y();const s=document.createElement('script');s.src=u;s.onload=y;s.onerror=()=>n(new ApiError(0,{errorMessage:'The QR code could not be drawn.'}));document.head.append(s)});
async function qr(e,text){const keep=window.$;await script('/ui/js/jquery-3.5.1.min.js');await script('/ui/js/jquery.qrcode.js');await script('/ui/js/qrcode.js').catch(()=>{});e.textContent='';window.jQuery(e).qrcode({data:text,cellSize:4})}
