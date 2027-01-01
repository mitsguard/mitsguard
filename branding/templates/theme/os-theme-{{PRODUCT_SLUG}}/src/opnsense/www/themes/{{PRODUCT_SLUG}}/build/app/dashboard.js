'use strict';
/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}. BSD 2-Clause licence.
 *
 * Dashboards and protection level. Every number is read from the firewall; a widget
 * without data says why. Widget order and width are kept in this browser.
 */
const A={sys:'/api/diagnostics/system/',fw:'/api/diagnostics/firewall/',ifs:'/api/interfaces/overview/interfaces_info',gw:'/api/routing/settings/search_gateway',arp:'/api/diagnostics/interface/get_arp'};
/* one request for widgets that need the same data at the same time */
const shared={};/* a question that was stopped by a page change must not be reused */
const once=(url,sec=4)=>{const s=shared[url];if(s&&(s.ok||s.c===ctl)&&Date.now()-s.t<sec*1000)return s.p;const p=api(url),n=shared[url]={t:Date.now(),p,c:ctl};p.then(()=>n.ok=1,()=>{if(shared[url]===n)delete shared[url]});return p};
const ifaces=async()=>(await once(A.ifs)).rows.filter(x=>x.identifier&&x.identifier!=='lo0'&&x.enabled);
const isWan=i=>i.identifier==='wan'||(i.gateways||[]).length>0;
const ifState=i=>/up|associated|running/i.test(i.status||'')?['good','Connected']:/no carrier/i.test(i.status||'')?['bad','Cable unplugged']:['bad',plain(i.status)||'Down'];
const speed=i=>plain(i.media).replace(/\s*<.*$/,'').replace(/^(\d+)G[Bb]ase.*/,'$1 Gbit/s').replace(/^(\d+)[Bb]ase.*/,'$1 Mbit/s');
const gwState=g=>g.disabled?['','Switched off']:/^online/i.test(plain(g.status))?['good','Online']:/pending|unknown/i.test(g.status)?['','Checking']:/loss|delay|latency/i.test(g.status)?['warn',plain(g.status)]:['bad',plain(g.status)||'Offline'];
const devices=async()=>{const[a,i]=await Promise.all([once(A.arp),ifaces()]);const w=new Set(i.filter(isWan).map(x=>x.device));return a.filter(x=>!x.permanent&&!x.expired&&!w.has(x.intf))};
const PORTS={20:'FTP',21:'FTP',22:'SSH',23:'Telnet',25:'SMTP',53:'DNS',67:'DHCP',68:'DHCP',80:'HTTP',110:'POP3',123:'NTP',137:'NetBIOS',138:'NetBIOS',139:'NetBIOS',143:'IMAP',161:'SNMP',389:'LDAP',443:'HTTPS',445:'SMB',465:'SMTPS',587:'SMTP',853:'DNS over TLS',993:'IMAPS',995:'POP3S',1194:'OpenVPN',1433:'SQL Server',1723:'PPTP',1900:'UPnP',3306:'MySQL',3389:'Remote Desktop',5060:'SIP',5353:'mDNS',5432:'PostgreSQL',5900:'VNC',6379:'Redis',8080:'HTTP (8080)',8443:'HTTPS (8443)',51820:'WireGuard'};
const svc=(r)=>r.dstport?(PORTS[r.dstport]||`${(r.protoname||'').toUpperCase()} ${r.dstport}`):(r.protoname||'').toUpperCase();
const when=t=>{const d=new Date(t);return isNaN(d)?'':d.toLocaleTimeString('en-GB',{hour:'2-digit',minute:'2-digit',second:'2-digit'})};
const ago=s=>{if(s<90)return Math.round(s)+' s';if(s<5400)return Math.round(s/60)+' min';if(s<172800)return Math.round(s/3600)+' h';return Math.round(s/86400)+' days'};
const uptime=t=>{const m=/(?:(\d+) days?,? *)?(\d+):(\d+)/.exec(t||'');return m?[m[1]&&m[1]+' days',+m[2]&&+m[2]+' h',+m[3]+' min'].filter(Boolean).slice(0,2).join(' '):t};
const most=(l,key,n=5)=>{const c={};l.forEach(x=>{const k=key(x);if(k)c[k]=(c[k]||0)+1});return Object.entries(c).sort((a,b)=>b[1]-a[1]).slice(0,n)};
const link=(u,t)=>h`<a href="${pageUrl(u)}">${t}</a>`;
/* while plugins are installed, the firewall can answer with an empty status */
const edStatus=async()=>{const s=await api('/api/edition/overview/status');if(!s?.profiles||!s.checks)throw new ApiError(200,{errorMessage:'The firewall is busy. Try again in a moment.'});return s};
const can=u=>allItems().some(i=>i.url===u);

