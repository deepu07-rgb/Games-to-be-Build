// Which key does what. Every action can be changed by the player; the choice is saved with the other settings.
import { h, fill, btn, sheet } from './ui.js';
// [id, label, first key, second key, when it is used]. Two actions may share a key only if they are never used at the same moment
const L = [
  ['Batting', [['ground', 'Play along the ground', 'KeyJ', 'Space', 'bat'], ['loft', 'Hit over the top', 'KeyK', '', 'bat'], ['block', 'Block', 'KeyL', '', 'bat'], ['hold', 'Hold to loft a named shot', 'ShiftLeft', 'ShiftRight', 'bat'], ['drive', 'Drive', 'KeyU', '', 'bat'], ['cut', 'Cut (square cut, late cut)', 'KeyI', '', 'bat'], ['pull', 'Pull and hook', 'KeyO', '', 'bat'], ['flick', 'Flick and glance', 'KeyY', '', 'bat'], ['sweep', 'Sweep', 'KeyH', '', 'bat'], ['reverse', 'Reverse sweep', 'KeyN', '', 'bat'], ['scoop', 'Ramp and scoop', 'KeyM', '', 'bat'], ['style', 'Change batting style', 'KeyT', '', 'bat'], ['adv', 'Step out to a spinner', 'KeyE', '', 'bat'], ['view', 'Change the batting camera', 'KeyV', '', 'bat']]],
  ['Running', [['run', 'Run', 'KeyR', 'Space', 'run'], ['back', 'Send your partner back', 'KeyC', '', 'run']]],
  ['Aiming, and moving the bowling marker', [['up', 'Up', 'ArrowUp', 'KeyW', 'aim'], ['down', 'Down', 'ArrowDown', 'KeyS', 'aim'], ['left', 'Left', 'ArrowLeft', 'KeyA', 'aim'], ['right', 'Right', 'ArrowRight', 'KeyD', 'aim']]],
  ['Bowling', [['bowl', 'Run in, then release', 'Space', 'Enter', 'bowl'], ...[1, 2, 3, 4, 5, 6, 7, 8].map(i => ['ball' + i, 'Delivery ' + i, 'Digit' + i, 'Numpad' + i, 'bowl']), ['side', 'Over or round the wicket', 'KeyB', '', 'bowl'], ['field', 'Set the field', 'KeyF', '', 'bowl'], ['nextField', 'Next field setting', 'KeyG', '', 'bowl'], ['throwB', 'Throw to the bowler’s end', 'KeyQ', '', 'throw'], ['throwK', 'Throw to the keeper’s end', 'KeyE', '', 'throw']]],
  ['Any time', [['skip', 'Skip a replay or celebration', 'Space', 'Enter', 'skip'], ['card', 'Scorecard', 'Tab', '', 'any'], ['pause', 'Pause', 'Escape', 'KeyP', 'any']]]
];
const ALL = L.flatMap(g => g[1]), BY = Object.fromEntries(ALL.map(a => [a[0], a]));
const clash = (a, b) => a === b || a === 'any' || b === 'any' || (a === 'aim' && /bat|bowl/.test(b)) || (b === 'aim' && /bat|bowl/.test(a));
export const MOUSE = [[0, 'Left click'], [2, 'Right click'], [1, 'Middle click']], MOUSE_DEF = { 0: 'ground', 2: 'loft', 1: 'block' };
export const defaults = () => Object.fromEntries(ALL.map(([id, , a, b]) => [id, [a, b]]));
export const bound = set => ({ ...defaults(), ...(set.keys || {}) });
const NAMES = { Space: 'Space', Enter: 'Enter', Escape: 'Esc', ArrowUp: '↑', ArrowDown: '↓', ArrowLeft: '←', ArrowRight: '→', ShiftLeft: 'Left Shift', ShiftRight: 'Right Shift', ControlLeft: 'Left Ctrl', ControlRight: 'Right Ctrl', AltLeft: 'Left Alt', AltRight: 'Right Alt', Backspace: 'Backspace', Tab: 'Tab', CapsLock: 'Caps Lock', Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Semicolon: ';', Quote: '\'', Comma: ',', Period: '.', Slash: '/', Backslash: '\\', Backquote: '`' };
let layout = null; navigator.keyboard?.getLayoutMap?.().then(m => { layout = m; }, () => { });
export const keyName = c => !c ? '' : NAMES[c] && !(layout?.has(c)) ? NAMES[c] : layout?.get(c)?.toUpperCase() || NAMES[c] || c.replace(/^Key|^Digit/, '').replace(/^Numpad/, 'Num ');
export const label = (set, id) => { const b = bound(set)[id] || []; return keyName(b[0] || b[1]); };
// the actions a key stands for, in the order given
export const actions = (set, code) => { const b = bound(set); return ALL.filter(a => b[a[0]].includes(code)).map(a => a[0]); };
export const held = (set, keys, id) => bound(set)[id].some(c => c && keys[c]);

