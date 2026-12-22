{
const $ = s => document.querySelector(s), view = $('#view'), toastEl = $('#toast');
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => '&#' + c.charCodeAt() + ';');
const UI = 'whoknows-ui', cap = 280, POLL = 12000;
const still = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
const uniq = a => [...new Set(a)], wait = ms => new Promise(r => setTimeout(r, ms));
const HOW = ['Did it myself', 'Second-hand', 'Best guess'], WHEN = ['No rush', 'This week', 'Day or two'];
const FRIENDS = 'From friends';
const real = t => t && t !== 'any' && TOPICS[t] ? t : null;
const plain = t => (TOPICS[t] || TOPICS.any).n.replace('\u00ad', '');
const subName = (t, s) => s || (t === 'travel' ? 'Elsewhere' : t === 'any' ? 'Anything' : 'In general');

// ---------- state ----------
// S is this browser's own view of things (tab, drafts). D is what the server says.
const draft = () => ({ q: '', d: '', w: 0, key: null, place: '', touched: false });
const fresh = () => ({ tab: 'answer', path: [], off: 0, deck: null, qtab: 'ask', step: null, more: null, draft: draft(), open: null, filt: '', wrote: '', how: 0, join: { name: '', place: '', loves: [], code: '' } });
let S = fresh(), D = null, starters = [], others = null, cands = [], ci = 0, moved = false, screen = 'load', trouble = '';
const save = () => { try { localStorage.setItem(UI, JSON.stringify(S)); } catch {} };
const link = h => location.origin + location.pathname + '#' + h;

