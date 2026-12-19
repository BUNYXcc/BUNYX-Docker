// SPDX-License-Identifier: AGPL-3.0-only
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
    return card;
}