/* ---------- widgets: title, width, refresh seconds (0 = live stream), render(box) ---------- */
const put=(e,x)=>{if(e.isConnected){e.innerHTML=out(x);charts_(e)}};
const W={
 sys:['System information','w4',30,async e=>{const[i,t]=await Promise.all([api(A.sys+'system_information'),api(A.sys+'system_time')]);
  put(e,h`<dl class="kv"><dt>Name</dt><dd>${i.name}</dd><dt>Version</dt><dd>${BOOT.version}</dd><dt>Base system</dt><dd>${i.versions[0].replace(/-amd64$/,'')}</dd><dt>Running for</dt><dd>${uptime(t.uptime)}</dd><dt>Date and time</dt><dd>${t.datetime}</dd><dt>Last change of settings</dt><dd>${t.config}</dd></dl>`)}],
 res:['CPU, memory and disk','w4',0,async e=>{let cpu=null,o=null;
  const draw=()=>o&&put(e,h`${cpu===null?h`<div class="load" style="padding:0 0 11px">CPU</div>`:meter('CPU',cpu)}${meter('Memory',100*o.r.memory.used/o.r.memory.total,`${size(o.r.memory.used)} of ${size(o.r.memory.total)}`)}${o.d.devices.filter(x=>x.mountpoint==='/').map(d=>meter('Disk',d.used_pct,`${size(d.used_bytes)} of ${size(d.total_bytes)}`))}${meter('Connections in use',100*o.s.current/o.s.limit,`${num(o.s.current)} of ${num(o.s.limit)}`)}`);
  const load=async()=>{const[r,d,s]=await Promise.all([api(A.sys+'system_resources'),api(A.sys+'system_disk'),once(A.fw+'pf_states')]);o={r,d,s};draw()};
  await load();every(15,()=>load().catch(()=>{}));stream('/api/diagnostics/cpu_usage/stream',x=>{cpu=x.total;draw()})}],
 ifs:['Interfaces','w4',15,async e=>{const l=await ifaces();put(e,rows(null,l.map(i=>{const[c,s]=ifState(i);return[link('/ui/interfaces/overview',i.description),h`<span class="num">${i.addr4||'No address'}</span>`,st(c,c==='good'?speed(i)||s:s)]}),'No interfaces are set up'))}],
 thr:['Network traffic now','w8',0,async(e,b)=>{const l=await ifaces(),N=60;if(!l.length)return put(e,h`<div class="empty">No interfaces are set up</div>`);
  let cur=store.get('thr','');if(!l.some(i=>i.identifier===cur))cur=(l.find(isWan)||l[0]).identifier;
  const D_=Array(N).fill(0),U=Array(N).fill(0);let last=null,seen=0;
  put(e,h`<div style="display:flex;justify-content:space-between;gap:10px;margin-bottom:6px"><select style="width:auto" aria-label="Interface">${l.map(i=>h`<option value="${i.identifier}" ${i.identifier===cur?new Safe('selected'):''}>${i.description}</option>`)}</select><span class="num now"></span></div><div class="plot"><div class="load">Measuring</div></div>`);
  if(!e.isConnected)return;$('select',e).onchange=x=>{cur=x.target.value;store.set('thr',cur);D_.fill(0);U.fill(0);seen=0};
  stream('/api/diagnostics/traffic/stream/2',x=>{const i=x.interfaces[cur],t=x.time-(last||x.time-2);last=x.time;if(!i||t<=0||(!seen++))return;
   const w=isWan(l.find(y=>y.identifier===cur)),a=8*i.inbytes/t,b=8*i.outbytes/t;D_.push(w?a:b);D_.shift();U.push(w?b:a);U.shift();const p=$('.plot',e);if(!p)return;
   const m=Math.max(...D_,...U),k=m>=1e9?1e9:m>=1e6?1e6:1e3,u=k===1e9?'Gbit/s':k===1e6?'Mbit/s':'kbit/s';
   $('.now',e).innerHTML=out(h`Download <b>${rate(D_.at(-1))}</b> &nbsp; Upload <b>${rate(U.at(-1))}</b>`);
   p.innerHTML=out(chart({unit:u,auto:1,h:180,labels:['2 min ago','','1 min ago','','Now'],series:[{name:`Download (${u})`,color:'#257de0',data:D_.map(v=>+(v/k).toFixed(1))},{name:`Upload (${u})`,color:'#f47230',data:U.map(v=>+(v/k).toFixed(1))}]}));charts_(p)})}],
 gw:['Internet connections','w4',15,async e=>{const r=(await once(A.gw)).rows;put(e,rows(null,r.map(g=>{const[c,s]=gwState(g);return[link('/ui/routing/configuration',g.name),h`<span class="mut">${g.interface_descr}, ${g.ipprotocol==='inet6'?'IPv6':'IPv4'}</span>`,h`${st(c,s)}${/\d/.test(g.delay)&&h`<br><small class="mut num">${g.delay}, loss ${g.loss}</small>`}`]}),'No internet connection is set up'))}],
 vpn:['VPN','w4',30,async e=>{const f=(u,d)=>api(u,d).then(x=>x.rows||[]).catch(x=>x.status===403||x.status===404?null:Promise.reject(x));
  const[w,i,o]=await Promise.all([f('/api/wireguard/service/show'),f('/api/ipsec/sessions/search_phase1'),f('/api/openvpn/service/search_sessions',{})]),now=Date.now()/1000,r=[];
  if(w){const p=w.filter(x=>x.type==='peer'),n=p.filter(x=>now-x['latest-handshake']<180).length;r.push([link('/ui/wireguard/general','WireGuard'),p.length?st(n?'good':'',`${n} of ${p.length} online`):st('','Not in use')])}
  if(i)i.length?i.forEach(x=>r.push([link('/ui/ipsec/connections','IPsec: '+(x.phase1desc||x.name)),st(x.connected?'good':'bad',x.connected?'Connected':'Not connected')])):r.push([link('/ui/ipsec/connections','IPsec'),st('','Not in use')]);
  if(o){const n=o.filter(x=>x.is_client||x.type!=='server'&&/ok|connected/i.test(x.status||'')).length;r.push([link('/ui/openvpn/instances','OpenVPN'),o.length?st(n?'good':'',`${n} connected`):st('','Not in use')])}
  put(e,rows(null,r,'Your account may not see the VPN pages'))}],
 src:['Busiest devices now','w4',12,async e=>{const l=await talkers();put(e,bars(l.src.slice(0,6),rate))}],
 dst:['Busiest destinations now','w4',12,async e=>{const l=await talkers();put(e,bars(l.dst.slice(0,6),rate))}],
 app:['Top services, last hour','w4',60,async e=>{const f=await once('/api/diagnostics/netflow/is_enabled',30);if(!f.local)return put(e,h`<div class="empty">Traffic history is switched off, so there is nothing to count. It uses some disk space and CPU.</div>${link('/ui/diagnostics/netflow','Switch it on')}`);
  const t=Math.floor(Date.now()/1000),r=await api(`/api/diagnostics/networkinsight/top/FlowDstPortTotals/${t-3600}/${t}/dst_port,protocol/octets/6`);put(e,bars((Array.isArray(r)?r:[]).map(x=>[plain(x.label||'Other'),+x.total]),size))}],
 svc:['Services','w4',60,async e=>{const r=(await api('/api/core/service/search')).rows,b=r.filter(x=>!x.running);put(e,h`<p style="margin:0 0 8px">${st('good',`${r.length-b.length} running`)}</p>${b.length?rows(null,b.map(x=>[plain(x.description),st('bad','Stopped')])):''}<p style="margin:8px 0 0">${link('/ui/core/service','Start or stop services')}</p>`)}],
 ev:['Blocked by the firewall','w8',15,async e=>{const l=await fwlog(1000),n=await names(),b=l.filter(x=>x.action==='block').slice(0,6);
  put(e,rows(['Time','Interface','From','To','Service','Result'],b.map(x=>[h`<span class="num">${when(x.__timestamp__)}</span>`,n[x.interface]||x.interface,x.src,x.dst,svc(x),tag('bad','Blocked','x')]),'Nothing was blocked recently'))}]};