// ---------- matching ----------
const kOf = (t, sub) => (D?.k || []).filter(x => x.t === t && (sub === undefined || x.sub === sub.toLowerCase())).reduce((n, x) => n + x.n, 0) * (sub === undefined ? .5 : 1);
const pool = () => [...D.feed, ...starters.filter(q => q.open)];
const aspOf = q => q.who ? FRIENDS : q.asp;
const same = (a, b) => a.toLowerCase() === b.toLowerCase();
const left = (p = []) => pool().filter(q => (p[0] === undefined || q.t === p[0]) && (p[1] === undefined || same(q.sub, p[1])) && (p[2] === undefined || aspOf(q) === p[2]));
function options() {
  const [t, sub] = S.path, f = q => t === undefined ? q.t : sub === undefined ? q.sub : aspOf(q);
  const seen = new Map();
  for (const q of left(S.path)) { const v = f(q), key = v.toLowerCase(), o = seen.get(key) || { v, c: 0, fr: 0 }; o.c++; if (q.who) o.fr++; seen.set(key, o); }
  const order = Object.keys(TOPICS), list = [...seen.values()];
  if (t === undefined) list.sort((a, b) => order.indexOf(a.v) - order.indexOf(b.v));
  return list.map((o, i) => ({ ...o, i, a: (t === undefined ? kOf(o.v) : sub === undefined ? kOf(t, o.v) : 0) + (o.fr ? 5 : 0) })).sort((a, b) => b.a - a.a || a.i - b.i);
}
const drill = () => { while (S.path.length < 3) { const o = options(); if (o.length !== 1) return S.path.length > 0 && !o.length; S.path.push(o[0].v); } return true; };
const climb = () => { while (S.path.length && options().length < 2) S.path.pop(); };
function nextQ() {
  const K = S.deck, p = K.path, wild = K.n % 4 === 2, all = pool().filter(q => q.id !== K.q?.id);
  let c = all;
  if (wild) { const w = all.filter(q => q.t !== p[0] && !D.k.some(x => x.t === q.t)); if (w.length) c = w; }
  else if (p[0]) { const near = all.filter(q => q.t === p[0]); if (near.length) c = near; }
  K.mode = 'card'; K.direct = false;
  if (!c.length) { K.q = null; return; }
  const inSub = q => p[1] !== undefined && same(q.sub, p[1]) && q.t === p[0], inLeaf = q => inSub(q) && aspOf(q) === p[2];
  const score = q => (q.you ? 200 : 0) + (q.who ? 20 : 0) + (wild ? 0 : (inLeaf(q) ? 60 : 0) + (inSub(q) ? 30 : 0) + kOf(q.t, q.sub) * 2 + kOf(q.t)) + Math.random() * (p[0] && !wild ? 1 : 6);
  const q = c.map(q => [score(q), q]).sort((a, b) => b[0] - a[0])[0][1], s = subName(q.t, q.sub);
  K.q = q; K.n++;
  K.why = q.you ? `${q.who} picked you for this one.`
    : wild && q.t !== p[0] ? "A wildcard. Now and then we'll try something new, to learn what else you know."
    : p[2] !== undefined && !inLeaf(q) || p[1] !== undefined && !inSub(q) ? `Close to what you picked: ${s}.`
    : kOf(q.t, q.sub) >= 5 ? `Picked for you because you've helped with ${s} before.`
    : D.me.loves.includes(q.t + '/' + q.sub) ? `Picked for you because you said you know ${s}.`
    : p[0] ? `You picked ${inSub(q) ? s : plain(q.t).toLowerCase()}.` : "A surprise, like you asked. Skip it if it isn't yours.";
}
const words = s => (s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').match(/[a-z0-9]{3,}/g) || []);
const STOP = new Set(words('the and for with what where which when how who why does did are you your can could should would have has that this there from about best good get into just like really need know most any one two first time people place somewhere someone'));
let BAGS = null;
function bags() {
  if (BAGS) return BAGS; const B = {};
  for (const q of starters) { const b = B[q.t + '/' + q.sub] ??= {}; words(q.q).forEach(w => STOP.has(w) || (b[w] = 1)); }
  for (const k in HINTS) { const b = B[k] ??= {}; words(HINTS[k] + ' ' + k.split('/')[1]).forEach(w => b[w] = k.endsWith('/') ? 2 : 4); }
  return BAGS = B;
}
function guess(text) {
  const ws = uniq(words(text)).filter(w => !STOP.has(w));
  const r = Object.entries(bags()).map(([k, b]) => [k, ws.reduce((n, w) => n + (b[w] || (w.endsWith('s') && b[w.slice(0, -1)]) || 0), 0)]).sort((a, b) => b[1] - a[1])[0];
  return r?.[1] >= 2 ? r[0] : null;
}
function similar(text) {
  const ws = uniq(words(text)).filter(w => !STOP.has(w) && w.length > 3);
  return (others || []).map(o => [ws.filter(w => words(o.q + ' ' + o.sub).includes(w)).length, o]).filter(x => x[0] >= 2).sort((a, b) => b[0] - a[0])[0]?.[1];
}
const subsOf = t => uniq(starters.filter(q => q.t === t).map(q => q.sub));
const placeOf = v => { v = v.trim().replace(/\s+/g, ' '); return subsOf('travel').find(s => same(s, v)) || v && v[0].toUpperCase() + v.slice(1); };
function target() { const [t, s] = (S.draft.key || 'any/').split('/'); return { topic: t, sub: t === 'travel' && !s ? placeOf(S.draft.place) : s }; }

// ---------- pieces ----------
const G = (tag, cls, attrs, html) => `<${tag} class="g ${cls}" ${attrs}><span class="lip"></span>${html}</${tag}>`;
const icon = (t, z = 26) => { t = real(t); const p = t ? TOPICS[t].pal : HOME_PAL; return `<svg class="ic" width="${z}" height="${z}" viewBox="0 0 100 100" aria-hidden="true"><circle cx="50" cy="50" r="50" fill="${p[2]}"/><g color="${p[3]}"><use href="#m-${t || 'who'}"/></g><circle cx="50" cy="50" r="50" fill="url(#sh)"/></svg>`; };
const AV = ['#ff9f7a', '#ffd15c', '#8fd9c4', '#9cc7ff', '#ffadc4', '#c9dd6b', '#f0b98a'];
const av = n => `<span class="av" style="background:${AV[[...n].reduce((a, c) => a + c.codePointAt(), 0) % 7]}" aria-hidden="true">${esc([...n][0] || '?')}</span>`;
const who = (n, sub) => `<div class="who">${av(n)}<div><b>${esc(n)}</b><span class="sm soft">${esc(sub)}</span></div></div>`;
const asker = q => q.who ? who(q.who, [q.place, WHEN[q.w]].filter(Boolean).join(' · ')) : `<div class="who">${icon(null, 42)}<div><b>Starter question</b><span class="sm soft">From the app, for everyone to read</span></div></div>`;
const tick = '<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 10.500l4 4 8-9"/></svg>';
const back = (a, l) => G('button', 'round', `data-a="${a}" aria-label="${l}"`, '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="currentColor" stroke-width="2.400" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M13.500 4.500L7 11l6.500 6.500"/></svg>');
const seg = (a, opts, cur, name) => `role="group" aria-label="${name}">` + opts.map(([v, l]) => `<button data-a="${a}" data-v="${v}" aria-pressed="${v == cur}">${l}</button>`).join('');
const BUB = { 1: [[64, 18, 14]], 2: [[56, 0, 2], [50, 47, 50]], 3: [[52, 0, 0], [44, 56, 12], [48, 24, 57]], 4: [[48, 0, 0], [42, 56, 5], [42, 3, 52], [46, 51, 51]], 5: [[48, 0, 0], [42, 56, 4], [42, 1, 51], [46, 51, 49], [37, 30, 90]] };
const pick = (a, k, l, on) => `<button class="pick" data-a="${a}" data-v="${esc(k)}" aria-pressed="${on}">${esc(l)}</button>`;
const plural = (n, w) => `${n} ${w}${n === 1 ? '' : 's'}`;
const lovePicks = (a, loves) => `<h2>What do you love talking about?</h2><div class="picks">${Object.keys(TOPICS).filter(real).map(t => pick(a, t, plain(t), loves.includes(t))).join('')}</div>`;
const helpBtn = r => r.mine ? `<span class="tag">Your answer${r.n ? `, helped ${r.n}` : ''}</span>` : `<button class="pick" data-a="thx" data-v="${r.id}" data-on="${r.ok ? '' : 1}" aria-pressed="${r.ok}">Helped${r.n ? ' ' + r.n : ' me'}</button>`;

// ---------- joining ----------
function joinView() {
  const J = S.join;
  return `<div class="top brand">${icon(null, 30)}Who Knows</div><h1 tabindex="-1">Ask someone who knows</h1><p style="margin:10px 0 18px;font-weight:500">Real questions, answered by people you know. No rush.</p>`
    + G('div', 'p', '', `<div class="col" style="margin:0"><div><label for="jName">Your first name</label><input id="jName" maxlength="24" autocomplete="given-name" value="${esc(J.name)}"></div>
      <div><label for="jPlace">Where you live</label><input id="jPlace" maxlength="40" placeholder="So people can ask you about it" value="${esc(J.place)}"></div>
      ${J.code ? '' : `<div><label for="jCode">Invite code</label><input id="jCode" maxlength="20" autocapitalize="characters" autocomplete="off" placeholder="It's in the link you were sent"></div>`}
      <div>${lovePicks('jlove', J.loves)}</div><p class="sm soft">Everyone with the invite link can see your name, place, questions and answers.</p></div>`)
    + `<div class="col"><button class="btn go" id="jGo" data-a="join" ${J.name.trim() ? '' : 'disabled'}>Start</button></div>`;
}
const loadView = () => trouble ? `<div class="top brand">${icon(null, 30)}Who Knows</div>` + G('div', 'p', '', `<h1 tabindex="-1" style="font-size:28px">That didn't load</h1><p style="margin:10px 0 14px">${esc(trouble)}</p><button class="btn go" data-a="retry">Try again</button>`)
  : `<div class="top brand">${icon(null, 30)}Who Knows</div>`;

// ---------- answer ----------
function answerView() {
  if (S.deck) return deckView();
  const [t, sub] = S.path, opts = options(); if (S.off >= opts.length) S.off = 0;
  const page = opts.length > 5 ? opts.slice(S.off, S.off + 5) : opts, you = D.feed.filter(q => q.you);
  const head = t === undefined ? `<div class="top brand">${icon(null, 30)}Who Knows</div><h1 tabindex="-1">What do you feel like answering?</h1>`
    : `<div class="top">${back('up', 'Back')}<div class="crumbs">${S.path.map((p, i) => { const l = i ? subName(t, p) : plain(p); return G('button', 'chip', `data-a="crumb" data-v="${i}" aria-label="Change ${esc(l)}"`, (i ? '' : icon(p, 22)) + esc(l)); }).join('')}</div></div><h1 tabindex="-1">${sub === undefined ? TOPICS[t].l2 : `What about ${esc(subName(t, sub))}?`}</h1>`;
  const banner = (you.length ? G('button', 'p note', `data-a="direct" data-v="${you[0].id}"`, `${av(you[0].who)}<span><b>${esc(you[0].who)} asked you${you.length > 1 ? `, and ${you.length - 1} more` : ''}</b><span class="sm soft">${esc(you[0].q)}</span></span>`) : '');
  if (!opts.length) return head + banner + G('div', 'p', 'style="margin-top:22px"', `<h2>You're all caught up</h2><p>You've been through everything here. New questions show up as friends ask them.</p><button class="link" data-a="tab" data-v="question">Ask one yourself</button>`);
  const pos = BUB[page.length];
  return head + banner + `<div class="field" style="--less:${you.length ? 86 : 0}px;height:calc(var(--u)*${Math.max(...pos.map(b => b[0] + b[2]))})">` + page.map((o, i) => {
    const [d, x, y] = pos[i], l = t === undefined ? TOPICS[o.v].n : sub === undefined ? subName(t, o.v) : o.v;
    return G('button', `bub ${d > 47 ? 'big' : d < 40 ? 'tiny' : ''}`, `data-a="pick" data-v="${esc(o.v)}" style="width:calc(var(--u)*${d});height:calc(var(--u)*${d});left:calc(var(--u)*${x});top:calc(var(--u)*${y});animation-delay:${i * 55}ms"`,
      (t === undefined ? icon(o.v, d > 47 ? 38 : 28) : '') + `<span class="lab" style="overflow-wrap:anywhere">${esc(l)}</span><span class="sm soft">${o.fr && sub === undefined ? `${o.fr} from friends` : `${o.c} waiting`}</span>`);
  }).join('') + `</div><div class="acts">${opts.length > 5 ? G('button', 'chip', 'data-a="else"', 'Something else') : ''}${G('button', 'chip', 'data-a="any"', t === undefined ? 'Surprise me' : 'Just pick one for me')}</div>`;
}
function deckView() {
  const K = S.deck, q = K.q;
  const crumbs = `<div class="top">${back(K.mode === 'write' ? 'unwrite' : 'undeck', 'Back')}<div class="crumbs">${q ? G('span', 'chip', '', icon(q.t, 22) + esc(subName(q.t, q.sub))) + (q.asp ? G('span', 'chip', '', esc(q.asp)) : '') : ''}</div></div>`;
  if (!q) return crumbs + G('div', 'p card', '', `<h1 tabindex="-1">You're all caught up</h1><p style="margin:12px 0 6px">That was every question waiting for an answer.</p><button class="link" data-a="tab" data-v="question">Ask one yourself</button>`);
  if (K.mode === 'sent') return crumbs + G('div', 'p card', '', `${icon(q.t, 64)}<h1 tabindex="-1" style="margin-top:18px">${q.who ? `Sent to ${esc(q.who)}` : 'Shared with everyone'}</h1><p class="ans" style="margin:14px 0 6px">${esc(K.text)}</p><p class="sm soft">${HOW[K.how]}</p><p class="why">${q.who ? "If it helps, we'll tell you, and send you more like it." : "Friends can read it under Question, Others. If it helps someone, we'll tell you."}</p>`)
    + `<div class="duo">${G('button', 'btn', 'data-a="undeck"', 'New topic')}<button class="btn go" data-a="next">Next question</button></div>`;
  if (K.mode === 'write') return crumbs + G('div', 'p card', '', `${asker(q)}<h1 class="q" tabindex="-1" style="font-size:23px;overflow-wrap:anywhere">${esc(q.q)}</h1><p class="soft">${esc(q.d)}</p>
    <div class="col"><div><div class="row"><label for="wText">Your answer</label><span class="sm soft" id="cnt">${cap - S.wrote.length}</span></div><textarea id="wText" rows="4" maxlength="${cap}" placeholder="Write it like you'd text a friend">${esc(S.wrote)}</textarea></div>
    <div><p class="lbl">How do you know?</p><div class="seg in" ${seg('how', HOW.map((h, i) => [i, h]), S.how, 'How do you know')}</div></div></div>`)
    + `<div class="col"><button class="btn go" id="send" data-a="send" ${S.wrote.trim().length < 2 ? 'disabled' : ''}>${q.who ? 'Send to ' + esc(q.who) : 'Share it'}</button></div>`;
  return crumbs + `<div class="stack">${G('div', 'under', '', '')}` + G('article', 'p card', 'id="qcard"', `${asker(q)}<h1 class="q" tabindex="-1" style="overflow-wrap:anywhere">${esc(q.q)}</h1><p class="ans soft">${esc(q.d || '')}</p><p class="why">${esc(K.why)}</p>`)
    + `</div><div class="duo">${G('button', 'btn', 'data-a="skip"', 'Skip')}<button class="btn go" data-a="write">I know this</button></div>`;
}

// ---------- question ----------
function status(a) {
  const last = a.ans.at(-1), full = a.ans.length >= 3;
  return [last && `${last.who} answered`, !full && (a.held ? `waiting for ${a.held}` : !last && 'open to anyone')].filter(Boolean).join(', ').replace(/^./, c => c.toUpperCase());
}
function questionView() {
  if (S.open) return threadView();
  if (S.step) return matchView();
  const F = S.draft, unread = D.mine.filter(a => a.ans.some(r => !r.seen)).length;
  const top = `<div class="top"><div class="g seg" style="width:100%" ` + seg('qtab', [['ask', 'Ask'], ['yours', `Yours${unread ? ` (${unread} new)` : D.mine.length ? ` (${D.mine.length})` : ''}`], ['others', 'Others']], S.qtab, 'Question views').replace('>', '><span class="lip"></span>') + '</div></div>';
  if (S.qtab === 'yours') return top + `<h1 tabindex="-1">Your questions</h1><div class="col">` + (D.mine.map(a => G('button', 'p item', `data-a="open" data-v="${a.id}"`,
    `<span class="q m" style="display:block;overflow-wrap:anywhere">${esc(a.q)}</span><span class="row"><span class="sm soft">${a.ans.some(r => !r.seen) ? '<b>New answer.</b> ' : ''}${esc(status(a))}</span>${icon(a.t, 26)}</span>`)).join('')
    || G('div', 'p', '', `<h2>Nothing yet</h2><p>Questions you ask, and their answers, show up here.</p><button class="link" data-a="qtab" data-v="ask">Ask your first one</button>`)) + '</div>';
  if (S.qtab === 'others') return top + `<h1 tabindex="-1">What others asked</h1><div class="col"><input id="find" type="search" aria-label="Search answered questions" placeholder="Search questions and answers" value="${esc(S.filt)}"><div class="col" id="done" style="margin:0">${doneList()}</div></div>`;
  return top + `<h1 tabindex="-1" style="font-size:29px">Ask someone who knows</h1>` + G('div', 'p', 'style="margin-top:18px"', `<textarea id="aText" aria-label="Your question" rows="2" maxlength="140" placeholder="Where's the best mofongo in Old San Juan?">${esc(F.q)}</textarea><div id="sim">${simHtml()}</div>
    <div class="col"><div><label for="aMore">Anything that helps them answer</label><input id="aMore" maxlength="120" placeholder="Budget, dates, who's coming" value="${esc(F.d)}"></div>
    <div><label for="aKey">Goes to people who know</label><select id="aKey">${keyOpts(F.key)}</select><input id="aPlace" aria-label="Which place?" placeholder="Which place?" maxlength="40" style="margin-top:8px" value="${esc(F.place)}" ${F.key === 'travel/' ? '' : 'hidden'}></div>
    <div><p class="lbl">When do you need it?</p><div class="seg in" ${seg('when', WHEN.map((w, i) => [i, w]), F.w, 'When do you need it')}</div></div></div>`)
    + `<div class="col"><button class="btn go" id="find1" data-a="seek" ${F.q.trim().length < 6 ? 'disabled' : ''}>Find my person</button></div>`;
}
const keyOpts = cur => `<option value="">Not sure, just find someone</option>` + Object.keys(TOPICS).filter(real).map(t => `<optgroup label="${plain(t)}">` + [...subsOf(t), ''].map(s => `<option value="${t}/${esc(s)}" ${cur === t + '/' + s ? 'selected' : ''}>${esc(s || (t === 'travel' ? 'Another place' : plain(t) + ' in general'))}</option>`).join('') + '</optgroup>').join('');
const simHtml = () => { const o = similar(S.draft.q); return o ? `<div style="padding:14px 2px 0"><p class="sm soft">Already answered, in case it saves you asking</p><p style="font-weight:600;margin:3px 0">${esc(o.q)}</p><p class="sm">${esc(o.ans[0].text)}</p></div>` : ''; };
function doneList() {
  if (!others) return G('div', 'p', '', '<p class="soft">Loading…</p>');
  const f = words(S.filt), l = others.filter(o => { const w = words([o.q, o.sub, plain(o.t), o.who, ...o.ans.flatMap(r => [r.text, r.who])].join(' ')); return f.every(x => w.some(y => y.startsWith(x))); });
  return l.map(o => G('article', 'p', '', `<div class="row" style="align-items:flex-start"><h2 class="q m" style="overflow-wrap:anywhere">${esc(o.q)}</h2>${icon(o.t, 26)}</div><p class="sm soft">${o.who ? `Asked by ${esc(o.who)}` : 'Starter question'}</p>`
    + o.ans.map(r => `<div class="why" style="font-size:16px;color:inherit"><p class="ans" style="font-size:16px">${esc(r.text)}</p><div class="row" style="margin-top:12px">${who(r.who, [r.place, HOW[r.how]].filter(Boolean).join(' · '))}${helpBtn(r)}</div>${r.mine ? '' : `<button class="quiet" data-a="report" data-v="${r.id}">Report</button>`}</div>`).join(''))).join('')
    || G('div', 'p', '', others.length ? `<h2>Nobody has asked that yet</h2><p>You could be the first.</p><button class="link" data-a="askit">Ask it</button>` : `<h2>Nothing answered yet</h2><p>As soon as someone answers a question, everyone can read it here.</p><button class="link" data-a="tab" data-v="answer">Answer the first one</button>`);
}
function reasons(p, t, sub) {
  const r = [];
  if (p.lives) r.push(`Lives in ${p.place}`);
  if (p.knows) r.push(`Said they know ${sub || plain(t).toLowerCase()}`);
  if (p.helped) r.push(`Their answers on ${plain(t).toLowerCase()} helped ${plural(p.helped, 'time')}`);
  return r.length ? r : ["We don't know much about them yet. This is a good way to find out."];
}
function matchView() {
  const m = S.more && D.mine.find(a => a.id === S.more), q = m || S.draft, { topic: t, sub } = m ? { topic: m.t, sub: m.sub } : target();
  const top = `<div class="top">${back('unseek', 'Back')}</div>`;
  if (S.step === 'seek') return top + G('div', 'p seek', '', `<div class="pulse"><i></i><i></i><i></i>${icon(t, 66)}</div><h1 tabindex="-1">Finding your person</h1><p class="soft" style="margin-top:12px">${real(t) ? `Looking for someone who loves talking about ${esc(sub || plain(t).toLowerCase())}.` : 'Looking for someone who would enjoy this one.'}</p>`);
  const p = cands[ci];
  if (!p) return top + G('div', 'p card', '', `<h1 tabindex="-1">${cands.length ? "That's everyone" : m ? 'No one else yet' : "You're early"}</h1><p style="margin:12px 0 0">${cands.length ? "You've seen everyone who could take this." : 'There is nobody else here to ask yet.'} Leave it open and anyone who knows can answer, including people who join later.</p><p class="why">“${esc(q.q)}”</p>`)
    + `<div class="col"><button class="btn go" data-a="ask" data-v="">Leave it open</button>${G('button', 'btn', 'data-a="invite"', 'Invite someone who knows')}</div>`;
  return top + G('div', 'p card', 'style="text-align:center;padding-top:28px"', `<div style="display:grid;justify-items:center;zoom:1.9">${av(p.name)}</div><h1 tabindex="-1" style="margin-top:16px">Meet ${esc(p.name)}</h1><p class="soft" style="margin-top:4px">${esc(p.place)}</p>
    <ul class="reasons">${reasons(p, t, sub).map(x => `<li>${tick}<span>${esc(x)}</span></li>`).join('')}</ul><p class="why" style="text-align:start;overflow-wrap:anywhere">“${esc(q.q)}”</p>`)
    + `<div class="duo" style="margin-top:18px">${G('button', 'btn', 'data-a="other"', 'Not them')}<button class="btn go" data-a="ask" data-v="${p.id}">Ask ${esc(p.name)}</button></div><div class="acts">${G('button', 'chip', 'data-a="ask" data-v=""', 'Leave it open to anyone')}</div>`;
}
function threadView() {
  const a = D.mine.find(x => x.id === S.open); if (!a) { S.open = null; S.qtab = 'yours'; return questionView(); }
  let h = `<div class="top">${back('close', 'Back')}<div class="crumbs">${G('span', 'chip', '', icon(a.t, 22) + esc(subName(a.t, a.sub)))}</div></div><h1 tabindex="-1" style="font-size:28px;overflow-wrap:anywhere">${esc(a.q)}</h1><p style="margin-top:8px;font-weight:500">${esc([a.d, WHEN[a.w]].filter(Boolean).join(' · '))}</p><div class="col">`;
  h += a.ans.map(r => G('article', 'p', '', `${who(r.who, r.place || HOW[r.how])}<p class="ans" style="margin-top:14px">${esc(r.text)}</p><div class="row" style="margin-top:14px"><span class="sm soft">${HOW[r.how]}</span><button class="pick" data-a="thx" data-v="${r.id}" data-on="${r.ok ? '' : 1}" aria-pressed="${r.ok}">${r.ok ? 'This helped' : 'Did this help?'}</button></div><button class="quiet" data-a="report" data-v="${r.id}">Report</button>`)).join('');
  if (a.ans.length < 3) {
    if (a.held) h += G('div', 'p', '', `${who(a.held, 'Has your question')}<p style="margin-top:14px">${esc(a.held)} gets the first try. After three hours, anyone who knows can answer too.</p><button class="link" data-a="nudge" data-v="${esc(a.held)}">Give ${esc(a.held)} a nudge</button>`);
    else h += G('div', 'p', '', `<h2>Open to anyone who knows</h2><p>${a.ans.length ? 'Up to three people can answer.' : 'It shows up in the Answer tab for everyone. The answer will land here.'}</p>`) + G('button', 'btn', `data-a="second" data-v="${a.id}"`, a.asked ? 'Ask one more person' : 'Ask someone directly');
  } else h += G('div', 'p', 'style="padding:14px 18px"', '<p class="sm">Three answers is the most a question gets.</p>');
  return h + `<div class="acts" style="margin-top:4px">${G('button', 'chip', `data-a="drop" data-v="${a.id}"`, 'Take this question down')}</div></div>`;
}

// ---------- profile ----------
function profileView() {
  const A = D.answered, hc = A.reduce((n, a) => n + a.n, 0), M = D.me;
  const ks = D.k.filter(x => x.n > 0 && real(x.t)).sort((a, b) => b.n - a.n).slice(0, 6), max = Math.max(10, ...ks.map(x => x.n));
  const nice = (t, s) => { const l = [...starters, ...D.feed].find(q => q.t === t && same(q.sub, s))?.sub || M.loves.find(l => same(l, t + '/' + s))?.split('/')[1] || s.replace(/^./, c => c.toUpperCase()); return l || plain(t); };
  const places = uniq([...subsOf('travel'), ...M.loves.filter(l => l.startsWith('travel/')).map(l => l.slice(7))]);
  return `<h1 tabindex="-1" style="margin:4px 0 18px;overflow-wrap:anywhere">${esc(M.name)}</h1><div class="col" style="margin:0">`
    + G('div', 'p', '', `<div class="me">${av(M.name)}<div class="col" style="margin:0;gap:8px"><input id="pName" aria-label="Your first name" placeholder="Your first name" maxlength="24" value="${esc(M.name)}"><input id="pAt" aria-label="Where you live" placeholder="Where you live" maxlength="40" value="${esc(M.place)}"></div></div>`)
    + G('div', 'p stats', '', [[A.length, 'answered'], [hc, 'helped'], [D.skipped, 'skipped']].map(x => `<div><b>${x[0]}</b><span class="sm soft">${x[1]}</span></div>`).join(''))
    + G('div', 'p', '', `<h2>Invite people who know things</h2><p class="soft">${D.people === 1 ? "You're the first one here." : `${D.people} people are here so far.`} The more people, the better the matches.</p><button class="btn go" style="margin-top:14px" data-a="invite">Share the invite link</button>`)
    + G('div', 'p', '', `<h2>What we think you know</h2>${ks.length ? ks.map(x => `<div class="bar"><span class="tag">${esc(nice(x.t, x.sub))}</span><div><i style="width:${Math.max(8, x.n / max * 100)}%;background:${TOPICS[x.t].pal[x.t === 'ent' ? 4 : 2]}"></i></div></div>`).join('') + '<p class="sm soft" style="margin-top:14px">Grows when you answer, more when it helps, and shrinks when you skip.</p>' : '<p class="soft">Nothing yet. Answer or skip a few questions, or tell us below.</p>'}`)
    + G('div', 'p', '', `${lovePicks('love', M.loves)}<h2 style="margin-top:20px">Places you know well</h2><div class="picks">${places.map(s => pick('love', 'travel/' + s, s, M.loves.includes('travel/' + s))).join('')}</div><div style="display:flex;gap:8px;margin-top:10px"><input id="pPlace" aria-label="Add a place" placeholder="Add a place" maxlength="40"><button class="pick" data-a="addplace">Add</button></div>`)
    + (A.length ? G('div', 'p', '', `<h2>Your answers</h2>${A.slice(0, 20).map((r, i) => `<div style="${i ? 'border-top:1px solid light-dark(rgb(7 36 43/.14),rgb(255 255 255/.16));margin-top:13px;padding-top:13px' : ''};overflow-wrap:anywhere"><p style="font-weight:600">${esc(r.q)}</p><p>${esc(r.text)}</p><div class="row"><span class="sm soft">${r.n ? `Helped ${plural(r.n, 'time')}` : r.who ? `For ${esc(r.who)}` : 'Starter question'}</span><button class="quiet" data-a="drop" data-v="${r.id}">Take down</button></div></div>`).join('')}`) : '')
    + G('div', 'p', '', `<h2>Your account</h2><p class="soft">It lives in this browser, with no password. Keep your private link somewhere safe to open the same account on another device. Anyone with it can be you.</p><div class="links"><button class="link" data-a="mylink">Copy my private link</button><button class="quiet" data-a="leave">Delete my account</button></div>`) + '</div>';
}

// ---------- render ----------
let last = '';
function paint(t) {
  t = real(t); const p = t ? TOPICS[t].pal : HOME_PAL, b = document.body.style;
  ['--s1', '--s2', '--d', '--m', '--h1', '--h2'].forEach((v, i) => b.setProperty(v, p[i]));
  $('#mark').setAttribute('href', '#m-' + (t || 'who'));
}
function render() {
  const at = [screen, S.tab, S.path, S.off, S.deck?.q?.id, S.deck?.mode, !!S.deck, S.qtab, S.step, S.open, ci].join('|'), sameV = at === last;
  const y = view.scrollTop, el = document.activeElement, f = sameV && el?.dataset?.a ? [el.dataset.a, el.dataset.v] : null, inp = sameV && el?.id && view.contains(el) ? [el.id, el.selectionStart, el.selectionEnd, el.value] : null;
  view.classList.toggle('calm', sameV);
  const app = screen === 'app'; $('#tabs').hidden = !app;
  view.innerHTML = screen === 'load' ? loadView() : screen === 'join' ? joinView() : S.tab === 'answer' ? answerView() : S.tab === 'question' ? questionView() : profileView();
  if (app) {
    const m = D.mine.find(a => a.id === (S.open || S.more));
    paint(S.tab === 'answer' ? (S.deck ? S.deck.q?.t : S.path[0]) : S.tab === 'question' ? (m ? m.t : S.step || S.qtab === 'ask' ? S.draft.key?.split('/')[0] : null) : null);
    const i = ['answer', 'question', 'profile'].indexOf(S.tab), dots = document.querySelectorAll('#tabs .dot');
    $('#blob').style.transform = `translateX(${i * 100}%)`;
    document.querySelectorAll('#tabs button').forEach((b, j) => j === i ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current'));
    dots[0].textContent = D.feed.filter(q => q.you).length || ''; dots[1].textContent = D.mine.filter(a => a.ans.some(r => !r.seen)).length || '';
  } else paint(null);
  view.scrollTop = sameV ? y : 0;
  if (inp) { const e = document.getElementById(inp[0]); if (e) { if (e.value !== inp[3] && e.tagName !== 'SELECT') e.value = inp[3]; e.focus({ preventScroll: true }); try { e.setSelectionRange(inp[1], inp[2]); } catch {} } }
  else if (f) [...view.querySelectorAll(`[data-a="${f[0]}"]`)].find(e => e.dataset.v === f[1])?.focus({ preventScroll: true });
  else if (!sameV && last && moved) view.querySelector('h1')?.focus({ preventScroll: true });
  last = at; save();
  const c = $('#qcard'); if (c) swipe(c);
}
const hush = () => { clearTimeout(toast.t); toastEl.innerHTML = ''; };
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
    if (e.type === 'pointerup' && dx < -90) run('skip'); else if (e.type === 'pointerup' && dx > 90) run('write'); else { c.style.transition = 'transform .25s'; c.style.transform = ''; }
  };
}