// the screen where keys are chosen
export function keysBody(app) {
  const box = h('div.form.keys'), set = app.set; let note = ''; const save = b => { set.keys = b; app.saveSet(); };
  const ask = (id, slot) => {
    const a = BY[id]; const end = () => { removeEventListener('keydown', on, true); w.remove(); draw(`${id}-${slot}`); };
    const on = e => { e.preventDefault(); e.stopPropagation(); const c = e.code; if (!c) return; if (c !== 'Escape' || id === 'pause') { const b = JSON.parse(JSON.stringify(bound(set))); let took = null; for (const o of ALL) if (clash(o[4], a[4])) b[o[0]] = b[o[0]].map((k, i) => { if (k === c && !(o[0] === id && i === slot)) { if (o[0] !== id) took = o; return ''; } return k; }); b[id][slot] = c; note = took ? `${keyName(c)} was used for “${took[1]}”. It now does “${a[1]}”${b[took[0]].some(Boolean) ? '' : `, and “${took[1]}” has no key`}.` : ''; save(b); } end(); };
    const w = sheet(app.root, a[1], h('div.ctr', h('p.lead', 'Press the key you want to use'), h('p.mut', id === 'pause' ? 'Any key works.' : 'Esc leaves it as it was.')), { close: end, foot: [btn('Clear this key', () => { const b = bound(set); b[id] = [...b[id]]; b[id][slot] = ''; note = ''; save(b); end(); }), btn('Cancel', end)] }); w.classList.add('top2'); addEventListener('keydown', on, true);
  };
  const draw = foc => {
    const b = bound(set), none = ALL.filter(a => !b[a[0]].some(Boolean)); const key = (id, i) => h('button.key', { type: 'button', id: `k-${id}-${i}`, 'aria-label': `${BY[id][1]}, ${i ? 'second' : 'first'} key: ${keyName(b[id][i]) || 'not set'}`, class: b[id][i] ? '' : 'no', onclick: () => ask(id, i) }, keyName(b[id][i]) || '–');
    fill(box, h('p.mut', 'Choose a box, then press the new key. Each action can have two keys.'), note ? h('p.warn', { role: 'status' }, note) : null, none.length ? h('p.warn', `No key set for: ${none.map(a => a[1]).join(', ')}.`) : null, L.map(([t, l]) => h('section', h('h3', t), l.map(([id, n]) => h('div.kr', h('span', n), key(id, 0), key(id, 1))))), h('section', h('h3', 'Mouse, when batting'), MOUSE.map(([m, n]) => h('div.kr.mo', h('span', n), h('select', { id: 'm' + m, 'aria-label': n, onchange: e => { set.mouse = { ...MOUSE_DEF, ...(set.mouse || {}), [m]: e.target.value }; app.saveSet(); } }, L[0][1].filter(a => a[0] !== 'hold').map(([id, nm]) => h('option', { value: id, selected: ({ ...MOUSE_DEF, ...(set.mouse || {}) })[m] === id }, nm)))))), h('div.inl', btn('Put every key back to normal', () => { delete set.keys; delete set.mouse; note = 'All keys are back to normal.'; app.saveSet(); draw(); })));
    if (foc) box.querySelector('#k-' + foc)?.focus({ preventScroll: true });
  }; draw(); return box;
}