const names=()=>once('/api/diagnostics/interface/get_interface_names',60);
const fwlog=n=>once(A.fw+'log?limit='+n,8);
async function talkers(){const l=(await ifaces()).filter(i=>!isWan(i));if(!l.length)return{src:[],dst:[]};
 const d=await once('/api/diagnostics/traffic/top/'+l.map(i=>i.identifier).join(','),9),s=[],t={};
 for(const i of Object.values(d))for(const r of i.records||[]){if(!(r.tags||[]).includes('local')&&/^(?!10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|f[cde])/i.test(r.address)){t[r.rname||r.address]=(t[r.rname||r.address]||0)+r.rate_bits}else s.push([r.rname||r.address,r.rate_bits,r.address])}
 return{src:s.sort((a,b)=>b[1]-a[1]),dst:Object.entries(t).sort((a,b)=>b[1]-a[1])}}
const ORDER=['sys','res','ifs','thr','gw','vpn','src','dst','ev'],SIZES=['w4','w6','w8','w12'];
const order=()=>store.get('order',ORDER).filter(k=>W[k]);
const wid=k=>h`<section class="card wid ${store.get('w.'+k,W[k][1])}" draggable="true" data-w="${k}"><header>${W[k][0]}<span class="sp"></span><button title="Move left" aria-label="Move left" data-mv="-1">${new Safe('&#8249;')}</button><button title="Move right" aria-label="Move right" data-mv="1">${new Safe('&#8250;')}</button><button title="Change width" data-size aria-label="Change width">${I('size')}</button><button title="Refresh" data-re aria-label="Refresh">${I('refresh')}</button><button title="Remove" data-rm aria-label="Remove">${I('x')}</button></header><div class="b"><div class="load">Loading</div></div></section>`;
/* never two requests of one widget at the same time, also on a slow firewall */
const lastW={};
const fill=async(e,f)=>{if(e.dataset.busy)return;e.dataset.busy=1;const id=run,k=e.closest('.wid')?.dataset.w;if(lastW[k]&&$('.load',e))e.innerHTML=lastW[k];try{await f(e);if(k&&id===run&&!$('.load',e))lastW[k]=e.innerHTML}catch(x){if(id===run&&e.isConnected)e.innerHTML=out(h`<div class="err">${x.message}</div>`);if(!(x instanceof ApiError))console.error(x)}delete e.dataset.busy};