// ---------- server ----------
// Changes go through send(), so a refresh that overlaps one is thrown away and fetched again.
let syncing = null, edits = 0, meT = 0;
const send = (fn, args) => { edits++; return api.rpc(fn, args).finally(() => edits++); };
function sync() {
  return syncing ??= (async () => {
    let d, n, news = [];
    for (let i = 0; i < 4; i++) { n = edits; d = await api.rpc('sync'); news.push(...d.news); if (n === edits) break; }
    if (meT && D) d.me = { ...d.me, name: D.me.name, place: D.me.place, loves: D.me.loves };   // still typing in Profile
    D = d; api.remember(d.me.key);
    if (news.length) toast(news.length > 1 ? `${news[0].who} and others say your answers helped.` : `${news[0].who} says your answer helped. You'll see more like it.`);
    return d;
  })().finally(() => syncing = null);
}
const loadOthers = () => api.rpc('others').then(o => { others = o; });
async function enter() {
  [starters] = await Promise.all([api.rpc('starters'), sync()]); BAGS = null; screen = 'app';
  if (!TOPICS[S.path[0]]) S.path = []; climb(); render(); loadOthers().then(() => { if (S.tab === 'question' && S.qtab === 'others') render(); }).catch(() => {});
}
async function boot() {
  trouble = '';
  const h = location.hash.slice(1), j = h.match(/^join-([\w]{4,20})$/i), me = h.match(/^me-([0-9a-f]{40,80})$/i);
  if (j) S.join.code = j[1].toUpperCase();
  if (j || me) history.replaceState(null, '', location.pathname + location.search);
  if (me && !api.has()) api.remember(me[1]); else if (me) toast('This browser already has an account.');
  if (!api.has()) { screen = 'join'; return render(); }
  render();
  try { await enter(); } catch (e) { if (/join first/.test(e.message)) { screen = 'join'; } else trouble = e.message; render(); }
}
// Refresh quietly. The screen only redraws where new things can appear, never under someone who is typing.
async function poll() {
  if (screen !== 'app' || document.hidden) return;
  const before = JSON.stringify([D.feed, D.mine]);
  try { await sync(); } catch (e) { if (/join first/.test(e.message)) { screen = 'join'; D = null; render(); } return; }
  if (JSON.stringify([D.feed, D.mine]) === before) return;
  const typing = /^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement?.tagName) && view.contains(document.activeElement);
  if (S.open && S.tab === 'question') seen();
  if (!typing && !S.deck && !S.step && !(S.tab === 'question' && S.qtab === 'ask' && !S.open)) render();
  else { const d = document.querySelectorAll('#tabs .dot'); d[0].textContent = D.feed.filter(q => q.you).length || ''; d[1].textContent = D.mine.filter(a => a.ans.some(r => !r.seen)).length || ''; }
}
setInterval(poll, POLL); document.addEventListener('visibilitychange', poll); addEventListener('online', poll);
const seen = () => { const a = D.mine.find(x => x.id === S.open); if (a?.ans.some(r => !r.seen)) { a.ans.forEach(r => r.seen = true); send('mark_seen', { question: a.id }).catch(() => {}); } };
const gone = id => { D.feed = D.feed.filter(q => q.id !== id); const s = starters.find(q => q.id === id); if (s) s.open = false; };
const saveMe = (ms = 500) => { clearTimeout(meT); meT = setTimeout(() => { meT = 0; send('save_me', { name: D.me.name, place: D.me.place, loves: D.me.loves }).then(sync).then(() => { if (S.tab === 'profile') render(); }).catch(e => toast(e.message)); }, ms); };
async function share(text, url, done) {
  if (navigator.share && matchMedia('(pointer: coarse)').matches) try { return await navigator.share({ text, url }); } catch (e) { if (e.name === 'AbortError') return; }
  try { await navigator.clipboard.writeText(text ? `${text} ${url}` : url); toast(done); } catch { toast(url, [], 20000); }
}

