// SPDX-License-Identifier: AGPL-3.0-only
// This view reads bundled metadata and formats chat text. It has no network dependency.
window.PTDocs = function (container, { data, target, copy, el, command, prefill = {} }) {
  const aliases = { give: 'g', 'pal.give': 'pg', 'pal.spawn': 'ps' };
  const searchAliases = { item: 'si', pal: 'sp', passive: 'ss' };
  const xbox = new Set(['give', 'xp', 'pal.spawn']);
  const descriptions = [];
  function add(group, key, syntax, example, note, fields, targeted = true) {
    descriptions.push({ group, key, syntax, example, note, fields, targeted });
  }
  add('Items', 'give', 'item count', 'Wood 1000',
    'Grant 1–9999 items. Verify inventory space and delivery before repeating.', ['item','count']);
  add('Items', 'count', 'item', 'Wood',
    'Request the current inventory count for one item. Inventory changes can affect this result.', ['item']);
  add('Pals', 'pal.spawn', 'species level', 'SheepBall 50',
    'Spawn a wild Pal nearby at level 1–100. This does not transfer ownership.', ['species','level']);
  add('Pals', 'pal.give', 'species level', 'SheepBall 5',
    'Attempt capture at level 1–100. Leave free storage and party space. Check both, as failure can leave a wild Pal.', ['species','level']);
  add('Pals', 'pal.list', '[page]', '1',
    'Summon the owned Pal first. Browse loaded Pals for a unique instance ID, one per page (1–999).', ['page']);
  add('Pals', 'pal.inspect', 'id [page]', 'ABCDEF123456 1',
    'Read a loaded owned Pal before editing. Page 1 shows identity, XP, gender and rank. 2 shows IVs and souls, 3 live stats and 4 passive and equipped active skills.', ['id','page']);
  add('Pals', 'pal.heal', 'id', 'ABCDEF123456',
    'Request full health for a loaded owned Pal.', ['id']);
  add('Pals', 'pal.edit', 'id field value', 'ABCDEF123456 hp 90',
    'Set level (1–100) or soulattack / souldefense (0–10) or a single IV (hp, melee, shot or defense, 0–100). Level edits do not reconcile XP or moves.', ['id','field','value']);
  add('Pals', 'pal.passive', 'id add|remove skill', 'ABCDEF123456 add CraftSpeed_up2',
    'Use an implant-backed passive. Four slots maximum. Lucky and duplicates are excluded.', ['id','action','passive']);
  add('Pals', 'pal.condense', 'id stars', 'ABCDEF123456 2',
    'Assign 0–4 stars. Existing progress stays unchanged. Verify partner skill and future condensation.', ['id','stars']);
  add('Pals', 'pal.work', 'id speed rank | id skill name', 'ABCDEF123456 skill craft',
    'Set work speed enhancement rank (0–10) or apply one bonus rank to an existing uncapped suitability without a prior bonus.', ['id','work','workValue']);
  add('Pals', 'pal.sanity', 'id', 'ABCDEF123456',
    'Restore observed maximum sanity up to 100.', ['id']);
  add('Pals', 'pal.feed', 'id', 'ABCDEF123456',
    'Refill hunger to the observed maximum.', ['id']);
  add('Player', 'xp', 'amount', '1000',
    'Use positive, exactly float-representable signed 32-bit XP. Keep other players away. The engine awards by radius. Check party XP too.', ['xp']);
  add('Player', 'heal', '', '',
    'Request full health, hunger and shield where available.', []);
  add('Player', 'god', 'on|off', 'on',
    'Boost defense and refill health and hunger. Lethal hits can still kill. Switch off before disabling the module.', ['toggle']);
  add('Player', 'tp', '', '',
    'Bring another online player to you. Stand on clear, flat ground.', []);
  add('Technology', 'tech.points', 'count', '2',
    'Grant 1–9999 Advanced Technical Manuals. Consume each in inventory for one regular point.', ['count']);
  add('Technology', 'tech.ancient', 'count', '1',
    'Grant 1–9999 Ancient Technical Manuals. Consume each in inventory for one ancient point.', ['count']);
  add('Technology', 'tech.unlock', 'recipeID spend', 'HandTorch spend',
    'Spends the recipient’s points. Select the exact server recipe row, 1–64 letters, digits or underscores. Normal prerequisites and point costs apply.', ['recipe']);
  add('World', 'time', 'hour', '14',
    'Request a world clock change for everyone. Use a whole hour from 0 to 23.', ['hour'], false);
  add('Base', 'base.status', '', '',
    'View world-wide observations from a private snapshot less than five minutes old. This cannot measure production.', [], false);
  add('Base', 'base.workers', '[page]', '1',
    'Read anonymous worker activity from the same snapshot. Page 1–999. No per-base or skill data.', ['page'], false);
  add('Discovery', 'search', 'item|pal|passive|active query [#page]', 'pal lamball',
    'Find names and IDs using 2–64 bytes. Three matches per page. Shortcuts are !si item search, !sp Pal search and !ss passive search.', ['kind','query','page'], false);
  add('Discovery', 'help', '[topic] [page]', 'pal',
    'List enabled commands, browse a topic or request syntax for one command.', ['topic','page'], false);

  const label = (text, field) => el('label', {class:'ref-field'}, text, field);
  const input = (attrs = {}) => el('input', {type:'text', autocomplete:'off', ...attrs});
  function select(values, selected) {
    const control = el('select', {}, values.map(v => el('option', {value:v}, v)));
    if (values.includes(selected)) control.value = selected;
    return control;
  }
  const section = el('div', {class:'ref-section'});
  const filter = input({type:'search', placeholder:'Command, action or alias'});
  const category = select(['All', ...new Set(descriptions.map(row => row.group))]);
  const list = el('div', {class:'ref-list'});
  const builder = el('div', {class:'panel stack ref-builder'});
  let shortMode = false;
  const selected = descriptions.find(row => row.key === command) || descriptions[0];
  let current = selected;
  const recipient = target || '@me';
  function renderList() {
    const query = filter.value.toLowerCase().trim().replace(/^!/, '');
    const rows = descriptions.filter(row => {
      const keywords = [row.key, aliases[row.key], row.group, row.syntax, row.note, row.example];
      return (category.value === 'All' || row.group === category.value) && keywords.join(' ').toLowerCase().includes(query);
    });
    list.replaceChildren(...rows.map(row => el('button', {
      type:'button', class:'ref-choice', 'aria-pressed':String(row === current),
      onclick(event) {
        current = row;
        for (const option of list.querySelectorAll('button'))
          option.setAttribute('aria-pressed', String(option === event.currentTarget));
        build();
      },
    }, el('strong', {}, '!' + row.key), el('span', {class:'muted'}, row.group))));
    if (!rows.length) list.append(el('p', {class:'muted'}, 'No match. Try another category or keyword.'));
  }
  filter.addEventListener('input', renderList);
  category.addEventListener('change', renderList);

  const itemIds = new Set(data.items.map(x => x.id));
  const passives = data.passives.filter(row => row.id !== 'Rare' && itemIds.has('PalPassiveSkillChange_' + row.id));
  const playerOptions = ['@me', ...(data.players || []).map(row =>
    '@' + (/[\s@!]/.test(row.name) ? row.id : row.name))];
  const bytes = str => new TextEncoder().encode(str).length;
  function build() {
    const {key, fields, syntax, note, example, targeted} = current;
    const compact = input({type:'checkbox'});
    compact.checked = shortMode;
    const spend = key === 'tech.unlock';
    const bring = key === 'tp';
    const preset = selected === current ? prefill : {};
    const exampleTarget = targeted ? (bring ? ' @Name' : ' @me') : '';
    const usage = targeted ? (bring ? ' @Name' : ' [@player]') : '';
    const controls = el('div', {class:'ref-fields'});
    const output = el('output', {class:'ref-output', 'aria-live':'polite'});
    const button = el('button', {type:'button', class:'btn primary', onclick:() => copy(output.textContent)}, 'Copy command');
    const values = new Map();
    const controlsByName = {};
    function field(name, title, control, read = () => control.value) {
      controlsByName[name] = control;
      controls.append(label(title, control));
      values.set(name, read);
    }
    function pick(name, title, choices, initial) {
      field(name, title, select(choices, preset[name] ?? initial));
    }
    function number(name, title, min, max, initial) {
      const control = input({type:'number', min, max, step:1, inputmode:'numeric', value:preset[name] ?? initial});
      field(name, title, control, () => {
        const raw = control.value;
        if (!/^(0|[1-9]\d*)$/.test(raw) || +raw < +control.min || +raw > +control.max)
          throw new Error(title + ' must be a whole number from ' + control.min + ' to ' + control.max + '.');
        if (name === 'xp' && Math.fround(+raw) !== +raw)
          throw new Error('XP loses precision. Split it into smaller grants.');
        return raw;
      });
    }
    function suggest(name, title, rows, initial) {
      const id = 'ref-' + name;
      const control = input({list:id, value:preset[name] ?? initial, placeholder:'Name or ID'});
      const byId = new Set(rows.map(x => x.id));
      controls.append(el('datalist', {id}, rows.map(row => el('option', {value:row.id}, row.name))));
      field(name, title, control, () => {
        const raw = control.value.trim();
        if (byId.has(raw)) return raw;
        const query = raw.toLowerCase();
        const exact = rows.find(x => x.id.toLowerCase() === query);
        if (exact) return exact.id;
        const matches = rows.filter(x => !/^quest_/i.test(x.id) && x.name.toLowerCase() === query);
        if (!raw || matches.length !== 1) throw new Error('Choose one matching ' + title.toLowerCase() + ' by ID.');
        return matches[0].id;
      });
    }
    if (targeted) {
      const who = input({list:'ref-players', value:bring && recipient === '@me' ? '' : recipient, placeholder:'@Name'});
      controls.append(el('datalist', {id:'ref-players'}, playerOptions.filter(v => !bring || v !== '@me').map(v => el('option', {value:v}))));
      field('target', 'Online player', who, () => {
        const name = who.value.trim() || (bring ? '' : '@me');
        if (!/^@[^@\s!]+$/.test(name) || (bring && name === '@me')) throw new Error('Enter a unique online @Name without spaces.');
        return name;
      });
    }
    if (fields.includes('item')) suggest('item','Item',data.items,'Wood');
    if (fields.includes('species')) {
      const species = key === 'pal.give' ? data.pals.filter(row =>
        !/^(BOSS_|GYM_|RAID_|PREDATOR_|SUMMON_|POLICE_|Quest_|YakushimaBoss)|_(Oilrig|Tower)$|_Quest_/i.test(row.id)) : data.pals;
      suggest('species','Species',species,'SheepBall');
    }
    if (fields.includes('count')) number('count','Quantity',1,9999,1);
    if (fields.includes('level')) number('level','Level',1,100,5);
    if (fields.includes('xp')) number('xp','Experience',1,2147483647,1000);
    if (fields.includes('id')) {
      const id = input({value:preset.id || '', placeholder:'From !pal.list'});
      field('id', 'Owned Pal instance ID', id, () => {
        const raw = id.value.trim();
        if (!/^(?:[a-f0-9]{12}|[a-f0-9]{32})$/i.test(raw) || /^0+$/.test(raw))
          throw new Error('Use the 12 or 32 hexadecimal digits for a loaded owned Pal from !pal.list.');
        return raw.toUpperCase();
      });
    }
    if (fields.includes('field')) {
      pick('field','Attribute',['level','hp','melee','shot','defense','soulattack','souldefense']);
      number('value','New value',1,100,10);
    }
    if (fields.includes('passive')) {
      pick('action','Action',['add','remove']);
      suggest('passive','Passive',passives,'CraftSpeed_up2');
    }
    if (fields.includes('stars')) number('stars','Stars',0,4,2);
    if (fields.includes('work')) {
      pick('work','Enhancement',['speed','skill']);
      number('speed','Work speed rank',0,10,5);
      pick('skill','Suitability','fire water plant power craft gather wood mine oil medicine cool transport ranch'.split(' '),'craft');
    }
    if (fields.includes('toggle')) pick('toggle','God mode',['on','off']);
    if (fields.includes('hour')) number('hour','Hour',0,23,14);
    if (fields.includes('recipe')) {
      const recipe = input({list:'ref-recipes', value:preset.recipe || '', placeholder:'Server recipe ID', maxlength:64});
      controls.append(el('datalist', {id:'ref-recipes'}, (data.technologies || []).map(row =>
        el('option', {value:row.id}, row.name + ' · level ' + row.level + ' · cost ' + row.cost))));
      field('recipe','Recipe ID',recipe, () => {
        if (!/^[A-Za-z0-9_]{1,64}$/.test(recipe.value) || /^(none|recipeID)$/i.test(recipe.value)) throw new Error('Enter a real recipe row before spending points.');
        return recipe.value;
      });
    }
    if (fields.includes('kind')) {
      pick('kind','Catalog',[...Object.keys(searchAliases),'active']);
      const query = input({value:'sphere'});
      field('query','Search terms',query, () => {
        const raw = query.value.trim();
        if (bytes(raw) < 2 || bytes(raw) > 64 || /[#!\x00-\x1f\x7f]/.test(raw)) throw new Error('Use 2–64 bytes without command or page prefixes.');
        return raw;
      });
    }
    if (fields.includes('topic')) pick('topic','Help topic',['all','pal','base','player','tech','items','source',...descriptions.map(row => row.key).filter(k => k !== 'help')]);
    if (fields.includes('page')) number('page','Page',1,key === 'pal.inspect' ? 4 : 999,1);

    function refresh() {
      const c = controlsByName;
      if (c.field) {
        c.value.min = c.field.value === 'level' ? 1 : 0;
        c.value.max = c.field.value.startsWith('soul') ? 10 : 100;
      }
      if (c.work) {
        c.speed.parentElement.hidden = c.work.value !== 'speed';
        c.skill.parentElement.hidden = c.work.value !== 'skill';
      }
      try {
        const args = [];
        const short = compact.checked;
        let name = short && aliases[key] || key;
        for (const [fieldName, read] of values) {
          if (c.work && ['speed','skill'].includes(fieldName) && fieldName !== c.work.value) continue;
          const value = read();
          if (fieldName === 'target' && short && value === '@me') continue;
          if (fieldName === 'kind' && short && searchAliases[value]) { name = searchAliases[value]; continue; }
          if (fieldName === 'topic' && value === 'all') continue;
          if (fieldName === 'page') {
            if (value === '1') continue;
            if (c.topic && !['pal','base','player','tech','items'].includes(c.topic.value))
              throw new Error('Choose a category to browse multiple help pages.');
            if (key === 'search') { args.push('#' + value); continue; }
          }
          args.push(value);
        }
        if (spend) args.push('spend');
        if (bytes(args.join(' ')) > 512 || /[\x00-\x1f\x7f]/.test(args.join(' ')))
          throw new Error('Shorten arguments to 512 bytes without control characters.');
        output.textContent = ['!' + name, ...args].join(' ');
        button.disabled = false;
      } catch (err) {
        output.textContent = err.message;
        button.disabled = true;
      }
      output.classList.toggle('ref-error', button.disabled);
    }
    controls.addEventListener('input', refresh);
    compact.addEventListener('change', () => { shortMode = compact.checked; refresh(); });
    const shortcut = aliases[key] ? ' · !' + aliases[key] : key === 'search' ? ' · !si / !sp / !ss' : '';
    builder.replaceChildren(
      el('div', {class:'row'}, el('h2', {}, '!' + key + shortcut),
        el('span', {class:xbox.has(key) ? 'badge' : 'badge trial'}, xbox.has(key) ? 'Xbox · baseline' : 'Experimental')),
      el('code', {}, '!' + key + usage + ' ' + syntax),
      el('p', {}, note),
      el('p', {class:'muted'}, 'Example ', el('code', {}, '!' + key + exampleTarget + ' ' + example)),
      controls
    );
    if ((targeted && !bring) || key === 'search')
      builder.append(el('label', {class:'ref-short'}, compact, 'Xbox shorthand · omit @me and use aliases'));
    builder.append(output, button);
    refresh();
  }

  function lookup() {
    const kind = select(['Items','Pals','Passives','Active skills'], 'Passives');
    const query = input({type:'search', placeholder:'Name or internal ID'});
    const rows = el('div', {class:'ref-results'});
    const nav = el('div', {class:'row'});
    let page = 0;
    function show() {
      const catalog = [data.items,data.pals,data.passives,data.active][kind.selectedIndex] || [];
      const term = query.value.trim().toLowerCase();
      const matches = catalog.filter(row => (row.id + ' ' + row.name).toLowerCase().includes(term));
      const pageSize = 8;
      const pages = Math.ceil(matches.length / pageSize);
      rows.replaceChildren(...matches.slice(page * pageSize, (page + 1) * pageSize).map(row =>
        el('button', {type:'button', class:'ref-choice', 'aria-label':'Copy ID ' + row.id, onclick:() => copy(row.id)},
          el('strong', {}, row.name), el('code', {}, row.id))));
      const move = step => { page += step; show(); };
      nav.replaceChildren(
        el('button', {type:'button', class:'btn', disabled:page === 0, onclick:() => move(-1)}, 'Previous'),
        el('span', {'aria-live':'polite'}, pages ? (page + 1) + ' / ' + pages + ' · ' + matches.length + ' matches' : 'No results'),
        el('button', {type:'button', class:'btn', disabled:page + 1 >= pages, onclick:() => move(1)}, 'Next')
      );
    }
    const reset = () => { page = 0; show(); };
    query.addEventListener('input', reset);
    kind.addEventListener('change', reset);
    show();
    return el('div', {class:'panel stack'}, el('h2', {}, 'Identifier lookup'),
      el('p', {class:'muted'}, 'Select a result to copy its ID. Active skills are reference only. Catalog entries do not guarantee engine support.'),
      el('div', {class:'ref-fields'}, label('Catalog',kind), label('Search identifiers',query)), rows, nav);
  }

  renderList();
  build();
  section.append(
    el('div', {class:'panel stack'},
      el('span', {class:'eyebrow'}, 'Offline reference · build ' + data.build),
      el('h2', {}, 'Chat command generator'),
      el('p', {}, 'Copy commands for owner chat. Nothing is sent to the game. Leave the target as @me or use a unique online @Name or @PlayerUId.'),
      el('p', {class:'muted'}, 'Native Linux · GH1 · Palladium 4.27.6 · Palworld 1.1.0.106683. Xbox verification covers the original item, wild spawn and XP actions only. Trial commands and shortcuts require enabled modules on an isolated world.'),
      el('p', {class:'muted'}, 'Use exact IDs or unambiguous names, including spaces, for items and species. Pal edits need an instance ID. Equipment repair, flight, weather and direct base changes are unavailable.')),
    el('div', {class:'ref-grid'},
      el('div', {class:'panel stack'}, label('Find a command',filter), label('Category',category), list), builder),
    lookup()
  );
  container.replaceChildren(section);
};