const tile=(id,ic,l)=>h`<section class="card w3" id="${id}"><div class="stat"><span class="ic">${I(ic)}</span><div><strong class="num">…</strong><span class="mut">${l}</span></div></div></section>`;
const tileSet=(id,v,l)=>{const e=$('#'+id);if(!e)return;$('strong',e).textContent=v;if(l)$('.mut',e).textContent=l};
pages.dash=()=>h`${ph('Status dashboard','',btn('Add widget','plus','','data-add'),btn('Reset layout','','','data-reset'))}
 <div class="grid" style="margin-bottom:12px">${tile('t1','globe','internet connection')}${tile('t2','user','devices online')}${tile('t3','range','open connections')}${tile('t4','shield','blocked by the firewall')}</div><div class="grid" id="wg">${order().map(wid)}</div>`;
after.dash=()=>{
 const tiles=async()=>{const q=(p,f)=>p.then(f).catch(()=>f(null));await Promise.all([
  q(once(A.gw),r=>{const g=r&&r.rows.filter(x=>!x.disabled&&x.ipprotocol==='inet');const c=g?.map(x=>gwState(x)[0]);tileSet('t1',!g?'–':!g.length?'Not set up':c.includes('good')?'Online':c.includes('warn')?'Slow':c.every(x=>!x)?'Checking':'Offline')}),
  q(devices(),r=>tileSet('t2',r?num(new Set(r.map(x=>x.mac)).size):'–')),q(once(A.fw+'pf_states'),r=>tileSet('t3',r?num(r.current):'–')),
  q(fwlog(1000),r=>{if(!r||!r.length)return tileSet('t4',r?'0':'–');tileSet('t4',num(r.filter(x=>x.action==='block').length),'blocked since '+when(r.at(-1).__timestamp__).slice(0,5))})])};
 tiles();every(15,tiles);
 let d;const save=()=>store.set('order',$$('.wid').map(x=>x.dataset.w));
 $$('.wid').forEach(w=>{const[,,sec,f]=W[w.dataset.w],b=$('.b',w);fill(b,f);if(sec)every(sec,()=>fill(b,f));
  w.ondragstart=()=>{d=w;w.classList.add('drag')};w.ondragend=()=>{w.classList.remove('drag');d=null;save()};w.ondragover=e=>{if(!d)return;e.preventDefault();if(d!==w){const r=w.getBoundingClientRect();w.parentNode.insertBefore(d,e.clientX>r.left+r.width/2?w.nextSibling:w)}};
  $$('[data-mv]',w).forEach(x=>x.onclick=()=>{const o=x.dataset.mv<0?w.previousElementSibling:w.nextElementSibling;if(o){x.dataset.mv<0?o.before(w):o.after(w);save();x.focus()}});
  $('[data-size]',w).onclick=()=>{const c=SIZES.findIndex(x=>w.classList.contains(x)),n=SIZES[(c+1)%4];w.classList.replace(SIZES[c],n);store.set('w.'+w.dataset.w,n);charts_(w)};
  $('[data-re]',w).onclick=()=>{for(const k in shared)delete shared[k];sec?fill(b,f):go()};$('[data-rm]',w).onclick=()=>{store.set('order',order().filter(x=>x!==w.dataset.w));go()}});
 $('[data-reset]').onclick=()=>{store.del('order');Object.keys(W).forEach(k=>store.del('w.'+k));go()};
 $('[data-add]').onclick=async()=>{const l=Object.keys(W).filter(k=>!order().includes(k));if(!l.length)return toast('All widgets are already on the dashboard');
  const p=ask('Add widget',h`${l.map(k=>h`<label style="display:flex;gap:9px;padding:5px 0"><input type="checkbox" value="${k}"> ${W[k][0]}</label>`)}`,'Add');const c=$$('.dlg input');if(await p){const n=c.filter(x=>x.checked).map(x=>x.value);if(n.length){store.set('order',[...order(),...n]);go()}}}};

