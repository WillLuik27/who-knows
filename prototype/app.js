{
const $ = s => document.querySelector(s), view = $('#view'), toastEl = $('#toast');
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => '&#' + c.charCodeAt() + ';');
const KEY = 'whoknows1', cap = 280;
const still = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

// ---------- data ----------
const QS = Object.entries(RAW).flatMap(([t, txt]) => txt.trim().split('\n').map(l => {
  const [sub, asp, who, when, q, d] = l.split('|');
  return { id: t + ':' + q, t, sub, asp, who, when, q, d };
}));
const byId = id => QS.find(q => q.id === id);
const uniq = a => [...new Set(a)];
const subsOf = t => uniq(QS.filter(q => q.t === t).map(q => q.sub));
const plain = t => TOPICS[t].n.replace('\u00ad', '');
const HOW = ['Did it myself', 'Second-hand', 'Best guess'];
const WHEN = ['No rush', 'This week', 'Day or two'];

const fresh = () => ({
  v: 2, tab: 'answer', path: [], off: 0, deck: null, ans: {}, skip: {}, k: {}, love: [], name: '', at: '', other: false, place: '',
  friends: PEOPLE.filter(p => p.f).map(p => p.n), req: [], com: null, all: false,
  qtab: 'ask', draft: { q: '', w: 0, key: null }, open: null, play: false, filt: '', wrote: '', how: 0,
  asks: [{ id: 'ex', ex: true, q: "What's the best mofongo near Old San Juan?", w: 0, key: 'travel/San Juan', ans: [
    { p: 'Felix', how: 0, text: "El Jibarito on Calle Sol. Get it stuffed with shrimp in garlic sauce. It's loud and plain, which is the point." },
    { p: 'Jo', how: 2, text: 'The airport. Never leave the airport.' }] }]
});
let S = fresh(), moved = false;
const save = () => { try { localStorage.setItem(KEY, JSON.stringify(S)); } catch {} };

