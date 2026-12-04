/* ==========================================================================
   accounts.js — everything a person sees about being online: the welcome card (Google / guest / just me), the profile sheet (name, one of
   the 60 characters or - for the two owners - their main character, where home is), the little account chip, the chat box, and the
   owners' shared-clock controls.

   createAccounts({ net, avatar, homes, hud, host }) -> { start(), openProfile(), chat: {...}, isOnline, onReady(cb), ... }
   It owns no game state: it asks net.js to sign in / save, tells avatar.js who you may be, and calls back with the result.
   Every string that came from another player goes into the page with textContent, never innerHTML.
   ========================================================================== */
import { castRoster, describe, isCastId, localId, wireId } from './bodies.js';
import { describeError } from './net.js';

const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
const MODE_KEY = 'chilozworld.mode.v1';                                   // 'solo' remembered so a returning solo player is not nagged

export function createAccounts({ net, avatar, homes, host, chipHost = null, shouldResumeSolo = null, getPlayer, onSolo, onOnline, onSignedOut, onHome, onWorldEdit = null }) {
  const A = { online: false, profile: null, ready: false };
  const sheet = el('div', 'acct-sheet'); sheet.hidden = true; sheet.setAttribute('role', 'dialog'); sheet.setAttribute('aria-modal', 'true');
  host.appendChild(sheet);
  const chip = el('div', 'hud acct-chip'); chip.hidden = true; (chipHost || host).appendChild(chip);
  /* when the chip lives in Settings, its strip appears and disappears with it */
  new MutationObserver(() => { if (chipHost) chipHost.hidden = chip.hidden; }).observe(chip, { attributes: true, attributeFilter: ['hidden'] });
  const chat = el('div', 'acct-chat'); chat.hidden = true;
  const chatLog = el('div', 'acct-log'); chatLog.setAttribute('aria-live', 'polite');
  const chatForm = el('form', 'acct-form'); chatForm.hidden = true;
  const chatIn = el('input'); chatIn.type = 'text'; chatIn.maxLength = 120; chatIn.placeholder = 'Say something nice (Enter to send, Esc to close)'; chatIn.autocomplete = 'off'; chatIn.setAttribute('aria-label', 'Chat message');
  chatForm.appendChild(chatIn); chat.append(chatLog, chatForm); host.appendChild(chat);
  let readyCbs = [];

  const owner = () => net.user && net.user.owner;
  const allowedMain = () => owner() === 'penguin' ? ['penguin'] : owner() === 'bunny' ? ['bunny'] : [];

  /* ---------------------------------------------------------------- welcome ---------------------------------------------------------------- */
  function showWelcome(msg) {
    sheet.hidden = false; sheet.className = 'acct-sheet welcome'; sheet.replaceChildren();
    const card = el('div', 'acct-card');
    card.append(el('h2', null, 'Welcome to Chiloz World'), el('p', 'acct-sub', 'Walk around the town with friends. Pick a name and a character, and everyone online sees you.'));
    const err = el('p', 'acct-err'); err.setAttribute('role', 'alert'); err.textContent = msg || '';
    const mk = (label, cls, fn) => { const b = el('button', 'acct-btn ' + cls, label); b.type = 'button'; b.addEventListener('click', async () => { btns.forEach(x => x.disabled = true); err.textContent = ''; try { await fn(); } catch (e) { err.textContent = describeError(e); btns.forEach(x => x.disabled = false); } }); return b; };
    const btns = [];
    if (net.mode === 'failed') {
      card.append(el('p', 'acct-note', 'Online play could not start (' + (net.error || 'no connection') + '). You can still walk around on your own.'));
    } else {
      btns.push(mk('Continue with Google', 'primary', () => net.signIn('google')));
      btns.push(mk('Play as a guest', '', () => net.signIn('guest')));
      if (net.mode === 'local') card.append(el('p', 'acct-note', 'Test mode: no Firebase keys yet, so only tabs on this device can see each other. Google sign-in is switched off.'));
    }
    btns.push(mk('Just me, offline', 'ghost', async () => { try { localStorage.setItem(MODE_KEY, 'solo'); } catch (_) {} startSolo(); }));
    card.append(...btns, err);
    sheet.appendChild(card);
    (btns[0] || card).focus && btns[0] && btns[0].focus();
  }

  /* ---------------------------------------------------------------- profile sheet ---------------------------------------------------------------- */
  function houseOptions(select, current) {
    select.replaceChildren();
    const claims = new Map(); net.profiles.forEach((p, uid) => { if (p && p.house && (!net.user || uid !== net.user.uid)) claims.set(p.house, p.name); });
    if (owner()) { const o = el('option', null, 'The Villa (your house)'); o.value = 'main'; select.appendChild(o); }
    const g1 = el('optgroup'); g1.label = 'Town houses'; const g2 = el('optgroup'); g2.label = 'Log cabins in the woods';
    homes.list.forEach(e => { const o = el('option', null, e.label + (claims.has(e.id) ? ' (' + claims.get(e.id) + ')' : '')); o.value = e.id; (e.kind === 'cabin' ? g2 : g1).appendChild(o); });
    select.append(g1, g2);
    select.value = [...select.options].some(o => o.value === current) ? current : (owner() ? 'main' : 'home-0');
  }

  function openProfile({ first = false } = {}) {
    const me = net.user, prev = A.profile || {};
    sheet.hidden = false; sheet.className = 'acct-sheet profile'; sheet.replaceChildren();
    const card = el('div', 'acct-card wide');
    card.append(el('h2', null, first ? 'Who are you?' : 'Your profile'));
    const nameRow = el('label', 'acct-row', 'Name '); const nameIn = el('input'); nameIn.type = 'text'; nameIn.maxLength = 20; nameIn.autocomplete = 'nickname'; nameIn.value = prev.name || me.name || '';
    nameIn.placeholder = 'What should people call you?'; nameRow.appendChild(nameIn);
    let choice = prev.char || null; const cw = id => id;
    /* character picker: species tabs x boys / girls; the walking preview is YOU in the world behind this sheet */
    const tabs = el('div', 'acct-tabs'), grid = el('div', 'acct-grid'); const roster = castRoster();
    const filt = { sp: (choice && /bunny/.test(choice)) ? 'bunny' : 'penguin', sx: 'all' };
    const mkTab = (txt, key, val) => { const b = el('button', 'acct-tab', txt); b.type = 'button'; b.dataset.k = key; b.dataset.v = val; b.addEventListener('click', () => { filt[key] = val; paint(); }); return b; };
    const tabBtns = [mkTab('Penguins', 'sp', 'penguin'), mkTab('Bunnies', 'sp', 'bunny'), mkTab('All', 'sx', 'all'), mkTab('Boys', 'sx', 'm'), mkTab('Girls', 'sx', 'f')];
    tabs.append(...tabBtns);
    const info = el('p', 'acct-pick-info', '');
    function pick(id) {
      choice = id;
      const ok = avatar.setCharacter(localId(id), { save: false }); if (!ok) return;
      const d = describe(id); info.textContent = d.name + ' · ' + d.line; paint();
    }
    function paint() {
      tabBtns.forEach(b => b.setAttribute('aria-pressed', String(filt[b.dataset.k] === b.dataset.v)));
      grid.replaceChildren();
      if (owner()) {                                                    // the owner's own main character comes first, and only they see it
        const m = owner() === 'penguin' ? 'main_penguin' : 'main_bunny';
        if (filt.sp === owner()) { const b = el('button', 'acct-card-ch main', ''); b.type = 'button'; b.append(el('b', null, describe(m).name), el('span', null, 'Your main character')); b.setAttribute('aria-pressed', String(choice === m)); b.addEventListener('click', () => pick(m)); grid.appendChild(b); }
      }
      roster.filter(s => s.species === filt.sp && (filt.sx === 'all' || s.sex === filt.sx)).forEach(s => {
        const b = el('button', 'acct-card-ch', ''); b.type = 'button'; b.append(el('b', null, s.name), el('span', null, describe(s.id).line.replace(/^(Rabbit|Penguin), (he|she)( · )?/, ''))); b.title = describe(s.id).line;
        b.setAttribute('aria-pressed', String(choice === s.id)); b.addEventListener('click', () => pick(s.id)); grid.appendChild(b);
      });
    }
    const houseRow = el('label', 'acct-row', 'Home '); const houseSel = el('select'); houseOptions(houseSel, prev.house); houseRow.appendChild(houseSel);
    const note = el('p', 'acct-note', owner() ? 'You are signed in as an owner: the Villa is yours, and its gate stays shut to everyone else.' : 'The Villa is private. Everyone else lives in the town or the cabins. Press H to walk home.');
    const err = el('p', 'acct-err'); err.setAttribute('role', 'alert');
    const row = el('div', 'acct-actions'); const save = el('button', 'acct-btn primary', first ? 'Enter the world' : 'Save'); save.type = 'button';
    const cancel = el('button', 'acct-btn ghost', 'Cancel'); cancel.type = 'button'; cancel.hidden = first || !A.profile;
    row.append(save, cancel);
    card.append(nameRow, tabs, grid, info, houseRow, note, err, row); sheet.appendChild(card);
    if (!choice) { const d = roster.find(s => s.species === filt.sp); choice = d.id; }
    pick(choice); nameIn.focus();
    const restore = () => { const p = A.profile; if (p && avatar.setCharacter) avatar.setCharacter(localId(p.char), { save: false }); };
    cancel.addEventListener('click', () => { restore(); sheet.hidden = true; });
    save.addEventListener('click', async () => {
      const name = nameIn.value.replace(/\s+/g, ' ').trim();
      if (!name) { err.textContent = 'Type a name first.'; nameIn.focus(); return; }
      if (name.length > 20) { err.textContent = 'Names are 20 letters at most.'; return; }
      save.disabled = true; err.textContent = '';
      const p = getPlayer();
      try {
        const prof = { name, char: cw(choice), house: houseSel.value, lastX: prev.lastX !== undefined ? prev.lastX : p.x, lastZ: prev.lastZ !== undefined ? prev.lastZ : p.z };
        await net.saveProfile(prof);
        A.profile = prof; sheet.hidden = true; renderChip();
        if (first) finishOnline(true); else onHome && onHome(prof);
      } catch (e) { err.textContent = describeError(e); save.disabled = false; }
    });
    sheet.onkeydown = e => { if (e.key === 'Escape' && !cancel.hidden) cancel.click(); e.stopPropagation(); };
  }

  /* ---------------------------------------------------------------- chip + chat ---------------------------------------------------------------- */
  function renderChip() {
    chip.replaceChildren();
    if (!A.online || !A.profile) { chip.hidden = true; return; }
    chip.hidden = false;
    const dot = el('span', 'dot'); dot.title = net.mode === 'local' ? 'Test mode (this device)' : 'Online'; if (net.mode === 'local') dot.classList.add('local');
    const nm = el('span', 'nm', A.profile.name + (owner() ? ' ★' : ''));
    const edit = el('button', null, 'Profile'); edit.type = 'button'; edit.addEventListener('click', e => { e.stopPropagation(); openProfile(); });
    const out = el('button', null, 'Sign out'); out.type = 'button'; out.addEventListener('click', async e => { e.stopPropagation(); await signOut(); });
    chip.append(dot, nm, edit, out);
  }
  function addChatLine(name, text, mine) {
    const l = el('div', 'acct-line' + (mine ? ' mine' : '')); l.append(el('b', null, name + ' '), document.createTextNode(text));
    chatLog.appendChild(l); while (chatLog.children.length > 7) chatLog.firstChild.remove();
    setTimeout(() => l.classList.add('old'), 14000); setTimeout(() => l.remove(), 26000);
  }
  function openChat() { if (!A.online || !A.profile) return; chat.hidden = false; chatForm.hidden = false; chatIn.focus(); }
  function closeChat() { chatForm.hidden = true; chatIn.blur(); chatIn.value = ''; const s = document.getElementById('stage'); if (s) s.focus({ preventScroll: true }); }
  chatForm.addEventListener('submit', async e => {
    e.preventDefault(); const text = chatIn.value; if (!text.trim()) { closeChat(); return; }
    chatIn.value = ''; const ok = await net.sendChat(text, A.profile && A.profile.name);
    if (!ok) addChatLine('·', 'Slow down a little, or you are offline.', false); closeChat();
  });
  chatIn.addEventListener('keydown', e => { if (e.key === 'Escape') { e.preventDefault(); closeChat(); } e.stopPropagation(); });
  window.addEventListener('keydown', e => {
    if (e.code === 'Enter' && !e.repeat && chatForm.hidden && !(/^(INPUT|SELECT|TEXTAREA|BUTTON)$/.test((document.activeElement || {}).tagName || '')) && sheet.hidden) { e.preventDefault(); openChat(); }
  });

  /* ---------------------------------------------------------------- lifecycle ---------------------------------------------------------------- */
  function applyRules() {
    if (A.online) avatar.setRules({ main: allowedMain(), camera: false, persist: false });
    else avatar.setRules({ main: ['penguin', 'bunny'], camera: true, persist: true });
  }
  function startSolo() {
    A.online = false; A.profile = null; sheet.hidden = true; chip.hidden = true; chat.hidden = true; applyRules();
    if (!avatar.character) avatar.openSelect();
    A.ready = true; onSolo && onSolo(); readyCbs.forEach(f => f({ online: false }));
  }
  function finishOnline(isNew) {
    A.online = true; applyRules();
    const ch = localId(A.profile.char);
    if (!avatar.setCharacter(ch, { save: false })) { A.profile.char = wireId(avatar.character || 'penguin'); }
    chat.hidden = false; renderChip(); A.ready = true;
    onOnline && onOnline(A.profile, isNew);
    readyCbs.forEach(f => f({ online: true, profile: A.profile }));
  }
  async function afterSignIn() {
    A.online = true; applyRules();
    let p = null; try { p = await net.loadProfile(); } catch (e) { /* offline blip: treat as new, the save will say */ }
    if (p && isValid(p)) { A.profile = p; sheet.hidden = true; finishOnline(false); }
    else openProfile({ first: true });
  }
  const isValid = p => p && typeof p.name === 'string' && p.name && (isCastId(p.char) || (p.char === 'main_penguin' && owner() === 'penguin') || (p.char === 'main_bunny' && owner() === 'bunny')) && typeof p.house === 'string' && homeOk(p.house);
  const homeOk = h => h === 'main' ? !!owner() : homes.byId.has(h);
  async function signOut() {
    await net.signOut(); A.online = false; A.profile = null; A.ready = false; chip.hidden = true; chat.hidden = true; chatLog.replaceChildren();
    onSignedOut && onSignedOut(); showWelcome();
  }
  net.onUser(u => {                                                   // sign-in finished (popup / guest) or an earlier session was restored
    if (u && !A.ready && !A.starting) { A.starting = true; afterSignIn().finally(() => { A.starting = false; }); }
  });

  async function start() {
    const u = await net.init();
    if (u) return;                                                    // net.onUser fires afterSignIn
    let solo = false; try { solo = localStorage.getItem(MODE_KEY) === 'solo'; } catch (_) {}
    /* a solo player whose page the system just threw away did not choose to leave: carry on without asking again */
    if (solo && net.mode !== 'failed' && shouldResumeSolo && shouldResumeSolo()) { startSolo(); return; }
    if (solo && net.mode !== 'failed') { showWelcome(); return; }     // returning solo players still see the card once per visit: one click, and it is clear that nobody sees them
    showWelcome();
  }

  /* ---------------------------------------------------------------- owners: shared clock ---------------------------------------------------------------- */
  function ownerClockUi(box, getState) {
    if (!box) return () => {};
    const sel = box.querySelector('select'), hour = box.querySelector('input'), btn = box.querySelector('button'), msg = box.querySelector('.msg');
    const refresh = () => { box.hidden = !(A.online && owner()); };
    btn.addEventListener('click', async () => {
      try { const s = getState(); const h = hour.value === '' ? s.hour : Math.min(23.99, Math.max(0, parseFloat(hour.value))); await onWorldEdit({ dayMinutes: parseInt(sel.value, 10), hour: h }); msg.textContent = 'Everyone now shares this clock.'; }
      catch (e) { msg.textContent = describeError(e); }
    });
    return refresh;
  }

  return {
    start, openProfile, signOut, addChatLine, openChat, closeChat, renderChip, ownerClockUi,
    get online() { return A.online; }, get profile() { return A.profile; }, get ready() { return A.ready; }, get busy() { return !sheet.hidden || !chatForm.hidden; },
    onReady(cb) { readyCbs.push(cb); if (A.ready) cb({ online: A.online, profile: A.profile }); },
    setProfileLocal(p) { A.profile = Object.assign({}, A.profile, p); }
  };
}