/* ---------- security ---------- */
pages.security=async()=>{
 const soft=p=>p.catch(e=>e.status===403||e.status===404?null:Promise.reject(e));
 const[s,log,ids,dns,cs]=await Promise.all([soft(edStatus()),soft(fwlog(5000)),soft(api('/api/ids/service/query_alerts',{rowCount:500,current:1})),soft(api('/api/unbound/overview/totals/8')),soft(api('/api/crowdsec/decisions/search',{rowCount:1,current:1}))]);
 const b=(log||[]).filter(x=>x.action==='block'),al=ids?.rows||[],drop=al.filter(x=>x.alert_action==='blocked'||x.alert_action==='drop'),n=log?await names().catch(()=>({})):{};
 const lan=new Set((await ifaces().catch(()=>[])).filter(i=>!isWan(i)).map(i=>i.device)),out_=b.filter(x=>!lan.has(x.interface));
 /* blocked over time, 24 equal parts of the time that the log covers */
 let ch=h`<div class="empty">Nothing was blocked recently</div>`;
 if(b.length>1){const t=log.map(x=>+new Date(x.__timestamp__)),a=Math.min(...t),z=Math.max(...t)+1,k=Array(24).fill(0);b.forEach(x=>k[Math.floor(24*(new Date(x.__timestamp__)-a)/(z-a))]++);ch=chart({unit:'',auto:1,h:200,labels:[0,1,2,3,4].map(i=>when(a+(z-a)*i/4).slice(0,5)),series:[{name:'Blocked connections',color:'#257de0',data:k}]})}
 const tot=v=>v?.total??0;
 return h`${ph('Security dashboard',log&&log.length?`Firewall log since ${when(log.at(-1).__timestamp__)}, ${num(log.length)} entries.`:'',btn('Refresh','refresh','','data-again'))}
 <div class="grid">${stat('shield',log?num(b.length):'–','connections blocked')}${stat('bug',ids?num(drop.length):'–',ids&&al.length>drop.length?`attacks blocked, ${num(al.length-drop.length)} more reported`:'attacks blocked by intrusion prevention')}${stat('filter',dns&&!Array.isArray(dns)?num(tot(dns.blocked)):'–','sites blocked by the DNS filter')}${stat('user',cs?num(cs.total):'–','addresses blocked by CrowdSec now')}
 ${card('Blocked connections',ch,'w8')}
 ${s&&card(`Protection check: ${s.score} of 100`,h`<div class="pv" style="margin:0"><ul>${s.checks.map(c=>h`<li title="${c.detail}">${st(c.ok?'good':c.ok===null?'':'bad','')}<a href="${c.id==='password'?'#/setup/password':['ips','dnsbl'].includes(c.id)?'#/profiles':frameUrl(c.link)}">${c.title}</a></li>`)}</ul></div>`,'w4')}
 ${log&&card('Addresses blocked most, from outside',bars(most(out_,x=>x.src),num),'w4')}${log&&card('Services they tried to reach',bars(most(out_,svc),num),'w4')}
 ${log&&card('Devices inside with blocked traffic',bars(most(b.filter(x=>lan.has(x.interface)),x=>x.src),num),'w4')}
 ${dns&&!Array.isArray(dns)&&Object.keys(dns.top_blocked||{}).length?card('Blocked sites',bars(Object.entries(dns.top_blocked).map(([d,v])=>[d,v.total,plain(v.blocklist)]),num),'w4'):''}
 ${card('Attacks found by intrusion prevention',al.length?rows(['Time','What happened','From','To','Result'],al.slice(0,8).map(x=>[h`<span class="num">${when(x.timestamp)}</span>`,plain(x.alert),x.src_ip,x.dest_ip,/block|drop/.test(x.alert_action)?tag('bad','Blocked','x'):tag('warn','Alert only')])):h`<div class="empty">${s?.checks.some(c=>c.id==='ips'&&(c.ok||/only detects/.test(JSON.stringify(c))))?'No attacks found so far.':h`Intrusion prevention is switched off. <a href="#/profiles">Choose a protection level</a> to switch it on.`}</div>`,'w8')}</div>`};

