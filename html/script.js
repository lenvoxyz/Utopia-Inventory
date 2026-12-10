'use strict';

/* utopia_inventory
   The UI only renders what the server sends, every action is validated server side. */
(() => {
  const IMAGES = 'images/';
  let FALLBACK = IMAGES + 'box.png';
  let WEAPON_CDN = 'https://docs.fivem.net/weapons/';
  let RARE = /gold|diamond|ruby|sapphire|emerald|jewel/;
  let COLS = 5, SLOTS = 20;
  const TIMEOUT = 8000;
  let LANG = {}, NUMBER_FORMAT = 'en-US', UNIT = 'kg', OPEN_KEY = 'F2', STORAGE_ICONS = { trunk: 'car' };
  const T = (key, ...args) => { let i = 0; return String(LANG[key] ?? key).replace(/%s/g, () => args[i++] ?? ''); };

  const IN_GAME = typeof GetParentResourceName === 'function';
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const app = $('#app');
  const countInput = $('#count');
  const bags = { player: $('.bag[data-side="player"]'), storage: $('.bag[data-side="storage"]') };

  const ICONS = Object.assign({
    weight: 'M12,3A4,4 0 0,1 16,7C16,7.73 15.81,8.41 15.46,9H18C18.95,9 19.75,9.67 19.95,10.56C21.96,18.57 22,18.78 22,19A2,2 0 0,1 20,21H4A2,2 0 0,1 2,19C2,18.78 2.04,18.57 4.05,10.56C4.25,9.67 5.05,9 6,9H8.54C8.19,8.41 8,7.73 8,7A4,4 0 0,1 12,3M12,5A2,2 0 0,0 10,7A2,2 0 0,0 12,9A2,2 0 0,0 14,7A2,2 0 0,0 12,5Z'
  }, window.ICONS);
  const icon = (name) => `<svg viewBox="0 0 24 24"><path d="${ICONS[name] || ''}"/></svg>`;
  $$('[data-i]').forEach((n) => { n.innerHTML = icon(n.dataset.i); });

  const emptyInv = () => ({ items: [], weight: 0, max: 0 });
  const state = {
    open: false, mode: 'inventory', token: 0, openedAt: 0, divider: 1, allowDrop: true,
    player: emptyInv(), storage: emptyInv(), players: [],
    sel: null, filter: 'all', search: '', quick: false,
    busy: false, busyTimer: null, drag: null, tooltip: true
  };

  // ------------------------------------------------------------------
  //  Hilfen
  // ------------------------------------------------------------------
  const num = (n) => Math.floor(Number(n) || 0).toLocaleString(NUMBER_FORMAT);
  const kg = (n) => (Math.round((Number(n) || 0) / state.divider * 10) / 10).toLocaleString(NUMBER_FORMAT);
  const list = (v) => (Array.isArray(v) ? v : Object.values(v && typeof v === 'object' ? v : {}));
  const find = (side, key) => state[side].items.find((i) => i.key === key) || null;
  const selected = () => (state.sel ? find(state.sel.side, state.sel.key) : null);
  const isStorage = () => state.mode === 'storage';

  async function post(name, data = {}) {
    if (!IN_GAME) return window.MOCK ? window.MOCK(name, data) : null;
    try {
      const r = await fetch(`https://${GetParentResourceName()}/${name}`, {
        method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(data)
      });
      return await r.json();
    } catch (e) { return null; }
  }

  // order everywhere: money, weapons, items
  function readInv(d) {
    const out = emptyInv();
    if (!d) return out;
    for (const a of list(d.accounts)) {
      if (a && a.name && a.count > 0) out.items.push({ kind: 'account', key: 'a:' + a.name, name: a.name, label: String(a.label || a.name), count: Math.floor(a.count) });
    }
    for (const w of list(d.weapons)) {
      if (w && w.name) out.items.push({ kind: 'weapon', key: 'w:' + (w.index || w.name), index: w.index, name: w.name, label: String(w.label || w.name), count: 1, ammo: Math.floor(w.ammo || 0), weight: d.weaponWeight });
    }
    for (const i of list(d.items)) {
      if (i && i.name && i.count > 0) out.items.push({ kind: 'item', key: 'i:' + i.name, name: i.name, label: String(i.label || i.name), count: Math.floor(i.count), weight: i.weight, usable: i.usable === true, canRemove: i.canRemove !== false, canDrop: i.canDrop !== false });
    }
    out.weight = Number(d.weight) || 0;
    out.max = Number(d.maxWeight) || 0;
    return out;
  }

  // ------------------------------------------------------------------
  //  Images are trimmed to their visible area and scaled down to 256px
  // ------------------------------------------------------------------
  const ready = {};
  const loading = {};
  function trim(src) {
    loading[src] = loading[src] || new Promise((resolve) => {
      const raw = new Image();
      raw.onload = () => {
        try {
          const S = 256;
          const f = Math.min(1, S / Math.max(raw.naturalWidth, raw.naturalHeight));
          const w = Math.max(1, Math.round(raw.naturalWidth * f)), h = Math.max(1, Math.round(raw.naturalHeight * f));
          const scan = document.createElement('canvas'); scan.width = w; scan.height = h;
          const ctx = scan.getContext('2d', { willReadFrequently: true });
          ctx.drawImage(raw, 0, 0, w, h);
          const px = ctx.getImageData(0, 0, w, h).data;
          let x0 = w, y0 = h, x1 = -1, y1 = -1;
          for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
            if (px[(y * w + x) * 4 + 3] > 8) {
              if (x < x0) x0 = x; if (x > x1) x1 = x;
              if (y < y0) y0 = y; if (y > y1) y1 = y;
            }
          }
          if (x1 < 0) return resolve(src);
          const cw = (x1 - x0 + 1) / f, ch = (y1 - y0 + 1) / f;
          const k = Math.min(1, S / Math.max(cw, ch));
          const out = document.createElement('canvas');
          out.width = Math.max(1, Math.round(cw * k)); out.height = Math.max(1, Math.round(ch * k));
          const o = out.getContext('2d'); o.imageSmoothingQuality = 'high';
          o.drawImage(raw, x0 / f, y0 / f, cw, ch, 0, 0, out.width, out.height);
          resolve(out.toDataURL('image/png'));
        } catch (e) { resolve(src); } // cross-origin images can't be read
      };
      raw.onerror = () => resolve(null);
      raw.src = src;
    });
    return loading[src];
  }

  async function setImage(img, it) {
    const id = it.kind + it.name;
    img.dataset.want = id;
    if (ready[id]) { img.src = ready[id]; img.style.visibility = ''; return; }
    img.style.visibility = 'hidden';
    const n = encodeURIComponent;
    const sources = it.kind === 'account' ? [IMAGES + 'money.png']
      : it.kind === 'weapon' ? [IMAGES + n(it.name.toLowerCase()) + '.png', WEAPON_CDN + n(it.name.toUpperCase()) + '.png']
        : [IMAGES + n(it.name) + '.png'];
    for (const src of [...sources, FALLBACK]) {
      const url = await trim(src);
      if (!url) continue;
      ready[id] = url;
      if (img.dataset.want === id) { img.src = url; img.style.visibility = ''; }
      return;
    }
  }

  const look = (it) => (it.kind === 'account' ? (it.name === 'black_money' ? 'black' : 'money') : RARE.test(it.name) ? 'gold' : '');
  const countText = (it) => (it.kind === 'account' ? '$' + num(it.count) : it.kind === 'weapon' ? T('rounds', num(it.ammo)) : num(it.count));

  // ------------------------------------------------------------------
  //  Rendering
  // ------------------------------------------------------------------
  function tile(it, side) {
    const el = document.createElement('div');
    if (!it) { el.className = 'tile'; return el; }
    el.className = `tile it ${it.kind} ${look(it)}`;
    el.dataset.side = side;
    el.dataset.key = it.key;
    const img = new Image(), cnt = document.createElement('span'), name = document.createElement('b');
    img.draggable = false;
    cnt.textContent = countText(it);
    name.textContent = it.label;
    setImage(img, it);
    el.append(img, cnt, name);
    return el;
  }

  function renderBag(side) {
    const inv = state[side], bag = bags[side];
    const q = state.search.trim().toLowerCase();
    const f = side === 'player' && !isStorage() ? state.filter : 'all';
    const shown = inv.items.filter((i) => (!q || i.label.toLowerCase().includes(q))
      && (f === 'all' || (f === 'weapon' ? i.kind === 'weapon' : i.usable)));

    const nodes = shown.map((i) => tile(i, side));
    if (!nodes.length && (q || f !== 'all')) {
      const none = document.createElement('div');
      none.className = 'none';
      none.textContent = T('nothing_found');
      nodes.push(none);
    } else {
      const total = Math.max(SLOTS, Math.ceil(nodes.length / COLS) * COLS);
      while (nodes.length < total) nodes.push(tile());
    }
    hideTip();
    $('.grid', bag).replaceChildren(...nodes);

    $('[data-n]', bag).textContent = inv.items.length === 1 ? T('items_one') : T('items_many', inv.items.length);
    $('[data-w]', bag).textContent = `${kg(inv.weight)} / ${kg(inv.max)} ${UNIT}`;
    const p = inv.max > 0 ? Math.min(100, inv.weight / inv.max * 100) : 0;
    $('.line i', bag).style.width = p + '%';
    bag.classList.toggle('full', p >= 95);
  }

  // highlight the selection and update the top bar
  function renderSelection() {
    const it = selected();
    if (!it) state.sel = null;
    $$('.tile.sel').forEach((t) => t.classList.remove('sel'));
    if (it) {
      const t = $(`.tile[data-key="${CSS.escape(it.key)}"]`, bags[state.sel.side]);
      if (t) t.classList.add('sel');
    }
    const out = isStorage() && it && state.sel.side === 'storage';
    $('#use-btn b').textContent = !isStorage() ? T('use') : out ? T('take') : T('store');
    $('#use-btn .ic').innerHTML = icon(!isStorage() ? 'check' : out ? 'left' : 'right');
    $('#use-btn').classList.toggle('off', !it || (!isStorage() && !it.usable));
    $('#give-btn').classList.toggle('off', !it || it.canRemove === false);
    $('#drop-btn').classList.toggle('off', !it || !canDrop(it));
    $('#drop-btn').classList.toggle('hidden', !state.allowDrop);
    $$('[data-q]').forEach((b) => b.classList.toggle('off', !it || it.kind === 'weapon'));
    renderPlayers();
  }

  const canDrop = (it) => state.allowDrop && it.kind !== 'account' && it.canRemove !== false && it.canDrop !== false;

  function renderPlayers() {
    if (isStorage()) return;
    const it = selected();
    const n = state.players.length;
    $('#nearCount').textContent = n === 1 ? T('people_one') : T('people_many', n);
    const rows = state.players.map((p) => {
      const row = document.createElement('div'), name = document.createElement('b');
      row.className = 'p';
      row.dataset.drop = 'p:' + p.id;
      row.innerHTML = `<span class="round"><span class="ic">${icon('user')}</span></span>`;
      name.textContent = p.name || T('unknown');
      row.append(name);
      if (it && it.canRemove !== false) {
        const b = document.createElement('button');
        b.dataset.give = p.id;
        b.textContent = T('give');
        row.append(b);
      }
      return row;
    });
    if (!rows.length) {
      const none = document.createElement('div');
      none.className = 'nobody';
      none.innerHTML = `<span class="ic">${icon('users')}</span>`;
      none.append(T('nobody'));
      rows.push(none);
    }
    $('#players').replaceChildren(...rows);
  }

  function render() {
    renderBag('player');
    if (isStorage()) renderBag('storage');
    renderSelection();
  }

  // ------------------------------------------------------------------
  //  Amount: empty means 1 in the inventory and the whole stack in a storage.
  //  A typed amount stays when selecting, ½ and Max only apply to that one item.
  // ------------------------------------------------------------------
  function setCount(v, quick) {
    countInput.value = v;
    state.quick = quick === true;
  }

  function getCount(it) {
    if (it.kind === 'weapon') return 1;
    const v = parseInt(countInput.value, 10);
    if (v > 0) return Math.min(v, it.count);
    if (isStorage()) return it.count;
    return it.kind === 'account' ? null : 1; // money needs an amount
  }

  function select(side, key) {
    const same = state.sel && state.sel.side === side && state.sel.key === key;
    if (!same && state.quick) setCount('');
    state.sel = { side, key };
    renderSelection();
  }

  function flash(el) {
    el.classList.remove('flash');
    void el.offsetWidth;
    el.classList.add('flash');
  }

  // ------------------------------------------------------------------
  //  Actions
  // ------------------------------------------------------------------
  function setBusy(on) {
    state.busy = on;
    clearTimeout(state.busyTimer);
    if (on) state.busyTimer = setTimeout(() => setBusy(false), TIMEOUT);
    app.classList.toggle('busy', on);
  }

  // target: 'use' | 'give' | 'ground' | 'player' | 'storage' | 'p:<id>'
  // inside a storage 'use' means: move to the other side
  async function act(target) {
    const it = selected();
    if (!it || !state.open || state.busy) return;
    const { side } = state.sel;
    if (isStorage() && target === 'use') target = other(side);
    if (target === 'give') {
      // exactly one player nearby: give directly, otherwise pick one on the right
      if (isStorage()) return;
      if (state.players.length !== 1) { flash($('#near')); return; }
      target = 'p:' + state.players[0].id;
    }
    const count = getCount(it);
    if (count === null && target.startsWith('p:')) { flash($('#amount')); countInput.focus(); return; }

    if (isStorage()) {
      const drop = target === 'ground';
      if (drop ? !canDrop(it) : target === side) return;
      const token = state.token;
      setBusy(true);
      const res = await post(drop ? 'storageDrop' : 'storageMove', {
        dir: side === 'player' ? 'in' : 'out', // in = from the player, out = from the storage
        kind: it.kind, name: it.name, index: it.index, count
      });
      if (token !== state.token) return; // closed or another storage opened meanwhile
      setBusy(false);
      setCount('');
      applyStorage(res);
      // weapon indexes shift after a move, so clear the selection
      if (it.kind === 'weapon' && res && res.storage) { state.sel = null; renderSelection(); }
      return;
    }

    if (target === 'use') {
      if (!it.usable) return;
      setBusy(true);
      post('useItem', { name: it.name });
    } else if (target === 'ground') {
      if (!canDrop(it)) return;
      setBusy(true);
      it.kind === 'weapon' ? post('dropWeapon', { name: it.name }) : post('dropItem', { name: it.name, count });
    } else if (target.startsWith('p:')) {
      const id = Number(target.slice(2));
      if (it.canRemove === false || !state.players.some((p) => p.id === id)) return;
      setBusy(true);
      if (it.kind === 'weapon') post('giveWeapon', { name: it.name, target: id });
      else if (it.kind === 'account') post('giveMoney', { count, target: id, account: it.name });
      else post('giveItem', { name: it.name, count, target: id });
    } else return;
    setCount('');
  }

  function applyStorage(d) {
    if (!d) return;
    if (d.player) state.player = readInv(d.player);
    if (d.storage) state.storage = readInv(d.storage);
    render();
  }

  function setInventory(inv) {
    inv = inv || {};
    state.player = readInv(inv);
    $('#black b').textContent = '$' + num(inv.blackMoney);
    $('#black').classList.toggle('hidden', !(inv.blackMoney > 0));
    render();
  }

  // ------------------------------------------------------------------
  //  Click and drag
  // ------------------------------------------------------------------
  const other = (side) => (side === 'player' ? 'storage' : 'player');

  app.addEventListener('contextmenu', (e) => e.preventDefault());
  app.addEventListener('pointerdown', (e) => {
    const el = e.target.closest('.tile.it');
    if (!el || state.busy || (e.button !== 0 && e.button !== 2)) return;
    e.preventDefault();
    if (document.activeElement) document.activeElement.blur();
    endDrag();
    const { side, key } = el.dataset;
    select(side, key);
    if (e.button === 2) { if (isStorage()) act('use'); return; }
    state.drag = { el, side, key, x: e.clientX, y: e.clientY, ghost: null };
  });
  app.addEventListener('dblclick', (e) => {
    if (e.target.closest('.tile.it')) act('use');
  });

  function dropAt(e, d) {
    const z = document.elementFromPoint(e.clientX, e.clientY);
    const el = z && z.closest('[data-drop]');
    return el && el.dataset.drop !== d.side ? el : null;
  }
  function endDrag() {
    const d = state.drag;
    state.drag = null;
    if (!d) return;
    if (d.ghost) d.ghost.remove();
    $$('.drag').forEach((n) => n.classList.remove('drag'));
    $$('.over').forEach((n) => n.classList.remove('over'));
  }
  window.addEventListener('pointermove', (e) => {
    const d = state.drag;
    if (!d) return;
    if (!d.ghost) {
      if (Math.hypot(e.clientX - d.x, e.clientY - d.y) < 6) return;
      if (!d.el.isConnected) d.el = $(`.tile[data-key="${CSS.escape(d.key)}"]`, bags[d.side]) || d.el; // grid was redrawn
      d.ghost = d.el.cloneNode(true);
      d.ghost.classList.add('ghost');
      d.el.classList.add('drag');
      hideTip();
      document.body.append(d.ghost);
    }
    d.ghost.style.left = e.clientX + 'px';
    d.ghost.style.top = e.clientY + 'px';
    const zone = dropAt(e, d);
    $$('.over').forEach((n) => n !== zone && n.classList.remove('over'));
    if (zone) zone.classList.add('over');
  });
  window.addEventListener('pointerup', (e) => {
    const d = state.drag;
    if (!d) return;
    const zone = d.ghost && dropAt(e, d);
    endDrag();
    if (!zone) return;
    select(d.side, d.key);
    act(zone.dataset.drop);
  });
  window.addEventListener('pointercancel', endDrag);
  window.addEventListener('blur', endDrag);

  $('#use-btn').onclick = () => act('use');
  $('#give-btn').onclick = () => act('give');
  $('#drop-btn').onclick = () => act('ground');
  $('#players').onclick = (e) => { const b = e.target.closest('[data-give]'); if (b) act('p:' + b.dataset.give); };

  $$('[data-q]').forEach((b) => {
    b.onclick = () => {
      const it = selected();
      if (it && it.kind !== 'weapon') setCount(b.dataset.q === 'half' ? Math.ceil(it.count / 2) : it.count, true);
    };
  });
  countInput.oninput = () => setCount(countInput.value.replace(/\D/g, ''));

  $$('#filters button').forEach((b) => {
    b.onclick = () => {
      state.filter = b.dataset.f;
      $$('#filters button').forEach((x) => x.classList.toggle('on', x === b));
      render();
    };
  });
  $('#search').oninput = (e) => { state.search = e.target.value; render(); };

  // ------------------------------------------------------------------
  //  Tooltip
  // ------------------------------------------------------------------
  const tip = $('#tip');
  function hideTip() { tip.style.display = 'none'; }
  app.addEventListener('pointermove', (e) => {
    const el = !state.drag && e.target.closest('.tile.it');
    const it = el && find(el.dataset.side, el.dataset.key);
    if (!it || !state.tooltip) return hideTip();
    tip.children[0].textContent = it.label;
    const each = it.weight > 0 ? `${kg(it.weight * it.count)} ${UNIT}` : T('weightless');
    tip.children[1].textContent = it.weight > 0 && it.count > 1 ? `${each} (${T('per_item', kg(it.weight) + ' ' + UNIT)})` : each;
    tip.style.display = 'block';
    tip.style.left = Math.min(e.clientX + 18, innerWidth - tip.offsetWidth - 10) + 'px';
    tip.style.top = Math.min(e.clientY + 20, innerHeight - tip.offsetHeight - 10) + 'px';
  });

  // ------------------------------------------------------------------
  //  Open / close
  // ------------------------------------------------------------------
  function open(mode, owner) {
    endDrag();
    state.token += 1;
    state.mode = mode;
    state.open = true;
    state.openedAt = Date.now();
    state.sel = null;
    state.players = [];
    state.filter = 'all';
    state.search = '';
    $('#search').value = '';
    setCount('');
    countInput.placeholder = mode === 'storage' ? T('amount_all') : T('amount_one');
    $$('#filters button').forEach((x) => x.classList.toggle('on', x.dataset.f === 'all'));
    setBusy(false);
    app.dataset.mode = mode;
    $('#owner').textContent = owner || T('backpack');
  }
  function shown() {
    document.body.classList.add('open');
    $$('.grid').forEach((g) => { g.scrollTop = 0; });
  }
  function hide() {
    endDrag();
    hideTip();
    state.token += 1;
    state.open = false;
    state.sel = null;
    setBusy(false);
    if (document.activeElement) document.activeElement.blur();
    document.body.classList.remove('open');
  }
  function requestClose() {
    if (!state.open) return;
    const name = isStorage() ? 'storageClose' : 'close';
    hide();
    post(name);
  }

  // ESC always closes. The open key closes on key up, otherwise the game would reopen it right away.
  let keyDown = false;
  const isOpenKey = (e) => OPEN_KEY && e.key.toUpperCase() === OPEN_KEY.toUpperCase();
  document.addEventListener('keydown', (e) => {
    if (!state.open) return;
    if (e.key === 'Escape') { e.preventDefault(); requestClose(); }
    if (isOpenKey(e) && !e.repeat && document.activeElement.tagName !== 'INPUT' && Date.now() - state.openedAt > 500) keyDown = true;
  });
  document.addEventListener('keyup', (e) => {
    if (!isOpenKey(e)) return;
    if (keyDown && state.open && !isStorage()) requestClose();
    keyDown = false;
  });

  // ------------------------------------------------------------------
  //  Settings from config.lua
  // ------------------------------------------------------------------
  function toRgb(color) {
    const c = document.createElement('canvas').getContext('2d');
    c.fillStyle = color;
    const hex = c.fillStyle;
    if (hex[0] === '#') return [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16)).join(', ');
    const m = hex.match(/\d+(\.\d+)?/g);
    return m ? m.slice(0, 3).join(', ') : '255, 255, 255';
  }

  function setup(m) {
    const ui = m.ui || {};
    const c = ui.Colors || {};
    const root = document.documentElement.style;
    const css = { '--primary': c.Primary, '--secondary': c.Secondary, '--accent': c.Accent, '--red': c.Danger,
      '--panel': c.Panel, '--backdrop': c.Backdrop, '--scale': ui.Scale, '--cols': ui.Columns };
    for (const [k, v] of Object.entries(css)) if (v != null) root.setProperty(k, v);
    for (const [k, v] of Object.entries({ accent: c.Accent, danger: c.Danger, money: c.Money, rare: c.Rare })) {
      if (v) root.setProperty(`--${k}-rgb`, toRgb(v));
    }

    COLS = Number(ui.Columns) || COLS;
    SLOTS = Number(ui.MinSlots) || SLOTS;
    NUMBER_FORMAT = ui.NumberFormat || NUMBER_FORMAT;
    if (ui.WeaponImageUrl) WEAPON_CDN = ui.WeaponImageUrl;
    if (ui.FallbackImage) FALLBACK = IMAGES + ui.FallbackImage;
    const words = list(ui.RareKeywords).map((w) => String(w).replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).filter(Boolean);
    RARE = words.length ? new RegExp(words.join('|'), 'i') : /$^/;
    LANG = m.lang || {};
    UNIT = m.unit || UNIT;
    OPEN_KEY = m.openKey || null;
    STORAGE_ICONS = Object.assign({}, STORAGE_ICONS, m.icons);

    const body = document.body.classList;
    body.toggle('no-filters', ui.ShowFilters === false);
    body.toggle('no-search', ui.ShowSearch === false);
    body.toggle('no-nearby', ui.ShowNearby === false);
    body.toggle('no-black', ui.ShowBlackMoney === false);
    body.toggle('no-give', m.giveEnabled === false);
    state.tooltip = ui.ShowTooltip !== false;

    $$('[data-t]').forEach((n) => { n.textContent = T(n.dataset.t); });
    $('#search').placeholder = T('search');
  }

  window.addEventListener('message', ({ data: m }) => {
    switch (m && m.action) {
      case 'setup': setup(m); break;
      case 'open':
        open('inventory', m.owner);
        state.divider = 1; // the server already converts the inventory
        state.allowDrop = true;
        state.storage = emptyInv();
        setInventory(m.inventory);
        shown();
        break;
      case 'update': if (state.open && !isStorage()) setInventory(m.inventory); break;
      case 'nearby': if (!isStorage()) { state.players = list(m.players); renderPlayers(); } break;
      case 'actionDone': if (!isStorage()) setBusy(false); break;
      case 'close': if (!isStorage()) hide(); break;

      case 'storageOpen':
        open('storage', m.owner);
        $('#title').textContent = m.title || T('storage');
        $('#sIcon').innerHTML = icon(m.icon || STORAGE_ICONS[m.id] || 'key');
        state.divider = Number(m.divider) > 0 ? Number(m.divider) : 1;
        state.allowDrop = m.allowDrop === true;
        state.player = emptyInv();
        state.storage = emptyInv();
        $('#subtitle').textContent = m.subtitle || '';
        applyStorage(m);
        shown();
        break;
      case 'storageUpdate': if (state.open && isStorage()) applyStorage(m); break;
      case 'storageClose': if (isStorage()) hide(); break;
    }
  });
})();
