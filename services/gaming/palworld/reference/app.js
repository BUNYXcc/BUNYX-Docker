// SPDX-License-Identifier: AGPL-3.0-only
'use strict';
const $ = s => document.querySelector(s);
const data = window.PT_DATA;
const commands = {
    '!give': ['Give item', 'items', 'Quantity', 9999, 1000, 'Grants items to the chosen player. Check inventory space first.'],
    '!pal.spawn': ['Spawn wild Pal', 'pals', 'Level', 100, 50, 'Spawns a wild Pal near the player. It remains unowned.'],
    '!xp': ['Grant XP', null, 'XP amount', 100000, 1000, 'Request XP near the player. Keep others away and check party XP. Stop if prompted to authenticate.'],
    '!help': ['Show help', null, null, 0, 0, 'Lists commands available to the person entering it.'],
    '!pal.give': ['Grant owned Pal', 'pals', 'Level', 100, 50, 'Experimental command. Unavailable pending future development.']
};
const featured = {
    items: ['Wood','Stone','Pal_crystal_S','PalSphere','Money','Berries','CopperOre','Arrow','CopperIngot','Milk','Quartz','Egg','Sulfur','PalSphere_Mega','Coal','PalCrystal_Ex'],
    pals: ['SheepBall','PinkCat','ChickenPal','Penguin','Kitsunebi','Anubis','Garm','MopBaby']
};
const index = new Map();
for (const kind of ['items','pals']) {
    const rank = d => {
        const pos = featured[kind].indexOf(d.id);
        return pos < 0 ? (kind === 'pals' && !d.eligible ? 101 : 100) : pos;
    };
    data[kind].sort((a,b)=>rank(a)-rank(b));
    for (const d of data[kind]) {
        d.kind = kind;
        d.key = kind+'/'+d.id;
        index.set(d.key, d);
    }
}
const selected = {items:data.items[0],pals:data.pals[0]};
const readList = key => {
    try {
        const list = JSON.parse(localStorage.getItem('bunyx.guide.'+key));
        if (Array.isArray(list)) return [...new Set(list.filter(k=>index.has(k)))];
    } catch {}
    return [];
};
const stored = {favorites:readList('favorites'),recent:readList('recent')};
function save(key) {
    try {localStorage.setItem('bunyx.guide.'+key,JSON.stringify(stored[key]));}
    catch {notify('Storage unavailable. Saved for this tab only.');}
}
function remember(d) {
    stored.recent = [d.key,...stored.recent.filter(k=>k!==d.key)].slice(0,24);
    save('recent');
}
const labels = {items:'Items',pals:'Pals',commands:'Commands',favorites:'Favorites',recent:'Recent'};
const icons = {items:'items',pals:'pals',commands:'docs',favorites:'star',recent:'clock'};
const pageSize=24, narrow=matchMedia('(max-width: 880px)');
let view='items', action='!give', target='@me', page=0, query='', category='', element='', work='', sort='', timer;
const amounts=Object.fromEntries(Object.entries(commands).map(([k,v])=>[k,v[4]]));
const btn = (label,fn,cls='',...content)=>el('button',{class:cls,'aria-label':label,title:label,onclick:fn},...content);
const tag = name => el('span',{class:'badge '+(['!pal.give','!xp'].includes(name)?'experimental':'')},name==='!pal.give'?'Unavailable':name==='!xp'?'XP under review':'Xbox verified');
const number = n => n.toLocaleString('en-US');
const keyName = d => d.name || d.id;
const sheet = $('#sheet'), toast = $('#toast');
function notify(message) {
    clearTimeout(timer);
    (sheet.open?sheet:document.body).append(toast);
    toast.textContent=message;
    toast.hidden=false;
    timer=setTimeout(()=>toast.hidden=true,2400);
}
async function copy(value) {
    try {await navigator.clipboard.writeText(value);notify('Copied to clipboard');}
    catch {
        const field=$('#manual textarea');
        field.value=value;
        $('#manual').showModal();
        field.select();
    }
}
$('#manual button').onclick=()=>$('#manual').close();
function dropdown(label,values,current,change) {
    const menu=el('select',{'aria-label':label,onchange:e=>change(e.target.value)},
        values.map(([v,t])=>el('option',{value:v},t)));
    menu.value=current;
    return menu;
}
function choose(d,cmd) {
    if (d) {
        selected[d.kind]=d;
        remember(d);
        action=cmd || (d.kind==='items'?'!give':'!pal.spawn');
    } else action=cmd;
    draw();
    build(true);
}
function star(d) {
    const on=stored.favorites.includes(d.key);
    const label=(on?'Remove from favorites':'Add to favorites')+' · '+keyName(d);
    const button=btn(label,()=>{
        stored.favorites=on?stored.favorites.filter(k=>k!==d.key):[d.key,...stored.favorites];
        save('favorites');
        draw();build();
    },'star',icon('star'));
    button.setAttribute('aria-pressed',on);
    return button;
}
function card(d) {
    const active=selected[commands[action][1]]===d;
    return box('card'+(active?' active':''),
        btn(keyName(d)+' · '+d.id,()=>choose(d),'entry',art(d.kind,d),
            el('strong',{},keyName(d))),
        btn('Copy ID '+d.id,()=>{remember(d);copy(d.id);},'quick',el('code',{},d.id),icon('copy')),
        star(d));
}
const examples = {
    '!give': ['@player itemID quantity', '!give @me Wood 1000'],
    '!pal.spawn': ['@player speciesID level', '!pal.spawn @me SheepBall 50'],
    '!xp': ['@player amount', '!xp @me 1000'],
    '!help': ['', '!help']
};
function commandCard(cmd) {
    const [name,kind,,,,hint]=commands[cmd];
    const example=examples[cmd];
    const card=btn(name,()=>choose(kind?selected[kind]:null,cmd),'reference'+(cmd===action?' active':''),
        box('line',el('code',{},cmd),tag(cmd)),el('strong',{},name),el('p',{},hint));
    if (example) {
        const [args,line]=example;
        if(args) card.append(el('code',{class:'syntax'},cmd+' '+args));
        card.append(el('code',{class:'example'},line));
    } else card.disabled=true;
    return card;
}
function build(open=false) {
    const panel=$('#builder');
    if (!narrow.matches && sheet.open) sheet.close();
    if (narrow.matches && open && !sheet.open) sheet.showModal();
    const dest=narrow.matches?sheet:panel;
    const [name,kind,label,max,,hint]=commands[action];
    const d=selected[kind];
    const mode=dropdown('Command',Object.entries(commands).filter(([cmd])=>examples[cmd]).map(([cmd,[title]])=>[cmd,title+'   '+cmd]),action,cmd=>{
        action=cmd;draw();build();
    });
    const heading=box('line',box('title',icon('docs'),'Command generator'),
        narrow.matches?btn('Close',()=>sheet.close(),'close',icon('close')):null);
    const fields=box('fields');
    const recipient=el('input',{'aria-label':'Recipient',value:target,spellcheck:'false',autocomplete:'off',maxlength:48});
    const quantity=el('input',{type:'number',inputmode:'numeric',min:1,max,value:amounts[action]});
    if (label) fields.append(el('label',{},'Recipient',recipient),el('label',{},label,quantity));
    const output=el('code',{}), error=el('p',{class:'error',role:'status'});
    const copyBtn=btn('Copy command',()=>{
        if (d) remember(d);
        copy(output.textContent);
    },'primary',icon('copy'),'Copy command');
    const generate=()=>{
        let reason='';
        if (label && !/^@[^@\s=\[\]\x00-\x1f]+$/u.test(target)) reason='Use @me or a single online @Name.';
        else if (label && (!/^[1-9]\d*$/.test(quantity.value) || Number(quantity.value)>max))
            reason='Enter a whole number from 1 to '+number(max)+'.';
        output.textContent=reason?'':label?[action,target,d?.id,quantity.value].filter(Boolean).join(' '):action;
        error.textContent=reason;
        copyBtn.disabled=!!reason;
    };
    recipient.oninput=()=>{target=recipient.value;generate();};
    quantity.oninput=()=>{amounts[action]=quantity.value;generate();};
    generate();
    const parts=[heading,box('line',el('small',{},'COMMAND'),tag(action)),mode];
    if (d) {
        const details=box('selection',art(kind,d),box('identity',el('strong',{},keyName(d)),
            btn('Copy ID '+d.id,()=>copy(d.id),'id',el('code',{},d.id),icon('copy'))));
        parts.push(details);
        if (kind==='pals') {
            parts.push(box('traits', ...d.elements.map(t=>el('span',{},t)), el('span',{},d.variant),
                ...Object.entries(d.work).map(([k,v])=>el('span',{},k+' '+v))));
        } else parts.push(box('traits',el('span',{},d.category),d.stack?el('span',{},'Stack '+number(d.stack)):null));
        if (view!==kind) parts.push(btn('Browse '+kind,()=>navigate(kind,true),'browse','Browse '+kind,icon('arrow')));
    }
    parts.push(fields,box('output',output,error),copyBtn,el('p',{class:'hint'},hint),
        el('p',{class:'tip'},'Paste into game chat. Wait at least two seconds between commands.'));
    dest.replaceChildren(...parts);
    panel.hidden=narrow.matches;
}
narrow.onchange=()=>build();
function draw() {
    const grid=$('#cards'), meta=$('#meta'), pages=$('#pages');
    pages.replaceChildren();
    grid.classList.toggle('referenceList',view==='commands');
    if (view==='commands') {
        grid.replaceChildren(...Object.keys(commands).map(commandCard));
        meta.textContent='Xbox verified marks commands tested on BUNYX-01. Individual IDs may vary by build.';
        return;
    }
    const all=stored[view]?stored[view].map(k=>index.get(k)):data[view];
    const q=query.toLowerCase().trim();
    const rows=all.filter(d=>(!category || [d.category,d.variant,d.kind].includes(category))
        && (!element || d.elements.includes(element))
        && (!work || d.work?.[work]>0)
        && (!q || [keyName(d),d.id].some(v=>v.toLowerCase().includes(q))));
    if (sort) rows.sort((a,b)=>sort==='name'?keyName(a).localeCompare(keyName(b),'en'):a.id.localeCompare(b.id,'en'));
    else if (q) {
        const score=d=>Math.min(...[d.id,keyName(d)].map(n=>n.toLowerCase()===q?0:n.toLowerCase().startsWith(q)?1:2));
        rows.sort((a,b)=>score(a)-score(b));
    }
    const count=Math.ceil(rows.length/pageSize);
    page=Math.max(0,Math.min(page,count-1));
    meta.replaceChildren(el('span',{},number(rows.length)+' results'),
        dropdown('Sort order',[['',stored[view]?'Latest first':q?'Relevance':'Featured'],['name','Name A–Z'],['id','ID A–Z']],sort,v=>{sort=v;page=0;draw();}));
    grid.replaceChildren(...rows.slice(page*pageSize,(page+1)*pageSize).map(card));
    if (!rows.length) grid.append(box('empty',!all.length?(view==='recent'?'Select an item or Pal to see it here.':'Star an item or Pal to save it here.'):'No matches. Try another name or clear filters.',
        btn('Reset',()=>navigate(all.length?view:'items'),'browse',all.length?'Clear filters':'Browse items')));
    function move(delta) {page+=delta;draw();$('#filters').scrollIntoView();}
    if (count>1) pages.append(btn('Previous',()=>move(-1),'',icon('back')),'Page '+(page+1)+' of '+count,
        btn('Next',()=>move(1),'',icon('next')));
    if (count>1) {
        pages.firstChild.disabled=page===0;
        pages.lastChild.disabled=page===count-1;
    }
}
function navigate(next,keep=false) {
    if (sheet.open) sheet.close();
    view=next;
    query=category=element=work=sort='';
    page=0;
    if (!keep) action=next==='pals'?'!pal.spawn':next==='commands'?'!help':'!give';
    document.querySelectorAll('[data-view]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.view===view)));
    $('h1').textContent=({items:'Item catalogue',pals:'Pal catalogue',commands:'Command reference'})[view]||labels[view];
    $('#summary').textContent=({items:'Browse items and build chat commands.',pals:'Filter by element and work suitability.',
        commands:'Use @me for yourself or @Name for another player.',favorites:'Starred items and Pals saved in this browser.',recent:'Your last 24 selections on this device.'})[view];
    const filters=$('#filters');
    filters.replaceChildren();
    if (view!=='commands') {
        const search=el('input',{type:'search',placeholder:'Search by name or ID…','aria-label':'Search by name or ID',
            oninput:e=>{query=e.target.value;page=0;draw();}});
        filters.append(box('search',icon('search'),search));
        const options=(label,values)=>[['',label],...[...new Set(values)].sort().map(v=>[v,v[0].toUpperCase()+v.slice(1)])];
        filters.append(dropdown(view==='items'?'Category':'Type',options(view==='items'?'All categories':view==='pals'?'All variants':'All types',
            view==='items'?data.items.map(d=>d.category):view==='pals'?data.pals.map(d=>d.variant):['items','pals']),
            '',v=>{category=v;page=0;draw();}));
        if(view==='pals') filters.append(
            dropdown('Element',options('All elements',data.pals.flatMap(d=>d.elements)),
                '',v=>{element=v;page=0;draw();}),
            dropdown('Work suitability',options('All work skills',data.pals.flatMap(d=>Object.keys(d.work))),
            '',v=>{work=v;page=0;draw();}));
    }
    draw();build();window.scrollTo(0,0);
}
for(const [key,name] of Object.entries(labels)){
    const b=btn(name,()=>navigate(key),'',icon(icons[key]),el('span',{},name));
    b.dataset.view=key;
    $(stored[key]?'#library':'nav').append(b);
}
navigate('items');