/* ---------- network overview ---------- */
pages.netmap=async()=>{const[l,g,a]=await Promise.all([ifaces(),once(A.gw).then(x=>x.rows).catch(()=>[]),once(A.arp).catch(()=>[])]);
 const w=l.filter(isWan),i=l.filter(x=>!isWan(x)),count=d=>new Set(a.filter(x=>x.intf===d&&!x.permanent&&!x.expired).map(x=>x.mac)).size;
 const W4=g.filter(x=>x.ipprotocol==='inet'),box=x=>{const[c,s]=ifState(x);return h`<div class="n">${I(x.is_physical||x.vlan_tag?'net':'vpn')}<span><b>${x.description}</b><br><span class="mut">${x.addr4||'No address'}${x.vlan_tag&&`, VLAN ${x.vlan_tag}`}</span></span><span class="sp"></span><span>${(n=>n===1?'1 device':num(n)+' devices')(count(x.device))}<br>${st(c,s)}</span></div>`};
 return h`${ph('Network overview','How this firewall connects your networks.',btn('Refresh','refresh','','data-again'))}<section class="card"><div class="b" style="background:#fafbfc;padding:26px"><div class="map"><div class="col">${w.length?w.map(x=>{const q=W4.find(y=>y.interface===x.identifier),[c,s]=q?gwState(q):ifState(x);return h`<div class="n" style="display:block;text-align:center">${I('globe')}<br><b>${x.description}</b><br><span class="mut">${x.addr4||'No address'}</span><br>${st(c,s)}</div>`}):h`<div class="n">No internet port is set up. <a href="#/setup/internet">Set it up</a></div>`}</div><div class="l"></div><div class="n" style="border-top:3px solid var(--red)">${I('shield')}<br><b>${BOOT.host.split('.')[0]}</b><br><span class="mut">${BOOT.version}</span></div><div class="l"></div><div class="col">${i.map(box)}</div></div></div></section>`};