// ---------- matching ----------
// Interest score: what someone told us, plus what they answered, what helped, and what they skipped.
const bump = (q, n) => { S.k[q.t] = (S.k[q.t] || 0) + n / 2; S.k[q.t + '/' + q.sub] = (S.k[q.t + '/' + q.sub] || 0) + n; };
const aff = k => (S.k[k] || 0) + (S.love.includes(k) ? 4 : 0);
const left = (p = []) => QS.filter(q => S.friends.includes(q.who) && !S.ans[q.id] && !S.skip[q.id] && (!p[0] || q.t === p[0]) && (!p[1] || q.sub === p[1]) && (!p[2] || q.asp === p[2]));
function options() {
  const [t, sub] = S.path, f = !t ? 't' : !sub ? 'sub' : 'asp';
  const pool = left(S.path), all = uniq(pool.map(q => q[f]));
  const order = !t ? Object.keys(TOPICS).filter(k => all.includes(k)) : all;
  return order.map((v, i) => ({ v, i, c: pool.filter(q => q[f] === v).length, a: aff(!t ? v : !sub ? t + '/' + v : '-') })).sort((a, b) => b.a - a.a || a.i - b.i);
}
function nextQ() {
  const D = S.deck, p = D.path, wild = D.n % 4 === 2;
  let pool = left();
  if (wild) { const w = pool.filter(q => q.t !== p[0] && !(q.t in S.k)); if (w.length) pool = w; }
  else if (p[0]) { const near = pool.filter(q => q.t === p[0]); if (near.length) pool = near; }
  if (!pool.length) { D.id = null; return; }
  const score = q => (wild ? 0 : (q.asp === p[2] && q.sub === p[1] ? 60 : 0) + (q.sub === p[1] ? 30 : 0) + aff(q.t + '/' + q.sub) * 2 + aff(q.t)) + Math.random() * (p[0] && !wild ? 1 : 6);
  const q = pool.map(q => [score(q), q]).sort((a, b) => b[0] - a[0])[0][1], s = q.t + '/' + q.sub;
  D.id = q.id; D.n++; D.mode = 'card';
  D.why = wild && q.t !== p[0] ? "A wildcard. Now and then we'll try something new, to learn what else you know."
    : Object.keys(S.ans).some(i => S.ans[i].react === 'up' && byId(i)?.sub === q.sub) ? `Picked for you because your last answer about ${q.sub} got a thumbs up.`
    : S.love.includes(s) || S.love.includes(q.t) ? `Picked for you because you said you know ${S.love.includes(s) ? q.sub : plain(q.t).toLowerCase()}.`
    : p[2] && q.asp !== p[2] || p[1] && q.sub !== p[1] ? `Close to what you picked: ${q.sub}, ${q.asp.toLowerCase()}.`
    : p[0] ? `You picked ${q.sub === p[1] ? q.sub : plain(q.t).toLowerCase()}.` : 'A surprise, like you asked. Skip it if it isn\'t your thing.';
}
const words = s => (s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').match(/[a-z0-9]{3,}/g) || []);
const STOP = new Set(words('the and for with what where which when how who why does did are you your can could should would have has that this there from about best good get into just like really need know most any one two first time people place somewhere someone'));
const BAGS = {};
for (const q of QS) (BAGS[q.t + '/' + q.sub] ??= {}, words(q.q).forEach(w => STOP.has(w) || (BAGS[q.t + '/' + q.sub][w] = 1)));
for (const k in HINTS) { BAGS[k] ??= {}; words(HINTS[k] + ' ' + k.split('/')[1]).forEach(w => BAGS[k][w] = k.endsWith('/') ? 2 : 4); }
function guess(text) {
  const ws = uniq(words(text)).filter(w => !STOP.has(w));
  const r = Object.entries(BAGS).map(([k, b]) => [k, ws.reduce((n, w) => n + (b[w] || (w.endsWith('s') && b[w.slice(0, -1)]) || 0), 0)]).sort((a, b) => b[1] - a[1])[0];
  return r[1] >= 2 ? r[0] : null;
}
// ---------- pieces ----------
const G = (tag, cls, attrs, html) => `<${tag} class="g ${cls}" ${attrs}><span class="lip"></span>${html}</${tag}>`;
const icon = (t, z = 26) => { const p = t ? TOPICS[t].pal : HOME_PAL; return `<svg class="ic" width="${z}" height="${z}" viewBox="0 0 100 100" aria-hidden="true"><circle cx="50" cy="50" r="50" fill="${p[2]}"/><g color="${p[3]}"><use href="#m-${t || 'who'}"/></g><circle cx="50" cy="50" r="50" fill="url(#sh)"/></svg>`; };
const AV = ['#ff9f7a', '#ffd15c', '#8fd9c4', '#9cc7ff', '#ffadc4', '#c9dd6b', '#f0b98a'];
const av = n => `<span class="av" style="background:${AV[[...n].reduce((a, c) => a + c.charCodeAt(), 0) % 7]}" aria-hidden="true">${esc([...n][0] || '?')}</span>`;
const who = (n, sub) => `<div class="who">${av(n)}<div><b>${esc(n)}</b><span class="sm soft">${esc(sub)}</span></div></div>`;
const tick = '<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 10.500l4 4 8-9"/></svg>';
const back = (a, l) => G('button', 'round', `data-a="${a}" aria-label="${l}"`, '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="currentColor" stroke-width="2.400" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M13.500 4.500L7 11l6.500 6.500"/></svg>');
const seg = (a, opts, cur, name) => `role="group" aria-label="${name}">` + opts.map(([v, l]) => `<button data-a="${a}" data-v="${v}" aria-pressed="${v == cur}">${l}</button>`).join('');
const BUB = { 1: [[64, 18, 14]], 2: [[56, 0, 2], [50, 47, 50]], 3: [[52, 0, 0], [44, 56, 12], [48, 24, 57]], 4: [[48, 0, 0], [42, 56, 5], [42, 3, 52], [46, 51, 51]], 5: [[48, 0, 0], [42, 56, 4], [42, 1, 51], [46, 51, 49], [37, 30, 90]] };
const keyName = k => { if (!k) return 'Anything'; const [t, s] = k.split('/'); return s || plain(t); };
const person = n => PEOPLE.find(p => p.n === n);
const place = p => p.at === 'Everywhere' ? 'On the move' : p.at;
const HID = `<span class="av hid" aria-hidden="true"><svg width="24" height="24" viewBox="0 0 24 24" fill="currentColor"><circle cx="12" cy="8.500" r="4.200"/><path d="M4 20.500c.6-4.600 3.700-6.800 8-6.800s7.400 2.200 8 6.800z"/></svg></span>`;
const anon = sub => `<div class="who">${HID}<div><b>A friend</b><span class="sm soft">${esc(sub)}</span></div></div>`;
const thumb = (z = 24) => `<svg class="ic" width="${z}" height="${z}" viewBox="0 0 24 24" fill="#ffc04d" stroke="#6b3d00" stroke-width="1.500" stroke-linejoin="round" aria-hidden="true"><path d="M7 10.500L11.200 2.500c1.900 0 3.100 1.500 2.700 3.300L13.200 9.500h5.600a2.200 2.200 0 0 1 2.100 2.800l-2 7a2.200 2.200 0 0 1-2.100 1.700H7z"/><rect x="2.500" y="10.500" width="4.500" height="10.500" rx="1.300"/></svg>`;
const troll = (z = 24) => `<svg class="ic" width="${z}" height="${z}" viewBox="0 0 32 32" aria-hidden="true"><path d="M8 13L1 9.500l2 8.500 6 2zM24 13l7-3.500-2 8.500-6 2z" fill="#6fa35a"/><path d="M9.500 9L8 2l6 4.500zM22.500 9L24 2l-6 4.500z" fill="#f3e2bd"/><path d="M16 5.500c6.600 0 10 4.700 10 11S22 29 16 29 6 22.800 6 16.500s3.400-11 10-11z" fill="#8cc474"/><path d="M9.500 11.500l4.500 1.800M22.500 11.500L18 13.300" stroke="#24401c" stroke-width="1.800" stroke-linecap="round"/><circle cx="12" cy="15.300" r="1.500" fill="#24401c"/><circle cx="20" cy="15.300" r="1.500" fill="#24401c"/><ellipse cx="16" cy="18.800" rx="3.300" ry="2.500" fill="#5f9150"/><path d="M11.500 24.300l1-3 1.400 3.300zM20.500 24.300l-1-3-1.400 3.300z" fill="#fff"/><path d="M10 23.500c3.700 2.500 8.300 2.500 12 0" fill="none" stroke="#24401c" stroke-width="1.700" stroke-linecap="round"/></svg>`;
const REACT = { up: ['Thumbs up', thumb], troll: ['Troll', troll] };
const count = r => Object.values(S.ans).filter(x => x.react === r).length;

// ---------- answer ----------
function answerView() {
  if (S.deck) return deckView();
  const [t, sub] = S.path, opts = options();
  const page = opts.length > 5 ? Array.from({ length: Math.min(5, opts.length - S.off) }, (_, i) => opts[S.off + i]) : opts;
  const head = !t ? `<div class="top brand">${icon(null, 30)}Who Knows</div><h1 tabindex="-1">What do you feel like answering?</h1>`
    : `<div class="top">${back('up', 'Back')}<div class="crumbs">${S.path.map((p, i) => G('button', 'chip', `data-a="crumb" data-v="${i}" aria-label="Change ${esc(i ? p : plain(p))}"`, (i ? '' : icon(p, 22)) + esc(i ? p : plain(p)))).join('')}</div></div><h1 tabindex="-1">${!sub ? TOPICS[t].l2 : `What about ${esc(sub)}?`}</h1>`;
  if (!opts.length) return head + G('div', 'p', 'style="margin-top:22px"', `<h2>That's everything here</h2><p>You've been through everything your friends asked here.</p><button class="link" data-a="crumb" data-v="0">Pick another topic</button>`);
  const pos = BUB[page.length];
  // each bubble and its rings share a drift; ring speeds differ so they never pulse together
  const place = ([d, x, y], i) => `width:calc(var(--u)*${d});height:calc(var(--u)*${d});left:calc(var(--u)*${x});top:calc(var(--u)*${y});--pd:${i * 55}ms;--dt:${[10, 12.5, 11, 14, 9][i]}s;--dd:${-i * 2.7}s;--rt:${[13, 17, 15, 19, 11][i]}s`;
  return head + `<div class="field" style="height:calc(var(--u)*${Math.max(...pos.map(b => b[0] + b[2]))})">` + page.map((o, i) => `<span class="rings" aria-hidden="true" style="${place(pos[i], i)}"><i></i><i></i><i></i></span>`).join('') + page.map((o, i) => {
    const [d] = pos[i];
    return G('button', `bub ${d > 47 ? 'big' : d < 40 ? 'tiny' : ''}`, `data-a="pick" data-v="${esc(o.v)}" style="${place(pos[i], i)}"`,
      (t ? '' : icon(o.v, d > 47 ? 38 : 28)) + `<span class="lab">${esc(t ? o.v : TOPICS[o.v].n)}</span><span class="sm soft">${o.c} waiting</span>`);
  }).join('') + `</div><div class="acts">${opts.length > 5 ? G('button', 'chip', 'data-a="else"', 'Something else') : ''}${G('button', 'chip', 'data-a="any"', t ? 'Just pick one for me' : 'Surprise me')}</div>`;
}
function deckView() {
  const D = S.deck, q = D.id && byId(D.id);
  const crumbs = `<div class="top">${back(D.mode === 'write' ? 'unwrite' : 'undeck', 'Back')}<div class="crumbs">${q ? G('span', 'chip', '', icon(q.t, 22) + esc(q.sub)) + G('span', 'chip', '', esc(q.asp)) : ''}</div></div>`;
  if (!q) return crumbs + G('div', 'p card', '', `<h1 tabindex="-1">You've cleared the lot</h1><p style="margin:12px 0 16px">That was everything your friends have asked. Add more friends in Community to get more.</p>`);
  if (D.mode === 'sent') {
    const r = S.ans[q.id], hot = r.read ? 'style="animation:none"' : '';
    return crumbs + G('div', 'p card', hot, (r.read ? who(q.who, 'Asked this one') : anon('Hasn\'t read it yet'))
      + `<h1 class="q" tabindex="-1">${!r.read ? 'Answer sent' : !r.react ? `It was ${esc(q.who)}` : r.react === 'up' ? `${esc(q.who)} gave you a thumbs up` : `${esc(q.who)} called you a troll`}</h1>${r.react ? `<div style="margin:2px 0 12px">${REACT[r.react][1](64)}</div>` : ''}<p class="ans">${esc(r.text)}</p><p class="why">${r.read ? 'You can both see each other now.' : "You'll find out which friend asked once they read it."}</p>`)
      + `<div class="duo">${G('button', 'btn', 'data-a="undeck"', 'New topic')}<button class="btn go" data-a="next">Next question</button></div>`;
  }
  if (D.mode === 'write') return crumbs + G('div', 'p card', '', `${anon(q.when)}<h1 class="q" tabindex="-1" style="font-size:23px">${esc(q.q)}</h1>
    <div class="col"><div><div class="row"><label for="wText">Your answer</label><span class="sm soft" id="cnt">${cap - S.wrote.length}</span></div><textarea id="wText" rows="4" maxlength="${cap}" placeholder="Write it like you'd text a friend">${esc(S.wrote)}</textarea></div>
    <div><p class="lbl">How do you know?</p><div class="seg in" ${seg('how', HOW.map((h, i) => [i, h]), S.how, 'How do you know')}</div></div></div>`)
    + `<div class="col"><button class="btn go" id="send" data-a="send" ${S.wrote.trim().length < 2 ? 'disabled' : ''}>Send answer</button></div>`;
  return crumbs + `<div class="stack">${G('div', 'under', '', '')}` + G('article', 'p card', 'id="qcard"', `${anon(q.when)}<h1 class="q" tabindex="-1">${esc(q.q)}</h1><p class="why">${esc(D.why)}</p>`)
    + `</div><div class="duo">${G('button', 'btn', 'data-a="skip"', 'Skip')}<button class="btn go" data-a="write">I know this</button></div>`;
}

// ---------- question ----------
function questionView() {
  if (S.open) return threadView();
  const D = S.draft, n = S.friends.length;
  const top = `<div class="top">${`<div class="g seg" style="width:100%" ` + seg('qtab', [['ask', 'Ask'], ['yours', `Yours (${S.asks.length})`]], S.qtab, 'Question views').replace('>', '><span class="lip"></span>')}</div></div>`;
  if (S.qtab === 'yours') return top + `<h1 tabindex="-1">Your questions</h1><div class="col">` + [...S.asks].reverse().map(a => {
    const nu = a.ans.filter(r => !r.read).length, c = a.ans.length;
    return G('button', 'p item', `data-a="open" data-v="${a.id}"`, `<span class="q m" style="display:block">${esc(a.q)}</span><span class="row"><span class="sm soft">${nu ? `${nu} new answer${nu > 1 ? 's' : ''}` : c ? `${c} answer${c > 1 ? 's' : ''}` : 'Waiting for your friends'}${a.ex ? ', example' : ''}</span>${a.key ? icon(a.key.split('/')[0], 26) : ''}</span>`);
  }).join('') + '</div>';
  if (!n) return top + `<h1 tabindex="-1">Ask your friends anything</h1>` + G('div', 'p', 'style="margin-top:18px"', `<h2>You need a friend first</h2><p>Questions here only go to your friends.</p><button class="link" data-a="tab" data-v="community">Find people</button>`);
  return top + `<h1 tabindex="-1">Ask your friends anything</h1>` + G('div', 'p', 'style="margin-top:18px"', `<textarea id="aText" aria-label="Your question" rows="4" maxlength="140" placeholder="The thing you'd feel silly asking out loud">${esc(D.q)}</textarea>
    <div class="col"><div><p class="lbl">When do you need it?</p><div class="seg in" ${seg('when', WHEN.map((w, i) => [i, w]), D.w, 'When do you need it')}</div></div></div>
    <p class="why">Goes to ${n === 1 ? 'your one friend' : `all ${n} of your friends`}, without your name. Whoever answers finds out it was you once you read their answer.</p>`)
    + `<div class="col"><button class="btn go" id="find1" data-a="ask" ${D.q.trim().length < 6 ? 'disabled' : ''}>Ask my friends</button></div>`;
}
function answerCard(r, i) {
  if (!r.read) return G('article', 'p', '', `${anon('Answered your question')}<p style="margin-top:14px">Once you open this, they'll know you asked.</p><button class="btn go" style="margin-top:14px" data-a="read" data-v="${i}">Read the answer</button>`);
  const p = r.react && person(r.p);
  return G('article', 'p', '', `${p ? who(p.n, place(p)) : anon(HOW[r.how])}<p class="ans" style="margin-top:14px">${esc(r.text)}</p>${p ? `<p class="sm soft" style="margin-top:6px">${HOW[r.how]}</p>` : ''}
    <p class="lbl" style="margin:16px 0 8px">${p ? 'Your reaction' : 'React to see who wrote it'}</p><div class="rx">${Object.entries(REACT).map(([k, [l, f]]) => `<button class="pick" data-a="react" data-v="${i}:${k}" aria-pressed="${r.react === k}">${f(28)}${l}</button>`).join('')}</div>`);
}
function threadView() {
  const a = S.asks.find(x => x.id === S.open); if (!a) { S.open = null; return questionView(); }
  const top = `<div class="top">${back('close', 'Back')}<div class="crumbs">${a.key ? G('span', 'chip', '', icon(a.key.split('/')[0], 22) + esc(keyName(a.key))) : ''}</div></div>`;
  let h = top + `<h1 tabindex="-1" style="font-size:28px">${esc(a.q)}</h1><p style="margin-top:8px;font-weight:500">${WHEN[a.w]}</p><div class="col">` + a.ans.map(answerCard).join('');
  const more = S.friends.some(n => !a.ans.some(r => r.p === n));
  if (S.play) h += G('div', 'p', '', `<h2>You're one of your friends now</h2><p class="soft">Hand your phone to someone, or answer it yourself. We'll pick which friend it came from.</p><div class="col"><div><div class="row"><label for="wText">Your answer</label><span class="sm soft" id="cnt">${cap - S.wrote.length}</span></div><textarea id="wText" rows="4" maxlength="${cap}" placeholder="Write it like you'd text a friend">${esc(S.wrote)}</textarea></div>
    <div><p class="lbl">How do you know?</p><div class="seg in" ${seg('how', HOW.map((x, i) => [i, x]), S.how, 'How do you know')}</div></div><button class="btn go" id="send" data-a="reply" ${S.wrote.trim().length < 2 ? 'disabled' : ''}>Send answer</button></div>`);
  else if (more) h += G('div', 'p', '', `<h2>${a.ans.length ? 'Still open to your friends' : 'Your friends have it'}</h2><p>${a.ans.length ? 'More answers will show up here.' : "They can't see it's from you. Answers will show up here."}</p><div class="why"><p>In this prototype your friends are samples, so no reply will come by itself.</p><button class="link" data-a="play">Answer as a friend</button></div>`);
  return h + '</div>';
}

// ---------- community ----------
const tally = (up, tr) => `<span class="tly"><span>${thumb(17)}<span class="vh">Thumbs up: </span>${up}</span><span>${troll(19)}<span class="vh">Trolls: </span>${tr}</span></span>`;
const befriend = n => S.friends.includes(n) ? '' : `<button class="pick" data-a="add" data-v="${esc(n)}" aria-label="${S.req.includes(n) ? 'Cancel request to' : 'Add'} ${esc(n)}" aria-pressed="${S.req.includes(n)}">${S.req.includes(n) ? 'Requested' : 'Add'}</button>`;
const row = p => `<div class="prow"><button class="pop" data-a="see" data-v="${esc(p.n)}">${av(p.n)}<span><b>${esc(p.n)}</b><span class="sm soft">${esc(place(p))}</span>${tally(p.up, p.tr)}</span></button>${befriend(p.n)}</div>`;
function peopleList() {
  const f = words(S.filt), typed = S.filt.trim(), hit = p => f.length ? f.every(w => words([p.n, p.at, p.b, ...p.s].join(' ')).some(x => x.startsWith(w))) : !typed || p.n.toLowerCase().startsWith(typed.toLowerCase());
  const l = PEOPLE.filter(hit), mine = l.filter(p => S.friends.includes(p.n)), rest = l.filter(p => !S.friends.includes(p.n));
  if (!l.length) return G('div', 'p', '', `<h2>Nobody by that name</h2><p class="soft">Try a first name, a city, or something they'd know about.</p>`);
  const few = !typed && !S.all && mine.length > 5;
  return (mine.length ? G('section', 'p', '', `<h2>Your friends${typed ? '' : ` (${mine.length})`}</h2>${(few ? mine.slice(0, 5) : mine).map(row).join('')}${few ? `<button class="link" data-a="all">Show all ${mine.length}</button>` : ''}`) : '')
    + (rest.length ? G('section', 'p', '', `<h2>${typed ? 'Not friends yet' : 'People to add'}</h2>${rest.map(row).join('')}`) : '');
}
function communityView() {
  if (S.com === 'me') return profileView();
  const p = S.com && person(S.com);
  if (p) {
    const mine = S.friends.includes(p.n), rq = S.req.includes(p.n);
    return `<div class="top">${back('uncom', 'Back')}</div>` + G('div', 'p card', 'style="text-align:center;padding-top:28px"', `<div style="display:grid;justify-items:center;zoom:1.9">${av(p.n)}</div><h1 tabindex="-1" style="margin-top:16px">${esc(p.n)}</h1><p class="soft" style="margin-top:4px">${esc(place(p))}</p><p style="margin-top:12px">${esc(p.b)}</p>
      <div class="stats two">${stat(thumb(34), p.up, 'thumbs up')}${stat(troll(38), p.tr, 'trolls')}</div><p class="why" style="text-align:start">Knows about ${esc(p.s.join(', '))}</p>`)
      + `<div class="col">${mine ? G('button', 'btn', `data-a="drop" data-v="${esc(p.n)}"`, 'Remove friend') : rq ? G('button', 'btn', `data-a="add" data-v="${esc(p.n)}"`, 'Cancel request') : `<button class="btn go" data-a="add" data-v="${esc(p.n)}">Add friend</button>`}</div>`;
  }
  return `<div class="row"><h1 tabindex="-1">Community</h1><button class="mebtn" data-a="see" data-v="me" aria-label="Your profile">${S.name ? av(S.name) : HID}</button></div>
    <div class="col"><input id="find" type="search" aria-label="Search people" placeholder="Search people" value="${esc(S.filt)}"><div class="col" id="done" style="margin:0">${peopleList()}</div></div>`;
}
const stat = (i, n, l) => `<div>${i}<b>${n}</b><span class="sm soft">${l}</span></div>`;

// ---------- profile ----------
// places someone typed in themselves: picked travel spots that aren't in the sample list
const myPlaces = () => S.love.filter(k => k.startsWith('travel/') && !subsOf('travel').includes(k.slice(7))).map(k => k.slice(7));
function profileView() {
  const A = Object.entries(S.ans);
  const ks = uniq([...Object.keys(S.k), ...S.love]).filter(k => (k.includes('/') || S.love.includes(k)) && aff(k) > 0).sort((a, b) => aff(b) - aff(a)).slice(0, 6), max = Math.max(10, ...ks.map(aff));
  const pick = (k, l) => `<button class="pick" data-a="love" data-v="${esc(k)}" aria-pressed="${S.love.includes(k)}">${esc(l)}</button>`;
  return `<div class="top">${back('uncom', 'Back to Community')}</div><h1 tabindex="-1" style="margin:4px 0 18px">${S.name ? esc(S.name) : 'You'}</h1><div class="col" style="margin:0">`
    + G('div', 'p', '', `<div class="me">${av(S.name || 'You')}<div class="col" style="margin:0;gap:8px"><input id="pName" aria-label="Your first name" placeholder="Your first name" maxlength="24" value="${esc(S.name)}"><input id="pAt" aria-label="Where you live" placeholder="Where you live" maxlength="40" value="${esc(S.at)}"></div></div>`)
    + G('div', 'p stats two', 'style="margin:0"', stat(thumb(34), count('up'), 'thumbs up') + stat(troll(38), count('troll'), 'trolls'))
    + G('div', 'p', '', `<h2>What we think you know</h2>${ks.length ? ks.map(k => { const [t, s] = k.split('/'); return `<div class="bar"><span class="tag">${esc(s || plain(t))}</span><div><i style="width:${Math.max(8, aff(k) / max * 100)}%;background:${TOPICS[t].pal[2]}"></i></div></div>`; }).join('') + '<p class="sm soft" style="margin-top:14px">Grows when you answer, more with a thumbs up, and shrinks when you skip.</p>' : '<p class="soft">Nothing yet. Answer or skip a few questions, or tell us below.</p>'}`)
    + G('div', 'p', '', `<h2 style="margin-bottom:4px">Tell us what you love talking about</h2><p class="sm soft" style="margin-bottom:12px">These options will get more specific as we get to know you.</p><div class="picks">${Object.keys(TOPICS).map(t => pick(t, plain(t))).join('')}</div><h2 style="margin-top:20px">Places you know well</h2><div class="picks">${[...subsOf('travel'), ...myPlaces()].map(s => pick('travel/' + s, s)).join('')}<button class="pick" data-a="oplace" aria-expanded="${S.other}" aria-pressed="${S.other}">Other</button></div>${S.other ? `<div style="display:flex;gap:8px;margin-top:12px"><input id="pPlace" aria-label="Another place you know well" placeholder="Type a place" maxlength="40" enterkeyhint="done" value="${esc(S.place)}"><button class="go" id="addP" data-a="addplace" style="flex:none;height:48px;padding:0 20px;border-radius:24px;font-weight:700" ${S.place.trim() ? '' : 'disabled'}>Add</button></div>` : ''}`)
    + (A.length ? G('div', 'p', '', `<h2>Your answers</h2>${A.reverse().slice(0, 12).map(([id, r], i) => `<div style="${i ? 'border-top:1px solid light-dark(rgb(7 36 43/.14),rgb(255 255 255/.16));margin-top:13px;padding-top:13px' : ''}"><p style="font-weight:600">${esc(byId(id)?.q)}</p><p style="overflow-wrap:anywhere">${esc(r.text)}</p><p class="sm soft" style="display:flex;align-items:center;gap:6px;margin-top:4px">${r.react ? REACT[r.react][1](20) + `<span>${REACT[r.react][0]} from ${esc(byId(id)?.who)}</span>` : r.read ? `Read by ${esc(byId(id)?.who)}` : 'Not read yet'}</p></div>`).join('')}`) : '')
    + G('div', 'p', '', `<h2>About this prototype</h2><p class="soft">The people, questions, answers and counts are samples. What you type stays on this device, and nobody else sees it.</p><div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:12px"><claude-share></claude-share><claude-comment></claude-comment></div><button class="link" data-a="reset">Start over</button>`) + '</div>';
}

// ---------- render ----------
const TABS = ['answer', 'question', 'community'];
let last = '';
function paint(t) {
  const p = t ? TOPICS[t].pal : HOME_PAL, b = document.body.style;
  ['--s1', '--s2', '--d', '--m', '--h1', '--h2'].forEach((v, i) => b.setProperty(v, p[i]));
}
function render() {
  const at = [S.tab, S.path, S.off, S.deck?.id, S.deck?.mode, S.qtab, S.open, S.play, S.com].join('|'), same = at === last;
  const y = view.scrollTop, f = same && document.activeElement?.dataset?.a ? [document.activeElement.dataset.a, document.activeElement.dataset.v] : null;
  view.innerHTML = S.tab === 'answer' ? answerView() : S.tab === 'question' ? questionView() : communityView();
  const th = S.open && S.asks.find(a => a.id === S.open);
  paint(S.tab === 'answer' ? (S.deck ? byId(S.deck.id)?.t : S.path[0]) : S.tab === 'question' ? (th ? th.key : S.qtab === 'ask' ? S.draft.key : null)?.split('/')[0] : null);
  const i = TABS.indexOf(S.tab);
  $('#blob').style.transform = `translateX(${i * 100}%)`;
  document.querySelectorAll('#tabs button').forEach((b, j) => j === i ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current'));
  view.scrollTop = same ? y : 0;
  if (f) [...view.querySelectorAll(`[data-a="${f[0]}"]`)].find(e => e.dataset.v === f[1])?.focus({ preventScroll: true });
  else if (!same && last && moved) view.querySelector('h1')?.focus({ preventScroll: true });
  last = at; save();
  const c = $('#qcard'); if (c) swipe(c);
}
function toast(msg, btns = [], ms = 4200) {
  clearTimeout(toast.t);
  toastEl.innerHTML = `<div>${esc(msg)}${btns.length ? `<div class="tb">${btns.map(b => `<button data-a="${b[0]}" data-v="${esc(b[1])}">${b[2]}</button>`).join('')}</div>` : ''}</div>`;
  toast.t = setTimeout(() => toastEl.innerHTML = '', ms);
}
function swipe(c) {
  let x0 = null, y0, dx = 0;
  c.onpointerdown = e => { x0 = e.clientX; y0 = e.clientY; dx = 0; };
  c.onpointermove = e => {
    if (x0 === null) return; dx = e.clientX - x0;
    if (Math.abs(dx) > 8 && Math.abs(dx) > Math.abs(e.clientY - y0)) { c.setPointerCapture(e.pointerId); c.style.animation = 'none'; c.style.transform = `translateX(${dx}px) rotate(${dx / 26}deg)`; }
  };
  c.onpointerup = c.onpointercancel = e => {
    if (x0 === null) return; x0 = null;
    if (e.type === 'pointerup' && dx < -90) act.skip(); else if (e.type === 'pointerup' && dx > 90) act.write(); else { c.style.transition = 'transform .25s'; c.style.transform = ''; }
  };
}

// ---------- actions ----------
// The background wave rests. Call swell() only when someone else answers or asks: it rolls once and settles.
function swell() {
  if (still()) return;
  document.querySelectorAll('#wave path').forEach((p, i) => p.animate(
    [[0, 0], [-24, -12], [20, 9], [-13, -6], [7, 3], [0, 0]].map(([x, y]) => ({ transform: `translate(${x}px,${y}px)`, easing: 'ease-in-out' })),
    { duration: 8000, delay: [0, 0, 220, 440][i] })); // the first two paths are one hill and its highlight
}
const hush = () => { clearTimeout(toast.t); toastEl.innerHTML = ''; };
const go = () => { S.deck = { path: [...S.path], n: 0, mode: 'card' }; nextQ(); };
// Show news in place if it's on screen, otherwise as a toast. Never redraw under someone who is typing.
const tell = (msg, here) => { save(); if (here && !/^(INPUT|TEXTAREA)$/.test(document.activeElement?.tagName)) render(); else toast(msg); };
// Sample friends read your answer after a moment (that reveals who asked), then react to it.
function deliver(id) {
  const A = S.ans[id], q = byId(id); if (!q) return;
  const here = () => S.tab === 'answer' && S.deck?.mode === 'sent' && S.deck.id === id || S.tab === 'community' && S.com === 'me';
  const react = () => {
    if (S.ans[id] !== A || A.react) return;
    A.react = Object.values(S.ans).filter(x => x.react).length % 3 === 1 ? 'troll' : 'up'; if (A.react === 'up') bump(q, 3);
    tell(A.react === 'up' ? `${q.who} gave your answer a thumbs up.` : `${q.who} called your answer a troll.`, here());
  };
  if (A.read) { setTimeout(react, 3000); return; }
  setTimeout(() => { if (S.ans[id] !== A) return; A.read = true; tell(`${q.who} read your answer. That question was theirs.`, here()); setTimeout(react, 3000); }, 3600);
}
function accept(n) {
  setTimeout(() => {
    if (!S.req.includes(n)) return;
    S.req = S.req.filter(x => x !== n); S.friends = [...S.friends, n]; save(); swell(); // a new friend brings a new question
    toast(`${n} accepted. You're friends now.`);
    if (S.tab === 'community' && S.com !== 'me') { if (document.activeElement?.id === 'find') $('#done').innerHTML = peopleList(); else render(); }
  }, 2600);
}
const act = {
  tab(v) { hush(); if (S.tab === v) { if (v === 'answer') { S.path = []; S.deck = null; S.off = 0; } if (v === 'question') { S.open = null; S.play = false; } if (v === 'community') { S.com = null; S.filt = ''; } } S.tab = v; if (location.hash !== '#' + v) location.hash = v; },
  pick(v) { S.path.push(v); S.off = 0; if (S.path.length === 3 || (S.path.length === 2 && options().length < 2)) go(); },
  up() { S.path.pop(); S.off = 0; }, crumb(v) { S.path = S.path.slice(0, +v); S.off = 0; },
  else() { S.off = S.off + 5 >= options().length ? 0 : S.off + 5; },
  any() { go(); },
  undeck() { hush(); S.path = S.deck.mode === 'sent' ? [] : S.path.slice(0, 2); if (S.path.length === 2 && options().length < 2) S.path.pop(); S.deck = null; S.wrote = ''; },
  write() { hush(); S.deck.mode = 'write'; S.wrote = ''; S.how = 0; render(); $('#wText')?.focus({ preventScroll: true }); return 1; },
  unwrite() { hush(); S.deck.mode = 'card'; }, how(v) { S.how = +v; },
  skip() { const q = byId(S.deck.id); S.skip[q.id] = 1; bump(q, -.5); nextQ(); render(); toast('Skipped. What was it?', [['why', 'k' + q.id, "Don't know it"], ['why', 'i' + q.id, 'Not my thing']], 5000); return 1; },
  why(v) { const q = byId(v.slice(1)); bump(q, v[0] === 'k' ? -1.5 : -3); toast(v[0] === 'k' ? `Got it. Fewer questions about ${q.sub}.` : `Got it. We'll go easy on ${plain(q.t).toLowerCase()}.`, [], 2400); save(); return 1; },
  send() {
    const q = byId(S.deck.id); if (S.wrote.trim().length < 2) return 1;
    S.ans[q.id] = { text: S.wrote.trim(), how: S.how }; bump(q, 2); S.wrote = ''; S.deck.mode = 'sent'; deliver(q.id);
  },
  next() { nextQ(); },
  qtab(v) { S.qtab = v; }, open(v) { S.open = v; S.play = false; S.wrote = ''; }, close() { S.open = null; S.play = false; S.qtab = 'yours'; },
  when(v) { S.draft.w = +v; },
  ask() {
    const D = S.draft; if (D.q.trim().length < 6) return 1;
    const a = { id: 'a' + Date.now(), q: D.q.trim(), w: D.w, key: D.key, ans: [] };
    S.asks.push(a); S.draft = fresh().draft; S.open = a.id; S.play = false; toast('Sent to your friends, without your name.', [], 2800);
  },
  play() { S.play = true; S.wrote = ''; S.how = 0; },
  reply() {
    const a = S.asks.find(x => x.id === S.open); if (S.wrote.trim().length < 2) return 1;
    const l = S.friends.filter(n => !a.ans.some(r => r.p === n)); if (!l.length) return;
    a.ans.push({ p: l[Math.floor(Math.random() * l.length)], how: S.how, text: S.wrote.trim() }); S.wrote = ''; S.play = false; swell();
  },
  read(v) { S.asks.find(x => x.id === S.open).ans[v].read = true; },
  react(v) { const [i, r] = v.split(':'); S.asks.find(x => x.id === S.open).ans[i].react = r; },
  see(v) { S.com = v; }, uncom() { S.com = null; }, all() { S.all = true; },
  add(v) { if (S.req.includes(v)) S.req = S.req.filter(x => x !== v); else { S.req = [...S.req, v]; accept(v); } },
  drop(v) { S.friends = S.friends.filter(x => x !== v); toast(`${v} is no longer a friend.`, [['undrop', v, 'Undo']], 6000); },
  undrop(v) { hush(); if (!S.friends.includes(v)) S.friends = [...S.friends, v]; },
  love(v) { S.love = S.love.includes(v) ? S.love.filter(x => x !== v) : [...S.love, v]; },
  oplace() { S.other = !S.other; S.place = ''; render(); if (S.other) $('#pPlace').focus(); return 1; },
  addplace() {
    const typed = S.place.replace(/\//g, ' ').replace(/\s+/g, ' ').trim(); if (!typed) return 1;
    const name = [...subsOf('travel'), ...myPlaces()].find(s => s.toLowerCase() === typed.toLowerCase()) || typed;
    if (!S.love.includes('travel/' + name)) S.love = [...S.love, 'travel/' + name];
    S.place = ''; render(); $('#pPlace')?.focus({ preventScroll: true }); return 1;
  },
  reset() { toast('Clear everything you did here?', [['wipe', '', 'Yes, start over'], ['hush', '', 'Keep it']], 9000); return 1; },
  wipe() { S = fresh(); last = ''; location.hash = 'answer'; toastEl.innerHTML = ''; }, hush() { toastEl.innerHTML = ''; return 1; }
};
document.addEventListener('click', e => {
  const b = e.target.closest('[data-a]'); if (!b || b.disabled) return;
  moved = true; const { a, v } = b.dataset, run = () => { if (!act[a](v)) render(); };
  if (a === 'pick' && !still()) { if (b.classList.contains('hit')) return; b.classList.add('hit'); setTimeout(() => { if (b.isConnected) run(); }, 130); } else run();
});
document.addEventListener('input', e => {
  const { id, value } = e.target, D = S.draft;
  if (id === 'wText') { S.wrote = value; $('#cnt').textContent = cap - value.length; $('#send').disabled = value.trim().length < 2; }
  if (id === 'aText') { D.q = value; D.key = guess(value); paint(D.key?.split('/')[0]); $('#find1').disabled = value.trim().length < 6; }
  if (id === 'find') { S.filt = value; $('#done').innerHTML = peopleList(); }
  if (id === 'pName') { S.name = value; view.querySelector('h1').textContent = value || 'You'; view.querySelector('.me .av').outerHTML = av(value || 'You'); }
  if (id === 'pAt') S.at = value;
  if (id === 'pPlace') { S.place = value; $('#addP').disabled = !value.trim(); }
  save();
});
document.addEventListener('keydown', e => { if (e.key === 'Enter' && e.target.id === 'pPlace' && !e.isComposing) { e.preventDefault(); act.addplace(); return; } if (e.key === 'Enter' && e.target.id === 'aText') { e.preventDefault(); if (!$('#find1').disabled) $('#find1').click(); } });
addEventListener('hashchange', () => { const v = location.hash.slice(1); if (TABS.includes(v) && v !== S.tab) { act.tab(v); render(); } });

// Carry over what someone did in the earlier version, before questions were friends-only.
function upgrade(o) {
  const n = fresh();
  ['k', 'skip', 'love', 'name', 'at'].forEach(x => { if (o[x]) n[x] = o[x]; });
  for (const [id, r] of Object.entries(o.ans || {})) n.ans[id] = { text: r.text, how: r.how, ...(r.helped ? { read: true, react: 'up' } : {}) };
  return n;
}
function start(d) {
  let old = null; try { old = JSON.parse(localStorage.getItem(KEY)); } catch {}
  const o = d?.v === 2 ? d : old || {};
  S = o.v === 2 ? { ...fresh(), ...o } : upgrade(o);
  if (S.deck?.id && !byId(S.deck.id)) S.deck = null;
  const v = location.hash.slice(1); if (TABS.includes(v)) S.tab = v;
  render();
  Object.keys(S.ans).filter(i => !S.ans[i].react).forEach(deliver); S.req.forEach(accept);
}
window.claude?.hot?.snapshot(() => S);
window.claude?.hot?.ready ? window.claude.hot.ready(start) : start(window.claude?.hot?.data);
}