// ---------- actions ----------
// Return 1 to skip the redraw. Anything thrown is shown to the person, and what they typed stays put.
const go = () => { S.deck = { path: [...S.path], n: 0, mode: 'card' }; nextQ(); };
let seekN = 0;
async function seek() {
  const m = S.more && D.mine.find(a => a.id === S.more), t = m ? { topic: m.t, sub: m.sub } : target(), n = ++seekN;
  S.step = 'seek'; render();
  try { const [c] = await Promise.all([api.rpc('matches', { ...t, body: m ? m.q : S.draft.q + ' ' + S.draft.d, question: m ? m.id : null }), wait(still() ? 200 : 1500)]); if (n !== seekN || S.step !== 'seek') return; cands = c; ci = 0; S.step = 'match'; }
  catch (e) { if (n !== seekN) return; act.unseek(); toast(e.message); }
  render();
}
const act = {
  async join() {
    const J = S.join, code = J.code || $('#jCode')?.value || '';
    try { await api.rpc('join_app', { code, name: J.name, place: J.place, loves: J.loves }); }
    catch (e) { if (/invite code/.test(e.message) && J.code) { J.code = ''; render(); } throw e; } S = fresh(); await enter(); return 1;
  },
  jlove(v) { const J = S.join; J.loves = J.loves.includes(v) ? J.loves.filter(x => x !== v) : [...J.loves, v]; },
  async retry() { screen = 'load'; await boot(); return 1; },
  tab(v) {
    seekN++; hush(); if (S.step === 'seek') S.step = null;
    if (S.tab === v) { if (v === 'answer') { S.path = []; S.deck = null; S.off = 0; } if (v === 'question') S.open = S.step = S.more = null; }
    if (v === 'question' && S.tab !== v) { const n = D.mine.find(a => a.ans.some(r => !r.seen)); if (n && !S.step && !S.draft.q) { S.open = null; S.qtab = 'yours'; } loadOthers().then(() => { if (S.qtab === 'others' && S.tab === 'question') { const d = $('#done'); if (d) d.innerHTML = doneList(); } }).catch(() => {}); }
    S.tab = v; if (location.hash !== '#' + v) location.hash = v; poll();
  },
  pick(v) { S.path.push(v); S.off = 0; if (drill()) go(); },
  up() { S.path.pop(); climb(); S.off = 0; }, crumb(v) { S.path = S.path.slice(0, +v); climb(); S.off = 0; },
  else() { S.off = S.off + 5 >= options().length ? 0 : S.off + 5; }, any() { go(); },
  direct(v) { const q = D.feed.find(x => x.id === v); if (!q) return; S.deck = { path: [], n: 1, mode: 'card', q, why: `${q.who} picked you for this one.` }; },
  undeck() { hush(); S.path = S.deck.mode === 'sent' ? [] : S.path.slice(0, 2); climb(); S.deck = null; S.wrote = ''; },
  write() { hush(); S.deck.mode = 'write'; S.wrote = ''; S.how = 0; render(); $('#wText')?.focus({ preventScroll: true }); return 1; },
  unwrite() { S.deck.mode = 'card'; }, how(v) { S.how = +v; },
  async skip() {
    const q = S.deck.q; await send('skip', { question: q.id, why: 0 }); gone(q.id); D.skipped++; nextQ(); render();
    toast('Skipped. What was it?', [['why', '1' + q.id, "Don't know it"], ['why', '2' + q.id, 'Not my thing']], 5000); return 1;
  },
  async why(v) { await send('skip', { question: v.slice(1), why: +v[0] }); toast(v[0] === '1' ? 'Got it. Fewer like that.' : "Got it. We'll go easy on that topic.", [], 2400); sync().catch(() => {}); return 1; },
  async send() {
    const q = S.deck.q, text = S.wrote.trim(); if (text.length < 2) return 1;
    try { await send('answer', { question: q.id, body: text, how: S.how }); }
    catch (e) { if (/got there first|taken down/.test(e.message)) { gone(q.id); nextQ(); render(); toast(e.message); return 1; } throw e; }
    gone(q.id); Object.assign(S.deck, { mode: 'sent', text, how: S.how }); S.wrote = ''; sync().catch(() => {});
  },
  next() { nextQ(); },
  qtab(v) { S.qtab = v; if (v === 'others') loadOthers().then(() => { const d = $('#done'); if (d) d.innerHTML = doneList(); }).catch(e => toast(e.message)); },
  open(v) { S.open = v; seen(); }, close() { S.open = null; S.qtab = 'yours'; }, when(v) { S.draft.w = +v; },
  askit() { S.qtab = 'ask'; S.draft.q = S.filt; S.draft.key = guess(S.filt); },
  seek() { S.more = null; seek(); return 1; }, second(v) { S.more = v; S.open = null; seek(); return 1; },
  other() { ci++; }, unseek() { seekN++; S.step = null; if (S.more) { S.open = S.more; S.more = null; } },
  async ask(v) {
    const F = S.draft, person = v || null, name = cands[ci]?.name; let id = S.more;
    if (id) await send('ask_more', { question: id, person });
    else { const t = target(); id = await send('ask', { ...t, body: F.q, detail: F.d, need: F.w, person }); S.draft = draft(); }
    await sync(); S.step = S.more = null; S.open = id; S.qtab = 'yours'; render(); toast(person ? `Sent to ${name}. No need to wait around.` : "It's open to anyone who knows.", [], 2800); return 1;
  },
  async thx(v, b) {
    const yes = !!b.dataset.on; await send('helped', { answer: v, yes });
    for (const r of [...(others || []), ...D.mine].flatMap(q => q.ans)) if (r.id === v) { r.ok = yes; r.n += yes ? 1 : -1; if (yes) toast(`${r.who} will hear that it helped.`, [], 2600); }
  },
  report() { const v = arguments[0]; toast('Report this answer and hide it?', [['reported', v, 'Report it'], ['hush', '', 'Never mind']], 9000); return 1; },
  async reported(v) { await send('report', { target: v }); for (const q of [...(others || []), ...D.mine]) q.ans = q.ans.filter(r => r.id !== v); others = others?.filter(q => q.ans.length); toast("Thanks. You won't see it again.", [], 2600); },
  drop(v) { toast('Take this down for everyone? It can\'t be undone.', [['dropped', v, 'Take it down'], ['hush', '', 'Keep it']], 9000); return 1; },
  async dropped(v) { await send('take_down', { target: v }); hush(); if (S.open === v) act.close(); await sync(); loadOthers().catch(() => {}); },
  nudge(v) { const a = D.mine.find(x => x.id === S.open); share(`${v}, I asked you something on Who Knows: "${a.q}"`, link('answer'), `Copied. Paste it to ${v}.`); return 1; },
  invite() { share('Come answer something you know, or ask me something:', link('join-' + D.invite), 'Invite copied. Paste it to a friend.'); return 1; },
  mylink() { navigator.clipboard.writeText(link('me-' + D.me.key)).then(() => toast('Copied. Keep it private.'), () => toast(link('me-' + D.me.key), [], 20000)); return 1; },
  love(v) { const M = D.me; M.loves = M.loves.includes(v) ? M.loves.filter(x => x !== v) : [...M.loves, v]; saveMe(); },
  addplace() { const p = placeOf($('#pPlace').value); if (!p) return 1; if (!D.me.loves.includes('travel/' + p)) D.me.loves = [...D.me.loves, 'travel/' + p]; $('#pPlace').value = ''; saveMe(0); },
  leave() { toast('Delete your account, questions and answers for good?', [['left', '', 'Delete it all'], ['hush', '', 'Keep it']], 9000); return 1; },
  async left() { await api.rpc('delete_me'); api.forget(); const code = D.invite; S = fresh(); S.join.code = code; D = null; hush(); screen = 'join'; },
  hush() { hush(); return 1; }
};
let working = false;
async function run(a, v, b) {
  if (working) return; moved = true;
  try { let r = act[a](v, b); if (r?.then) { working = true; b?.classList.add('busy'); r = await r; } if (!r) render(); }
  catch (e) {
    if (/join first/.test(e.message)) { screen = 'join'; render(); } else toast(e.message);
    const c = $('#qcard'); if (c) c.style.transform = '';
  } finally { working = false; b?.classList.remove('busy'); }
}
document.addEventListener('click', e => {
  const b = e.target.closest('[data-a]'); if (!b || b.disabled) return;
  const { a, v } = b.dataset;
  if (a === 'pick' && !still()) { if (b.classList.contains('hit')) return; b.classList.add('hit'); setTimeout(() => { if (b.isConnected) run(a, v, b); }, 130); } else run(a, v, b);
});
document.addEventListener('input', e => {
  const { id, value } = e.target, F = S.draft, J = S.join;
  if (id === 'wText') { S.wrote = value; $('#cnt').textContent = cap - value.length; $('#send').disabled = value.trim().length < 2; }
  if (id === 'aText') { F.q = value; if (!F.touched) { F.key = guess(value); $('#aKey').value = F.key ?? ''; $('#aPlace').hidden = F.key !== 'travel/'; paint(F.key?.split('/')[0]); } $('#sim').innerHTML = simHtml(); $('#find1').disabled = value.trim().length < 6; }
  if (id === 'aMore') F.d = value;
  if (id === 'aKey') { F.key = value || null; F.touched = true; $('#aPlace').hidden = value !== 'travel/'; paint(F.key?.split('/')[0]); }
  if (id === 'aPlace') F.place = value;
  if (id === 'find') { S.filt = value; $('#done').innerHTML = doneList(); }
  if (id === 'jName') { J.name = value; $('#jGo').disabled = !value.trim(); }
  if (id === 'jPlace') J.place = value;
  if (id === 'pName' && value.trim()) { D.me.name = value; view.querySelector('h1').textContent = value; view.querySelector('.me .av').outerHTML = av(value); saveMe(900); }
  if (id === 'pAt') { D.me.place = value; saveMe(900); }
  save();
});
document.addEventListener('keydown', e => {
  if (e.key !== 'Enter') return; const id = e.target.id, go = { aText: '#find1', jName: '#jGo', jPlace: '#jGo', jCode: '#jGo', pPlace: '[data-a=addplace]' }[id];
  if (go) { e.preventDefault(); $(go)?.click(); }
});
addEventListener('hashchange', () => { const v = location.hash.slice(1); if (/^(join|me)-/.test(v)) return boot(); if (screen === 'app' && ['answer', 'question', 'profile'].includes(v) && v !== S.tab) run('tab', v); });

try { S = { ...fresh(), ...JSON.parse(localStorage.getItem(UI) || '{}') }; } catch {}
S.step = S.more = null; S.path = []; S.off = 0; if (S.deck?.mode !== 'write') S.deck = null;
{ const v = location.hash.slice(1); if (['answer', 'question', 'profile'].includes(v)) S.tab = v; }
boot();
}