/* ---------- protection level ---------- */
const LV={home:'Malware, phishing and known attackers. Ads and trackers are filtered. Least likely to block something you need.',gaming:'For consoles and gaming PCs. Lighter checks and the lightest ad list, so games and voice chat work.',office:'Home, plus exploits, scans, web attacks, scam sites, adult sites and gambling.',school:'Office, plus file sharing, ways around the filter and unsafe search engines.',strict:'School, plus remote-access tools and strict ad blocking. You will need to allow some sites.'};
const lvIds=s=>String(s||'').split('-').filter(Boolean),lvName=(p,s)=>lvIds(s).map(i=>p.find(x=>x.id===i)?.name||i).join(' + ');
const levels=(p,sel,items)=>{const on=lvIds(sel);return h`<div class="opt">${p.map(x=>h`<button type="button" data-lv="${x.id}" class="${on.includes(x.id)&&'on'}" aria-pressed="${on.includes(x.id)}"><b>${I(x.id==='gaming'?'game':'shield')}${x.name}</b>${LV[x.id]||x.summary}<small class="mut">${x.rulesets} IPS rule sets · ${x.dnsbl} DNS lists</small></button>`)}</div><div id="lvx">${included(p,on,items)}</div><div class="pv" id="pv"></div>`};
/* everything the chosen levels block together, and which level brings it */
const included=(p,on,items)=>{const L=p.filter(x=>on.includes(x.id)),ads=['ads3','ads2','ads1'].filter(a=>L.some(x=>x.items.includes(a))),l=(items||[]).map(i=>({...i,by:L.filter(x=>x.items.includes(i.id))})).filter(i=>!/^ads/.test(i.id)||(ads.length?i.id===ads[0]:i.id==='ads2'));
 return h`<div class="inc"><b>${L.length?h`Included with ${L.map(x=>x.name).join(' + ')}`:'Choose one or more levels to see what they block'}</b><ul>${l.map(i=>h`<li class="${!i.by.length&&'no'}">${I(i.by.length?'ok':'x')}<span>${i.name}${i.by.length>0&&L.length>1&&h`<small>${i.by.map(x=>x.name).join(', ')}</small>`}</span></li>`)}</ul>${L.length>1&&on.includes('gaming')&&h`<div class="note">Everything from all chosen levels is checked, so the lighter checks of Gaming do not apply any more. For the fastest games choose only Gaming.</div>`}</div>`};
