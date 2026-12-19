// SPDX-License-Identifier: AGPL-3.0-only
// All displayed values, including game-provided strings, become text nodes.
'use strict';
(() => {
const $ = id => document.getElementById(id);
const data = window.PT_DATA;
const main = $('workspace'), modal = $('modal');
if (!data) {
    main.textContent = 'Metadata unavailable. Keep the web files together and reload.';
    return;
}
function el(tag, attrs, ...children) {
    const node = document.createElement(tag);
    for (const [key, value] of Object.entries(attrs || {})) {
        if (value == null || value === false) continue;
        if (key.startsWith('on')) node.addEventListener(key.slice(2), value);
        else node.setAttribute(key, value);
    }
    node.append(...children.flat(Infinity).filter(child => child != null && child !== false));
    return node;
}
const paths = {
    overview:'M3 3h7v8H3zM14 3h7v5h-7zM3 15h7v6H3zM14 12h7v9h-7z',
    items:'m12 2 9 5v10l-9 5-9-5V7zM3 7l9 5 9-5m-9 5v10M7 5l9 5',
    pals:'M7 14q5-8 10 0c6 8-1 7-5 6-4 1-11 2-5-6M3 7a2 3 0 1 0 .1 0M9 2a2 3 0 1 0 .1 0M15 2a2 3 0 1 0 .1 0M21 7a2 3 0 1 0 .1 0',
    players:'M9 4a4 4 0 1 0 .1 0M2 21v-2q0-4 7-4t7 4v2M16 4a4 4 0 0 1 0 8m2 3q4 0 4 6',
    base:'M2 11 12 2l10 9M5 9v12h5v-7h4v7h5V9',
    docs:'M4 4h16q2 0 2 2v12q0 2-2 2H4q-2 0-2-2V6q0-2 2-2m3 5 3 3-3 3m6 0h4',
    settings:'M4 5h4m4 0h8M4 12h10m4 0h2M4 19h1m4 0h11M8 3h4v4H8zM14 10h4v4h-4zM5 17h4v4H5z',
    search:'M10 3a7 7 0 1 1-.1 0M15 15l6 6', down:'m6 9 6 6 6-6', user:'M12 3a4 4 0 1 0 .1 0M4 21v-2q0-4 8-4t8 4v2',
    star:'m12 2 3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1z',
    kit:'M3 8h18v12H3zM8 8V4h8v4M3 13h18M12 11v4', close:'M5 5l14 14M19 5 5 19',
    copy:'M8 8h12v13H8zM4 16V3h12', plus:'M12 4v16M4 12h16', minus:'M4 12h16',
    back:'m15 6-6 6 6 6', next:'m9 6 6 6-6 6', refresh:'M20 10a8 8 0 1 0-2 8M20 4v6h-6',
    arrow:'M4 12h16m-6-6 6 6-6 6', clock:'M12 3a9 9 0 1 0 .1 0m0 4v5l3 2',
    send:'m3 10 18-7-7 18-3-8zM11 13 21 3',
};
function svg(tag, attrs, ...children) {
    const n = document.createElementNS('http:' + '//www.w3.org/2000/svg',tag);
    for (const [key,value] of Object.entries(attrs)) n.setAttribute(key,value);
    n.append(...children);
    return n;
}
const icon = name => svg('svg',{viewBox:'0 0 24 24',class:'icon','aria-hidden':true},svg('path',{d:paths[name]}));
const box = (cls,...kids) => el('div',{class:cls},...kids);
const text = (s,cls='muted') => el('p',{class:cls},s);
const tag = (s,cls='') => el('span',{class:'badge '+cls},s);
const row = (...kids) => box('row',...kids);
const stack = (...kids) => box('stack',...kids);
const panel = (heading,...kids) => box('panel',el('h3',{},heading),...kids);
const spacer = () => box('spacer');
const button = (title,onclick,name='',cls='') => el('button',{class:'btn '+cls,onclick},name && icon(name),title);
const glyph = (name,title,onclick,cls='') => el('button',{class:'icon-btn '+cls,title,'aria-label':title,onclick},icon(name));
function select(label, options, value, change) {
    return el('select',{'aria-label':label,onchange:e=>change(e.target.value)},options.map(([v,title])=>
        el('option',{value:v,selected:String(v)===String(value)},title)));
}
let toastTimer;
function toast(s) {
    if (modal.open) {
        const note=modal.querySelector('.dialog-note');
        note.textContent=s;
        note.scrollIntoView({block:'nearest'});
        return;
    }
    clearTimeout(toastTimer);
    $('toast').textContent=s;
    $('toast').hidden=false;
    toastTimer=setTimeout(()=>$('toast').hidden=true,5000);
}
function dialog(title, content) {
    modal.replaceChildren(box('row dialog-head',el('h2',{class:'grow'},title),glyph('close','Close',()=>modal.close())),
        content,el('div',{class:'dialog-note',role:'status'}));
    if (!modal.open) modal.showModal();
    modal.scrollTop=0;
}
async function copy(value) {
    try { await navigator.clipboard.writeText(value); toast('Copied to clipboard'); }
    catch {
        const field=el('textarea',{readonly:true,rows:4,'aria-label':'Copy manually'},value);
        dialog('Copy manually',field);
        field.select();
    }
}

// Original low-poly category illustrations. These are visual placeholders.
// Only opt-in, same-origin WebP files replace them, never remote image links.
function art(kind, d) {
    const seed = Array.from(d.id).reduce((a,v)=>(a*31+v.charCodeAt(0))>>>0,0);
    const p = (fill,path)=>svg('path',{fill,d:path});
    const c = (fill,cx,cy,r)=>svg('circle',{fill,cx,cy,r});
    const base='currentColor', shine='#ffffff77', shadow='#10162966', dark='#101629aa';
    let tint=seed%8, parts;
    const id=d.id.toLowerCase();
    if (kind==='pals') {
        const ears=[
            'M21 49 18 12 44 29H56L82 12 79 49Z',
            'M32 47Q3 0 30 9L49 43 70 9Q97 0 68 47',
            'M35 53Q-6 34 22 14L29 29 47 23 50 8 61 24 71 29 78 14Q106 34 65 53',
            'M23 55 8 27 34 32 24 13 47 22 50 7 65 24 76 13 66 32 92 27 77 55',
        ];
        const face={sheepball:2,pinkcat:0,chickenpal:4,penguin:5,kitsunebi:3,garm:0,anubis:1,catmage:0,mopbaby:2,soldierbee:6,cowpal:2}[id]??(seed%7);
        tint={sheepball:6,pinkcat:7,chickenpal:5,kitsunebi:0,penguin:1,garm:6,anubis:5,catmage:2,mopbaby:1,soldierbee:5,cowpal:7}[id]??tint;
        parts=[p(base,ears[face]||'M15 49 3 55 23 71 77 71 97 55 85 49Z'),p(base,'M16 53 29 32 50 24 71 32 84 53 88 71 68 86 50 91 32 86 12 71Z'),
            p(shine,'M16 53 29 32 50 24 71 32 39 36Z'),p(shadow,'M88 71 68 86 50 91 32 86 12 71 27 70 50 78 73 70 84 53Z'),
            p('#fff9e7','M27 70 41 63 50 68 59 63 73 70 62 82 50 85 38 82Z'),
            c('#172433',33,57,6),c('#172433',67,57,6),c('white',32,55,2),c('white',66,55,2),p('#172433','M45 68h10l-5 6Z')];
        if (face===2) {
            parts.unshift(c(base,24,63,19),c(base,76,63,19),c(base,50,28,19));
            parts.push(p(shine,'M23 43Q20 10 47 24Q63 9 76 33Q62 55 52 40Q29 56 23 43'));
        }
        if (face===3 || face===0) {
            parts.push(p(shadow,'M15 55 27 35 40 53 33 64 20 61Z M85 55 73 35 60 53 67 64 80 61Z'));
            parts.push(p('#fffacb','M45 32 50 25 55 32 50 42Z'));
        }
        if (face===4 || face===5) {
            parts.push(p('#ffbc44','M34 65 50 59 66 65 50 77Z'),p('#da773b','M34 65H66L50 77Z'));
            if (face===4) parts.push(p('#ff7274','M30 35 23 17 39 21 47 6 56 18 72 11 68 31Z'));
        }
        if (face===6) parts.push(p('#684434','M20 43 33 29 67 29 80 43Z M35 27 23 8 29 5 41 26Z M65 27 77 8 71 5 59 26Z'));
    } else if (/sphere/.test(id)) {
        tint=({PalSphere:1,PalSphere_Mega:3,PalSphere_Giga:5,PalSphere_Tera:4,PalSphere_Master:2})[d.id]??tint;
        parts=[c(base,50,50,37),p(shadow,'M13 49Q51 86 80 28A37 37 0 1 1 13 49'),
            p(shine,'M18 39A34 34 0 0 1 62 20L35 29Z'),p('#1f3953','M13 43Q51 59 87 43V54Q50 73 13 54Z'),
            p('#ffe494','M14 45Q50 60 86 45L86 48Q50 64 14 48Z'),c('#ffe494',50,56,13),c('#263443',50,56,10),c('#faf8db',50,56,5)];
    } else if (/wood/.test(id)) {
        tint=0;
        const log=(x,y)=>svg('g',{transform:'translate('+x+' '+y+') rotate(-28)'},p('#a6562b','M0 0H43Q57 11 43 23H0Z'),
            p('#dc8545','M0 0H43L49 6H0Z'),p('#6b3521','M0 17 35 15 26 18 48 17 43 23H0Z'),
            c('#6b3521',0,11,12),c('#ffcf81',0,11,10),c('#bb6b36',0,11,7),c('#ffcf81',0,11,5),c('#bb6b36',0,11,2));
        parts=[log(15,51),log(38,68),log(22,35),p('#7fc752','M47 28Q35 12 48 8L53 25Q58 6 73 9Q69 23 47 28')];
    } else if (/stone|ore|coal|sulfur/.test(id)) {
        tint=id==='coal'?2:id==='sulfur'?5:id.includes('ore')?0:6;
        parts=[p(base,'M9 66 21 39 56 19 76 24 92 60 80 76 35 84Z'),
            p(shadow,'M9 66 21 39 48 47 35 84Z'),p(shine,'M21 39 56 19 76 24 48 47Z'),
            p(shadow,'M48 47 76 24 67 60 35 84Z'),p(dark,'M35 84 67 60 92 60 80 76Z'),
            p('#20253044','M9 66 21 39 56 19 76 24 92 60 80 76 35 84Z')];
    } else if (/crystal|quartz|organ|fragment/.test(id)) {
        tint=/^pal_crystal/.test(id)?1:tint;
        const gem=(angle)=>svg('g',{transform:'rotate('+angle+' 49 77)'},p(base,'M34 68 36 32 50 7 65 32 65 68 50 87Z'),
            p(shine,'M36 32 50 7 44 34 45 76 34 68Z'),p(shadow,'M50 7 65 32 65 68 50 87 55 35Z'),p('#fff9','M37 32 50 7 44 33Z'));
        parts=[gem(-29),gem(31),gem(3),p('white','M78 8 80 17 88 19 80 21 78 30 76 21 68 19 76 17Z')];
    } else if (/ingot/.test(id)) {
        tint=6;
        parts=[p(base,'M8 60 16 41 63 18 86 30 92 51 39 82Z'),p(shine,'M16 41 63 18 86 30 41 55Z'),
            p(shadow,'M8 60 16 41 41 55 39 82Z'),p(dark,'M41 55 86 30 92 51 39 82Z'),
            p('#fffd','M24 45 56 21 66 20 31 50ZM35 52 73 24 76 25 38 54Z')];
    } else if (/berries|tomato/.test(id)) {
        tint=4;
        const fruit=(x,y)=>svg('g',{}, c('#e94359',x,y,19),p('#982549','M'+(x-19)+' '+y+'q18 15 37-5a19 19 0 0 1-37 5'),c('#ffbd9e',x-6,y-8,4));
        parts=[fruit(31,50),fruit(70,50),fruit(50,67),p('#86cb57','M51 43Q24 39 23 14Q41 17 50 34Q56 7 80 12Q74 36 51 43')];
    } else if (/arrow/.test(id)) {
        tint=3;
        const arrow=x=>svg('g',{transform:'translate('+x+',0) rotate(-6 50 50)'},
            p('#bd7d4f','M22 74 75 21 79 25 26 78Z'),p('#a6c2d3','M52 31 85 14 69 46 65 34Z'),
            p('#f2fafc','M52 31 85 14 65 34Z'),p('#90e5d3','M36 54 35 69 20 83 20 70Z'),
            p('#3daad7','M35 69 48 67 33 83 20 83Z'));
        parts=[arrow(-9),arrow(10)];
    } else if (/sword|spear|knife|weapon/i.test(id+d.category)) {
        tint=6;
        parts=[p('#bf7844','M12 81 40 53 48 61 20 89Z'),p('#c5dcf5','M32 54 70 16 91 9 84 30 46 68Z'),
            p('#6582a4','M39 61 91 9 84 30 46 68Z'),p('white','M32 54 70 16 91 9 73 20 36 57Z'),
            p('#f0bb62','M20 48 27 42 58 73 52 80Z M8 82 14 76 24 86 18 92Z')];
    } else if (/medicine|oil|milk|fluid/.test(id)) {
        tint=id==='milk'?6:3;
        parts=[p('#b0e7ef','M37 18H63V38C101 62 75 89 50 89S-1 62 37 38Z'),
            p(base,'M26 54Q40 44 52 51T74 54C88 83 12 96 26 54'),p(shadow,'M26 66Q58 85 75 55C89 86 25 92 26 66'),
            p('#b17644','M34 9H66L62 24H38Z'),p('#fef9d8','M33 23H67V30H33Z'),c('#fff9',35,56,6)];
    } else if (/money|coin/.test(id)) {
        tint=5;
        parts=[c('#b76d24',50,54,36),c('#ffe487',50,48,36),c('#cf8d22',50,48,30),c('#ffc84b',51,50,28),
            p('#fff5b0','M18 36 36 17 56 13 14 53Z M63 16 76 24 27 73 19 63Z'),p('#bb712d','M50 25 67 48 50 71 33 48Z'),p('#ffe88c','M50 30 61 47 50 65 39 47Z')];
    } else if (/armor|shield/i.test(id+d.category)) {
        parts=[p('#ffdb88','M14 20 50 9 86 20Q90 73 50 92Q10 73 14 20'),
            p(base,'M21 25 50 16 79 25Q79 66 50 83Q21 66 21 25'),p(shadow,'M50 16 79 25Q79 66 50 83Z'),
            p('#fff5b0','M50 29 57 44 68 49 56 53 50 67 44 53 32 49 44 44Z')];
    } else if (/egg/.test(id)) {
        parts=[p(base,'M50 10C80 10 102 89 50 89S20 10 50 10'),p(shadow,'M64 16C88 31 96 89 50 89Q27 89 20 67Q70 92 64 16'),
            c('#fff9',39,32,8),c('#fff8',58,56,10),c('#fff9',36,65,5)];
    } else {
        parts=[p(base,'M12 32 50 12 88 32V71L50 90 12 71Z'),p(shine,'M12 32 50 12 88 32 50 51Z'),
            p(shadow,'M50 51 88 32V71L50 90Z'),p('#ffe7af','M29 23 38 18 76 38V55L67 60V42Z'),
            p('#ffe7af','M63 18 72 23 33 42V80L24 77V38Z')];
    }
    const card=box('art a'+tint,svg('svg',{viewBox:'0 0 100 100','aria-hidden':true},...parts));
    if (settings.art && /^[a-z0-9_-]+$/i.test(d.id)) {
        const img=el('img',{alt:'',src:'art/'+kind+'/'+d.id+'.webp',loading:'lazy'});
        img.onload=()=>card.replaceChildren(img);
        card.append(img);
        img.onerror=()=>img.remove();
    }
    return card;
}

const settings={favorites:[], kits:[], cart:[], presets:[], art:false};
try { Object.assign(settings,JSON.parse(localStorage.getItem('bunyx.v1')||'{}')); } catch {}
function save() {
    try { localStorage.setItem('bunyx.v1',JSON.stringify(settings)); }
    catch { toast('Browser storage unavailable. Changes last this session only.'); }
}
const offline={online:false,players:[],actions:[],enabled:[]};
let server=offline, chosen='', busy=false, section='items', lastOptions={};
const local=location.protocol==='file:';
const target=()=>chosen||server.ownerId;
const recipient=()=>server.players.find(p=>p.id===target());
const mention=()=>!chosen||chosen===server.ownerId?'@me':'@'+chosen;
const name=()=>recipient()?.name||(!chosen?'Me':'Disconnected');
const enabled=cmd=>server.online && recipient() && server.enabled.includes(cmd);
function header() {
    $('status').textContent=server.online?'Trial online':'Offline';
    $('status').classList.toggle('live',server.online);
    $('target').replaceChildren(el('button',{class:'btn',onclick:choose,'aria-label':'Target player: '+name()},
        icon('user'),el('span',{},name()),icon('down')));
    $('options').replaceChildren(glyph('settings','Settings',preferences));
}
async function sync() {
    if (!local) {
        try {
            const res=await fetch('/api/status',{cache:'no-store',redirect:'error',signal:AbortSignal.timeout(5000)});
            if (!res.ok) throw Error();
            server=await res.json();
        } catch { server=offline; }
    }
    header();
}
function choose() {
    const list=server.players.map(p=>button(p.name+' · '+p.id.slice(-8),()=>{
        chosen=p.id===server.ownerId?'':p.id;
        modal.close();
        header(); render();
    },'user',target()===p.id?'primary':''));
    dialog('Target player',stack(...list,!list.length&&text('No connected players. Offline commands default to @me.'),
        button('Refresh roster',async()=>{await sync();choose();render();},'refresh')));
}
function preferences() {
    const check=el('input',{type:'checkbox',checked:settings.art,onchange:e=>{
        settings.art=e.target.checked;save();render();
    }});
    dialog('PalTools settings',stack(
        el('label',{class:'row'},check,'Use local WebP artwork'),
        text('Icons are original placeholders. Supply licensed images under art/items or art/pals, named by exact ID.'),
        text('Catalog reference only. Item data build 24575825 · target 27199143. Other source builds unconfirmed.'),
        text('Favorites, kits and presets stay in this browser. Live actions require an authorized NetBird owner device. Authentik is optional.'),
        text('AGPLv3 · Request source in game with !help source.'),
        button('Refresh connection',async()=>{await sync();render();modal.close();},'refresh')));
}
function lock() {
    for (const btn of document.querySelectorAll('[data-action]')) {
        const cmd=btn.dataset.action;
        btn.disabled=busy || !enabled(cmd) || (cmd==='tp'&&!chosen);
        btn.title=busy?'Waiting for the current request':!server.online?'Private trial connection required':
            !recipient()?'Select a connected player':!server.enabled.includes(cmd)?'Disabled in trial':'';
    }
}
function live(label,cmd,run,cls='') {
    const btn=button(label,run,'send',cls);
    btn.dataset.action=cmd;
    btn.disabled=busy||!enabled(cmd)||(cmd==='tp'&&!chosen);
    return btn;
}
// One fresh ID per explicit request. Never replay a lost acknowledgement.
async function send(command,args,onReply,items=null) {
    if (busy||!enabled(command)) return;
    const playerId=target();
    busy=true;lock();
    const results=[];
    const calls=items||[args];
    try {
        for (const params of calls) {
            if (!server.online || !server.players.some(p=>p.id===playerId)) throw Error('Recipient offline.');
            const id=crypto.randomUUID().replaceAll('-','');
            toast('Request '+(results.length+1)+' of '+calls.length+'…');
            const response=await fetch('/api/actions',{method:'POST',redirect:'error',
                signal:AbortSignal.timeout(6000),
                headers:{'Content-Type':'application/json','X-PalTools-CSRF':server.csrf},
                body:JSON.stringify({id,command,target:playerId,args:params})});
            const ack=await response.json();
            if (response.status!==202 || ack.id!==id) throw Error(ack.error||'Request rejected.');
            for (let i=0;i<15;i++) {
                await new Promise(resolve=>setTimeout(resolve,700));
                await sync();
                if (!server.online || server.result?.id===id) break;
            }
            if (server.result?.id!==id) throw Error('No matching reply. Check game state before repeating.');
            const r=server.result;
            results.push((items?params[0]+' · ':'')+r.message);
            if (r.status==='refused'||(items&&r.message!=='Inventory increase confirmed.')) break;
            if (onReply && target()===playerId) onReply(r.message);
        }
    } catch (err) {
        results.push(err instanceof TypeError || err.name==='TimeoutError'?
            'Connection interrupted. Check the game and activity before retrying.':err.message);
    } finally {
        busy=false;lock();
        if (items) dialog('Kit responses',stack(...results.map(s=>text(s)),text('Verify quantities in game. Remaining entries stop at the first unconfirmed grant.')));
        else toast(results.join(' '));
    }
}

const views={overview:'Overview',items:'Items',pals:'Paldeck',players:'Players',base:'Bases',docs:'Commands'};
const nav=$('nav');
for (const [id,label] of Object.entries(views)) {
    if (id==='overview'||id==='items'||id==='docs') nav.append(el('span',{class:'eyebrow'},
        {overview:'Server',items:'Workbench',docs:'Reference'}[id]));
    nav.append(el('a',{class:'nav-item',href:'#'+id,id:'nav-'+id},icon(id),label));
}
const featured={
    items:'PalSphere Wood Stone Pal_crystal_S Berries Arrow CopperIngot Money Medicines Sword Egg PalSphere_Mega CopperOre Shield_01 Milk Quartz',
    pals:'SheepBall PinkCat ChickenPal Kitsunebi Penguin Garm Anubis CatMage MopBaby CuteFox CowPal SoldierBee'
};
const state={};
const index={};
for (const kind of ['items','pals']) {
    const ids=featured[kind].split(' ');
    index[kind]=new Map(data[kind].map(d=>[d.id,d]));
    state[kind]={term:'',page:0,selected:ids[0],group:'All',sort:'featured',extra:{},quantity:kind==='items'?1:5};
    data[kind].sort((a,b)=>(ids.indexOf(a.id)+1||100)-(ids.indexOf(b.id)+1||100));
}
const favorite=(kind,id)=>settings.favorites.includes(kind+':'+id);
function star(kind,d) {
    const key=kind+':'+d.id;
    const b=glyph('star','Favorite '+d.name,()=>{
        if (favorite(kind,d.id)) settings.favorites=settings.favorites.filter(v=>v!==key);
        else settings.favorites.push(key);
        save();
        for (const n of document.querySelectorAll('[data-star]')) if(n.dataset.star===key) {
            n.classList.toggle('active',favorite(kind,d.id));
            n.setAttribute('aria-pressed',String(favorite(kind,d.id)));
        }
        if (state[kind].group==='Favorites') render();
    },'star'+(favorite(kind,d.id)?' active':''));
    b.dataset.star=key;b.setAttribute('aria-pressed',String(favorite(kind,d.id)));
    return b;
}
function navigate(view,opts={}) {
    if (modal.open) modal.close();
    if (opts.id && state[view]) Object.assign(state[view],{selected:opts.id,term:opts.id,group:'All',extra:{},page:0});
    lastOptions=opts;
    if (location.hash!=='#'+view) history.pushState(null,'','#'+view);
    render();window.scrollTo(0,0);
}
function heading(title,count,action) {
    return box('page-heading',el('h1',{},title),count!=null&&el('span',{class:'count'},count),action);
}
function filters(kind,update) {
    const extra=state[kind].extra, list=data[kind];
    const columns={rarity:['Rarity',d=>[d.rarity]]};
    if (kind==='pals') Object.assign(columns,{
        element:['Element',d=>d.elements],work:['Work suitability',d=>Object.keys(d.work||{})],
        partner:['Partner ability',d=>[d.partner]],skill:['Combat skill',d=>d.skills],
    });
    const controls=Object.entries(columns).map(([key,[label,values]])=>{
        const set=[...new Set(list.flatMap(values).filter(v=>v!=null))].sort((a,b)=>String(a).localeCompare(String(b),undefined,{numeric:true}));
        return stack(el('strong',{},label),select(label,[['','Any'],...set.map(v=>[v,v])],extra[key]||'',v=>extra[key]=v));
    });
    dialog('Filters',stack(controls,row(
        button('Clear',()=>{state[kind].extra={};modal.close();update();}),
        button('Show results',()=>{modal.close();update();},'search','primary grow'))));
}
function catalog(kind) {
    const items=kind==='items', s=state[kind];
    const kit=button(items?'Kit · '+settings.cart.length:'Presets',items?showKit:presets,'kit');
    const title=heading(items?'Item catalog':'Paldeck',data[kind].length.toLocaleString('en-US'),kit);
    const search=el('input',{type:'search',value:s.term,placeholder:items?'Search items or IDs':'Search Pals or IDs',
        'aria-label':'Search catalog',autocomplete:'off',oninput:e=>{s.term=e.target.value;update();}});
    const sort=select('Sort',[['featured','Featured'],['name','Name A–Z'],['rarity','Rarity ↓'],['id','ID A–Z']],
        s.sort,v=>{s.sort=v;update();});
    const filter=glyph('settings','Filters',()=>filters(kind,update));
    const tabs=box('tabs');
    tabs.addEventListener('wheel',e=>{
        if (!e.deltaY || e.deltaX || e.ctrlKey) return;
        const initial=tabs.scrollLeft;
        tabs.scrollLeft+=e.deltaY;
        if (tabs.scrollLeft!==initial) e.preventDefault();
    },{passive:false});
    const grid=box('tiles'), pager=box('pager'), details=box('panel details');
    const groups=['All','Favorites',...(items?['Recent']:[]),...new Set(data[kind].map(d=>items?d.category:d.variant))];
    for (const group of groups) {
        const b=el('button',{class:'tab',onclick:()=>{s.group=group;update();}},
            group==='Favorites'?icon('star'):group==='Recent'?icon('clock'):null,
            group[0].toUpperCase()+group.slice(1));
        b.dataset.group=group;
        tabs.append(b);
    }
    const note=el('small',{class:'muted'},items?
        'Reference only · item data build 24575825 · target 27199143':
        'Reference only · target build 27199143 · source builds unconfirmed');
    const body=stack(grid,pager);
    main.replaceChildren(title,box('toolbar',el('label',{class:'search'},icon('search'),search,el('kbd',{},'/')),sort,filter),
        tabs,box('catalog',body,details));
    title.after(note);
    note.className='catalog-note';
    function update() { s.page=0;draw(); }
    function draw() {
        const q=s.term.toLowerCase().trim(), x=s.extra;
        const recent=new Set(server.actions.filter(a=>a.command==='give'&&a.status==='reply').map(a=>a.args[0]));
        const rows=data[kind].filter(d=>{
            if (!([d.id,d.name,d.number,d.partner].some(v=>v!=null&&String(v).toLowerCase().includes(q)))) return false;
            if (x.rarity&&String(d.rarity)!==x.rarity||x.element&&!d.elements?.includes(x.element)||
                x.work&&!d.work?.[x.work]||x.partner&&d.partner!==x.partner||x.skill&&!d.skills?.includes(x.skill)) return false;
            if (s.group==='Favorites') return favorite(kind,d.id);
            if (s.group==='Recent') return recent.has(d.id);
            return s.group==='All'||s.group===(items?d.category:d.variant);
        });
        if (s.sort!=='featured') rows.sort((a,b)=>s.sort==='rarity'?b.rarity-a.rarity:a[s.sort].localeCompare(b[s.sort]));
        for (const b of tabs.children) {
            b.classList.toggle('current',b.dataset.group===s.group);
            b.setAttribute('aria-pressed',String(b.dataset.group===s.group));
        }
        title.querySelector('.count').textContent=rows.length.toLocaleString('en-US');
        filter.classList.toggle('on',Object.values(x).some(Boolean));
        const per=36, pages=Math.ceil(rows.length/per);
        s.page=Math.min(s.page,Math.max(0,pages-1));
        const chunk=rows.slice(s.page*per,(s.page+1)*per);
        if (!chunk.some(d=>d.id===s.selected)) s.selected=chunk[0]?.id;
        function show(d,mobile) {
            s.selected=d.id;
            for (const child of grid.children) child.classList.toggle('selected',child.dataset.id===d.id);
            const content=detail(kind,d,()=>kit.textContent='Kit · '+settings.cart.length);
            if (mobile&&matchMedia('(max-width:870px)').matches) dialog(items?'Item details':'Pal details',content);
            else details.replaceChildren(content);
            lock();
        }
        grid.replaceChildren(...chunk.map(d=>{
            const tile=box('tile',el('button',{class:'tile-open',onclick:()=>show(d,true),title:d.name+' · '+d.id},
                art(kind,d),el('strong',{},d.name),el('small',{},items?d.category:[d.number&&'#'+d.number,d.variant].filter(Boolean).join(' · '))),star(kind,d));
            tile.dataset.id=d.id;
            return tile;
        }));
        if (chunk.length) show(index[kind].get(s.selected),false);
        else {
            details.replaceChildren();
            grid.append(box('empty',s.group==='Recent'?'No recent dashboard grant replies.':s.group==='Favorites'?'Star an entry to save it here.':'No matching entries.'));
        }
        details.hidden=!chunk.length;
        pager.replaceChildren();
        if (pages>1) {
            const prev=glyph('back','Previous page',()=>move(-1)), next=glyph('next','Next page',()=>move(1));
            prev.disabled=!s.page;next.disabled=s.page>=pages-1;
            pager.append(prev,'Page '+(s.page+1)+' of '+pages,next);
        }
        function move(delta){s.page+=delta;draw();window.scrollTo(0,0);}
    }
    draw();
    const active=tabs.querySelector('.current');
    tabs.scrollLeft=Math.max(0,active.offsetLeft-tabs.offsetLeft-40);
}

function describe(fields) {
    return Object.entries(fields||{}).filter(([,v])=>v!=null).map(([k,v])=>k+' '+v).join(' · ');
}
function detail(kind,d,changed) {
    const items=kind==='items', s=state[kind], max=items?9999:100;
    const info=items?[
        d.description,describe({Rarity:d.rarity,Stack:d.stack}),describe(d.properties),
    ]:[
        describe({Paldeck:d.number,Rarity:d.rarity}),d.elements?.join(' · '),
        d.partner&&'Partner · '+d.partner,describe(d.stats),describe(d.work),
        d.skills?.length?'Skills · '+d.skills.map(id=>data.active.find(a=>a.id===id)?.name||id).join(', '):'',
    ];
    const more=el('details',{},el('summary',{},items?'Item properties':'Stats, work & skills'),
        ...info.filter(Boolean).map(v=>text(v)));
    const input=el('input',{type:'number','aria-label':items?'Quantity':'Level',min:1,max,value:s.quantity,inputmode:'numeric'});
    const picks=box('picks');
    const actions=box('action');
    let cmd=items?'give':'pal.spawn';
    const tabs=box('picks');
    function mode(id,label) {
        const b=button(label,()=>{cmd=id;refresh();});
        b.dataset.cmd=id;
        tabs.append(b);
    }
    if (!items) { mode('pal.spawn','Spawn wild');mode('pal.give','Grant owned'); }
    function adjust(n) {
        input.value=Math.max(1,Math.min(max,n));
        refresh();
    }
    for (const n of (items?[1,10,100,1000]:[1,10,50,100])) picks.append(button(String(n),()=>adjust(n)));
    input.addEventListener('input',refresh);
    const stepper=box('stepper',glyph('minus','Decrease',()=>adjust(+input.value-1)),input,
        glyph('plus','Increase',()=>adjust(+input.value+1)));
    function refresh() {
        for (const b of picks.children) b.setAttribute('aria-pressed',String(b.textContent===input.value));
        for (const b of tabs.children) b.setAttribute('aria-pressed',String(b.dataset.cmd===cmd));
        const qty=input.value;
        if (!/^[1-9]\d*$/.test(qty)||+qty>max) {
            actions.replaceChildren(text('Enter a whole number from 1 to '+max+'.'));return;
        }
        s.quantity=+qty;
        const command=['!'+cmd,mention(),d.id,qty].join(' ');
        const own=cmd==='pal.give';
        const blocked=own&&/^(boss_|gym_|raid_|predator_|summon_|police_|quest_|yakushimaboss)|_quest_|_oilrig$|_tower$/i.test(d.id);
        const copyBtn=el('button',{class:'snippet',title:'Copy command',onclick:()=>copy(command)},command,icon('copy'));
        const label=items?'Grant item':own?'Request capture':'Spawn wild Pal';
        const issue=live(label,cmd,()=>send(cmd,[d.id,qty]),'primary');
        actions.replaceChildren(...[
            own&&text('Experimental capture. Leave a free, unlocked Palbox slot. A failed request can leave a wild Pal.'),
            blocked?text('Capture unavailable for this special actor.'):server.online?issue:
                button('Copy command',()=>copy(command),'copy','primary'),
            !blocked&&copyBtn,
            items?row(button('Add to kit',()=>{
                const prev=settings.cart.find(v=>v.id===d.id);
                if (prev) prev.count=qty;
                else settings.cart.push({id:d.id,count:qty});
                save();changed();toast('Kit updated · '+d.name+' × '+qty);
            },'plus','grow'),live('Count','count',()=>send('count',[d.id]))):
                button('Save preset',()=>savePreset(d,cmd,qty),'plus'),
            !server.online&&el('small',{},'Offline · Direct actions require the private trial.'),
        ].filter(Boolean));
        lock();
    }
    refresh();
    return stack(box('hero',art(kind,d),star(kind,d),tag(items?d.category:d.variant)),
        box('detail-name',el('h2',{},d.name),el('button',{class:'link mono',title:'Copy ID',onclick:()=>copy(d.id)},d.id,icon('copy'))),
        more,box('rule'),!items&&tabs,row(el('strong',{},items?'Quantity':'Level'),spacer(),el('small',{},'1 – '+max.toLocaleString('en-US'))),
        stepper,picks,actions);
}
function savePreset(d,cmd,level) {
    const field=el('input',{placeholder:'Preset name',maxlength:50,'aria-label':'Preset name',value:d.name+' · Lv. '+level});
    dialog('Save Pal preset',stack(field,text('Stores species, level and operation on this device.'),
        button('Save',()=>{if (!field.value.trim()) return;
            settings.presets.push({name:field.value.trim(),id:d.id,level,cmd});save();presets();
        },'plus','primary')));
}
function presets() {
    const list=settings.presets.map((preset,i)=>row(
        button(preset.name,()=>{
            state.pals.quantity=+preset.level;
            navigate('pals',{id:preset.id});
            const card=main.querySelector('.tile.selected .tile-open');
            if (card) card.click();
            (modal.open?modal:main).querySelector('[data-cmd="'+preset.cmd+'"]')?.click();
        },'pals','grow'),
        glyph('close','Delete preset',()=>{if (confirm('Delete this local preset?')) {settings.presets.splice(i,1);save();presets();}})));
    dialog('Pal presets',stack(...list,!list.length&&text('Open a species to save a level and spawn mode.'),
        el('h3',{},'Attribute plans'),text('Planning only. Review each change in owner chat after checking the individual Pal ID. No automatic edits.'),
        ...[
            ['Perfect worker','Work speed rank 10 · Artisan','pal.work',{work:'speed',speed:'10'}],
            ['Combat Pal','Shot IV 100','pal.edit',{field:'shot',value:'100'}],
            ['Fast mount','Swift passive','pal.passive',{passive:'MoveSpeed_up_3'}],
            ['Ranch worker','Farming suitability','pal.work',{work:'skill',skill:'ranch'}],
            ['Maximum IVs','HP, melee, shot and defense · one field at a time','pal.edit',{field:'hp',value:'100'}],
        ].map(([label,desc,command,prefill])=>stack(button(label,()=>navigate('docs',{command,prefill}),'docs'),text(desc)))));
}
function showKit() {
    const rows=settings.cart.map((entry,i)=>{
        const d=index.items.get(entry.id);
        return box('entry',art('items',d),box('grow',d.name),el('strong',{},'× '+entry.count),
            glyph('close','Remove '+d.name,()=>{settings.cart.splice(i,1);save();showKit();render();}));
    });
    const field=el('input',{placeholder:'Name this kit',maxlength:50,'aria-label':'Kit name'});
    function loadKit(items) {
        if (settings.cart.length&&!confirm('Replace the items in the current kit?')) return;
        settings.cart=items.map(i=>({...i}));save();showKit();render();
    }
    dialog('Item kit',stack(...rows,!rows.length&&text('Select an item and add a quantity to your kit.'),
        rows.length>0&&stack(
            text('For '+name()+'. Grants run one at a time. Earlier grants remain if a later one fails.'),
            live('Grant kit','give',()=>send('give',[],null,settings.cart.map(e=>[e.id,e.count])),'primary'),
            button('Copy commands',()=>copy(settings.cart.map(e=>['!give',mention(),e.id,e.count].join(' ')).join('\n')),'copy'),
            row(field,button('Save',()=>{
                if (!field.value.trim()) return toast('Choose a kit name.');
                settings.kits.push({name:field.value.trim(),items:settings.cart.map(v=>({...v}))});save();showKit();
            },'plus'))),
        el('h3',{},'Saved kits'),
        button('Breeding supplies',()=>loadKit([{id:'Cake',count:'10'},{id:'Honey',count:'50'},{id:'Milk',count:'50'}]),'kit'),
        ...settings.kits.map((k,i)=>row(button(k.name,()=>loadKit(k.items),'kit','grow'),
            glyph('close','Delete kit',()=>{if(confirm('Delete this saved kit?')) {settings.kits.splice(i,1);save();showKit();}})))));
    lock();
}
function overview() {
    const s=server, metrics=[
        ['Connected',s.online?s.players.length+' players':'Offline'],
        ['CPU usage',Number.isFinite(s.cpu)?s.cpu.toFixed(1)+'%':'—'],
        ['Memory',Number.isFinite(s.memory)?(s.memory/1073741824).toFixed(2)+' GiB':'—'],
        ['Module uptime',Number.isFinite(s.uptime)?Math.floor(s.uptime/3600)+'h '+Math.floor(s.uptime%3600/60)+'m':'—'],
    ];
    const favorites=settings.favorites.map(key=>{
        const [kind,id]=key.split(':'), d=index[kind]?.get(id);
        if (!d) return null;
        return box('entry',art(kind,d),box('grow',d.name),glyph('next','Open '+d.name,()=>navigate(kind,{id})));
    });
    main.replaceChildren(heading('Overview',null,button('Refresh',async()=>{await sync();render();},'refresh')),
        stack(box('metrics',metrics.map(([k,v])=>box('panel',el('span',{class:'eyebrow'},k),el('strong',{class:'stat'},v)))),
        box('columns',panel('Trial status',...['version','ue4ss','palladium','paltools'].map((key,i)=>
            row(['Palworld','UE4SS','Palladium','PalTools'][i],spacer(),tag(s[key]||'Unknown'))),row('Last backup',spacer(),tag('Host only')),
            text('Game limits · 8 GiB memory, 4 GiB reservation, 3 CPUs.')),
            panel('Quick actions',button('Browse items',()=>navigate('items'),'items'),button('Manage Pals',()=>navigate('pals'),'pals'),
                button('Grant XP',()=>navigate('players'),'players'),button('Build a command',()=>navigate('docs'),'docs'))),
        box('columns',panel('Favorites',...favorites,!favorites.length&&text('Star items and Pals to see them here.')),
            panel('Dashboard activity',s.result&&text(s.result.message),!s.actions.length&&text('No dashboard history available.'),
                s.actions.map(a=>box('entry',box('grow',el('strong',{},a.command+' '+a.args.join(' ')),
                    text(new Date(a.timestamp*1000).toLocaleString()+' · '+a.target.slice(-8))),tag(a.status))))),
        panel('Compatibility',text('BUNYX-01 confirmed GH1 and Palladium 4.27.6 with Xbox gameplay, item grants, wild spawns and XP. All PalTools operations are experimental. A server reply does not prove a saved change.'))));
}
function quantityAction(cmd,label,max,initial) {
    const amount=el('input',{class:'grow',type:'number',min:1,max,value:initial,'aria-label':label,inputmode:'numeric'});
    return row(amount,live(label,cmd,()=>{
        if (!/^[1-9]\d*$/.test(amount.value)||+amount.value>max) return toast('Enter 1–'+max+'.');
        if (cmd==='xp' && Math.fround(+amount.value)!==+amount.value)
            return toast('The engine cannot represent this XP amount exactly. Split the grant.');
        send(cmd,[amount.value]);
    }));
}
function listAction(cmd,label,reply) {
    const page=el('input',{class:'grow',type:'number',min:1,max:999,value:1,'aria-label':'Page',inputmode:'numeric'});
    return row(page,live(label,cmd,()=>{
        if (!/^[1-9]\d{0,2}$/.test(page.value)) return toast('Page must be 1–999.');
        send(cmd,[page.value],reply);
    }));
}
function players() {
    const roster=server.players.map(p=>button(p.name+' · '+p.id.slice(-8),()=>{
        chosen=p.id===server.ownerId?'':p.id;header();render();
    },'user',p.id===target()?'primary':''));
    const owned=stack();
    function show(message) {
        const match=message.match(/^\d+\/\d+ [A-F0-9]{12} (\w+) L(\d+) \[([A-F0-9]{32})\]$/i);
        if (!match) {owned.replaceChildren(text(message));return;}
        const [,species,level,id]=match,d=index.pals.get(species);
        const current=stack();
        owned.replaceChildren(box('entry',d&&art('pals',d),el('strong',{},(d?.name||species)+' · Lv. '+level)),
            el('code',{},id),row(...['Profile','IVs & souls','Condition','Skills'].map((key,i)=>
                live(key,'pal.inspect',()=>send('pal.inspect',[id,String(i+1)],msg=>current.replaceChildren(text(msg)))))),
            current,button('Plan an edit',()=>navigate('docs',{command:'pal.edit',prefill:{id}}),'docs'));
        lock();
    }
    main.replaceChildren(heading('Players',roster.length,button('Refresh',async()=>{await sync();render();},'refresh')),
        box('columns',stack(panel('Connected players',...roster,!roster.length&&text('No connected players reported.')),
            panel('Character · '+name(),quantityAction('xp','Grant XP',2147483647,1000),text('Area effect. Keep other players away.'),
                row(live('Heal','heal',()=>send('heal',[])),live('Bring here','tp',()=>{
                    if (confirm('Bring '+name()+' to you? Check that the landing area is safe.')) send('tp',[]);
                })),row(...['on','off'].map(mode=>live('God '+mode,'god',()=>send('god',[mode])))),
                text('God mode can fail against lethal damage. Switch it off before ending the trial.'))),
            stack(panel('Technology manuals',text('The recipient must consume each book for one point.'),
                quantityAction('tech.points','Regular books',9999,1),quantityAction('tech.ancient','Ancient books',9999,1),
                button('Plan recipe unlock',()=>navigate('docs',{command:'tech.unlock'}),'docs')),
                panel('Loaded owned Pals',text('One Pal per page. Ownership is checked by individual ID. Party, Palbox and base assignments are unavailable.'),
                    listAction('pal.list','Load page',show),owned),
                panel('Inventory',text('Select Count on an item to check its quantity. Full inventory edits and repair are unavailable.'),
                    button('Browse items',()=>navigate('items'),'items')))));
}
function base() {
    const report=text('Waiting for a private snapshot.');
    const display=msg=>report.textContent=msg;
    main.replaceChildren(heading('Bases',null,tag('Experimental','trial')),box('columns',
        panel('World activity',text('Refresh the private snapshot on the host. Reports show observed activity across all bases, not production output.'),
            live('Base status','base.status',()=>send('base.status',[],display)),
            listAction('base.workers','Worker groups',display),report,
            text('Base ownership, automatic healing, structure repair and storage restocking are unavailable.')),
        panel('Industrial shortcuts',button('Breeding kit',showKit,'kit'),button('Work presets',presets,'pals'),
            ...['Farming','Handiwork','Mining','Watering'].map(key=>button(key+' candidates',()=>{
                Object.assign(state.pals,{term:'',group:'normal',extra:{work:key},page:0});navigate('pals');
            },'search')))));
}
function render() {
    const key=location.hash.slice(1);
    section=Object.hasOwn(views,key)?key:'items';
    for (const id of Object.keys(views)) {
        const a=$('nav-'+id);
        if (id===section) a.setAttribute('aria-current','page'); else a.removeAttribute('aria-current');
    }
    if (section==='items'||section==='pals') catalog(section);
    if (section==='overview') overview();
    if (section==='players') players();
    if (section==='base') base();
    if (section==='docs') {
        main.replaceChildren();
        window.PTDocs(main,{data:{...data,players:server.players},target:mention(),copy,el,navigate,...lastOptions});
    }
    lock();
}
window.addEventListener('hashchange',()=>{lastOptions={};render();window.scrollTo(0,0);});
document.addEventListener('keydown',e=>{
    if (e.key==='/'&&!modal.open&&!e.target.closest('input,textarea,select')&&main.querySelector('.search input')) {
        e.preventDefault();main.querySelector('.search input').focus();
    }
});
sync().then(render);
if (!local) setInterval(async()=>{
    if (document.hidden || busy || modal.open) return;
    const before=server;
    await sync();
    if (!busy && (section==='overview'||server.online!==before.online||target()!==(chosen||before.ownerId))) render();
    lock();
},15000);
})();