const PS={ok:'good',running:'warn',warning:'warn',error:'bad'};
const showRun=p=>{const e=$('#pv');if(!e)return;e.innerHTML=out(p.steps?.length?h`<b>${p.state==='running'?'Switching on. This can take a few minutes; you may leave this page.':plain(p.message)}</b><ul>${p.steps.filter(x=>x.step!=='Finished').map(x=>h`<li>${st(PS[x.status]||'',x.step)}<span class="mut">${x.detail}</span></li>`)}</ul>`:'')};
/* start a level and follow it; resolves with the final state */
async function applyLevel(id){const r=await api('/api/edition/overview/apply/'+id,{});if(r.status!=='ok')throw new ApiError(200,{errorMessage:r.message});await new Promise(r=>setTimeout(r,1500));return follow()}
async function follow(){const my=run;for(;;){let p={state:'running'};try{p=await api('/api/edition/overview/progress')}catch(e){if(e.status===403)throw e}if(my!==run)return p;showRun(p);if(p.state!=='running')return p;await new Promise(r=>setTimeout(r,2500))}}
pages.profiles=async()=>{const s=LVP=await edStatus(),c=id=>s.checks.find(x=>x.id===id)?.ok;
 return h`${ph('Protection level','Who uses this network? Choose one level or several. They set intrusion prevention, the DNS filter and blocking of known attackers.')}<div class="grid"><section class="card w8"><header>Level${s.applied&&h` ${tag('info','Now: '+(s.applied.name||s.applied.profile))}`}</header><div class="b">${levels(s.profiles,s.applied?.profile,s.items)}<div class="note">If a site stops working, allow it on the DNS filter page.</div></div><div class="ff"><span style="flex:1"></span>${btn('Switch on','ok','p','data-go '+(BOOT.readonly?'disabled':''))}</div></section>
 ${card('What is on now',rows(null,[['Intrusion prevention',c('ips'),'/ui/ids',s?.checks?.some(x=>x.id==='ips'&&/only detects/.test(JSON.stringify(x)))&&'Only log'],['DNS filter',c('dnsbl'),'/ui/unbound/dnsbl/index'],['Known attackers (CrowdSec)',c('crowdsec'),'/ui/crowdsec/general/index']].map(([n,o,u,w])=>[link(u,n),st(o?'good':w?'warn':'bad',o?'On':w||'Off')])),'w4')}</div>`};
const pickLevel=(p,items,f)=>{const l=$$('[data-lv]');l.forEach(b=>b.onclick=()=>{b.setAttribute('aria-pressed',b.classList.toggle('on'));const on=lvNow();$('#lvx').innerHTML=out(included(p,on,items));f?.(on.join('-'))})},lvNow=()=>$$('[data-lv].on').map(b=>b.dataset.lv);
let LVP=null;
after.profiles=async()=>{pickLevel(LVP.profiles,LVP.items);const g=$('[data-go]');const watch=async f=>{g.disabled=true;try{const p=await f();if(route!=='profiles')return;p.state==='done'?toast(plain(p.message)):toast(plain(p.message)||'The level could not be switched on.',true);if(p.state==='done')go()}catch(e){toast(e.message,true)}g.disabled=BOOT.readonly};
 g.onclick=()=>{const s=lvNow();if(!s.length)return toast('Choose a level first',true);watch(()=>applyLevel(s.join('-')))};
 const p=await api('/api/edition/overview/progress');if(p.state==='running'){showRun(p);watch(follow)}};
