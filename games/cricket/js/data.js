// Teams, players, skills, venues and formats. All players are fictional; every name and rating can be edited in the game.
export const FORMATS = {
  T20: { id: 'T20', name: 'T20', overs: 20, per: 4, inns: 2, pp: [[1, 6, 2], [7, 20, 5]], freeHit: true, bouncers: 1, reviews: 2, superOver: true, intent: .62 },
  ODI: { id: 'ODI', name: 'ODI', overs: 50, per: 10, inns: 2, pp: [[1, 10, 2], [11, 40, 4], [41, 50, 5]], freeHit: true, bouncers: 2, reviews: 2, superOver: true, intent: .36 },
  TEST: { id: 'TEST', name: 'Test', overs: 0, per: 0, inns: 4, days: 5, dayOvers: 90, followOn: 200, newBall: 80, pp: [], freeHit: false, bouncers: 2, reviews: 3, superOver: false, intent: .11 }
};
// a match can be shortened: fielding restrictions, bowler limits and follow-on margin scale with it
export function makeFormat(id, overs) {
  const f = JSON.parse(JSON.stringify(FORMATS[id])); if (!overs) return f;
  if (id === 'TEST') { f.dayOvers = overs; if (overs < 90) { const k = overs / 90; f.newBall = Math.max(10, Math.round(80 * k)); f.followOn = Math.max(30, Math.round(200 * Math.sqrt(k) / 10) * 10); f.short = k; } return f; }
  const k = overs / f.overs; if (overs === f.overs) return f; f.short = k; f.overs = overs; f.per = Math.max(1, Math.ceil(overs / 5));
  let last = 0; f.pp = f.pp.map(([a, b, n], i, arr) => { const e = i === arr.length - 1 ? overs : Math.max(last + 1, Math.round(b * k)); const r = [last + 1, e, n]; last = e; return r; }).filter(r => r[0] <= overs && r[1] >= r[0]); return f;
}

export const SKILLS = {
  Anchor: ['bat', 'Settles quickly and rarely edges a ground shot'], Finisher: ['bat', 'Extra timing and power in the last fifth of the innings'], 'Power Hitter': ['bat', 'Lofted shots travel further'],
  '360°': ['bat', 'Ramps, reverse sweeps and late cuts carry no extra risk'], 'Spin Basher': ['bat', 'Bonus against spin'], 'Pace Ace': ['bat', 'Bonus against fast bowling'], 'Gap Finder': ['bat', 'Bonus while the fielding restrictions are on'], Chaser: ['bat', 'Bonus when batting second'], Sprinter: ['bat', 'Faster between the wickets'],
  'Swing King': ['bowl', 'More swing, and the ball swings for longer'], 'Death Expert': ['bowl', 'Pinpoint yorkers at the end of an innings'], Express: ['bowl', 'Extra pace'], Mystery: ['bowl', 'Batters pick the length late'], 'Big Turner': ['bowl', 'More turn off the pitch'], Miser: ['bowl', 'Better accuracy, fewer loose balls'], 'New Ball': ['bowl', 'Bonus with the new ball'], 'Partnership Breaker': ['bowl', 'Bonus against a stand of 50 or more'],
  'Safe Hands': ['field', 'Holds nearly everything'], 'Rocket Arm': ['field', 'Flat, fast throws'], Athlete: ['field', 'Covers more ground and dives further']
};
export const BOWL = { RF: ['Right-arm fast', 142], RFM: ['Right-arm fast-medium', 133], RM: ['Right-arm medium', 122], LF: ['Left-arm fast', 140], LFM: ['Left-arm fast-medium', 131], LM: ['Left-arm medium', 120], OB: ['Right-arm off-break', 86], LB: ['Right-arm leg-break', 84], SLA: ['Slow left-arm orthodox', 85], LWS: ['Left-arm wrist-spin', 82], '-': ['Does not bowl', 0] };
export const armOf = t => ['LF', 'LFM', 'LM', 'SLA', 'LWS'].includes(t) ? 'L' : 'R'; // LB is a right-armer's leg-break
export const isSpin = t => ['OB', 'LB', 'SLA', 'LWS'].includes(t), isPace = t => t && t !== '-' && !isSpin(t);

// name | bat hand | role | bowling | batting | power | bowling rating | fielding | skills | c = captain
const T = (id, name, code, rank, kit, tones, rows) => ({ id, name, code, rank, kit, tones, rows });
const RAW = [
  T('IND', 'India', 'IND', 1, { shirt: '#1767d6', k2: '#ff8a1a', k3: '#ffffff', trouser: '#1767d6', cap: '#12328c', pat: 1, ink: '#ffffff', ui: '#1767d6', ui2: '#ff8a1a' }, [2, 3, 4, 3], `Arjun Mehra|R|BAT|OB|91|84|28|86|Anchor,Chaser|c
Vihaan Rathore|L|BAT|-|89|93|0|82|Gap Finder,Power Hitter
Kabir Sethi|R|BAT|-|88|80|0|84|Pace Ace
Rudra Deshpande|R|BAT|OB|87|91|34|80|360°
Ishaan Kulkarni|L|WK|-|85|90|0|88|Finisher
Dev Chauhan|R|AR|RFM|82|92|80|88|Finisher,Death Expert
Aarav Nambiar|L|AR|SLA|74|72|85|94|Rocket Arm,Miser
Yash Solanki|R|AR|OB|68|62|82|78|New Ball
Karanvir Bhullar|R|BWL|RF|28|44|93|74|Death Expert,Express
Nikhil Barot|R|BWL|LWS|32|38|88|76|Mystery
Samar Tokas|L|BWL|LFM|20|30|86|72|Swing King
Aditya Vaidya|R|BAT|LB|82|78|30|80|Spin Basher
Harsh Phadnis|R|WK|-|79|82|0|85|Sprinter
Tejas Banerjee|R|BWL|RF|18|28|84|70|New Ball
Manav Pillai|L|BWL|LB|34|40|82|74|Big Turner`),
  T('ENG', 'England', 'ENG', 2, { shirt: '#c8102e', k2: '#0b1f4b', k3: '#ffffff', trouser: '#c8102e', cap: '#0b1f4b', pat: 2, ink: '#ffffff', ui: '#c8102e', ui2: '#9db8ff' }, [0, 0, 1, 4], `Oliver Hartwell|R|BAT|OB|86|91|30|82|Gap Finder,Power Hitter
Thomas Ashdown|L|BAT|-|85|86|0|80|Pace Ace
Harry Pemberton|R|BAT|OB|90|88|32|85|360°|c
Jack Thornbury|R|BAT|OB|89|74|40|84|Anchor
George Wexley|R|WK|-|85|93|0|86|Finisher
Sam Kettering|L|AR|RFM|80|90|78|86|Power Hitter
Liam Broadhurst|R|AR|LFM|76|88|79|80|Death Expert
Will Fairbairn|R|AR|OB|72|76|80|82|Spin Basher
Imran Mirpuri|R|BWL|LB|36|42|88|72|Mystery
Joe Tarleton|R|BWL|RF|26|38|90|74|Express,New Ball
Ben Oakshott|R|BWL|RFM|24|32|85|72|Swing King
Charlie Renwick|R|BAT|-|82|80|0|80|Sprinter
Edward Lyndhurst|R|WK|-|78|74|0|87|Safe Hands
Max Cavendish|L|BWL|LF|18|30|83|72|Express
Zain Sadiq|R|BWL|SLA|38|40|80|74|Miser`),
  T('AUS', 'Australia', 'AUS', 3, { shirt: '#f7c600', k2: '#00643c', k3: '#ffffff', trouser: '#f7c600', cap: '#00502f', pat: 2, ink: '#00402a', ui: '#e0a800', ui2: '#00643c' }, [0, 1, 0, 1], `Mitchell Brannock|R|AR|RFM|85|94|70|86|Power Hitter|c
Travis Colton|L|BAT|OB|88|92|36|84|Gap Finder
Lachlan Whitford|R|BAT|LB|89|80|42|90|Anchor
Cameron Ridley|R|AR|RFM|84|88|79|88|Pace Ace
Glenn Hathaway|R|AR|OB|80|95|72|92|360°,Finisher
Josh Wyndham|R|WK|-|84|89|0|86|Spin Basher
Tim Stockdale|R|BAT|-|80|94|0|82|Finisher
Pat Corrigan|R|BWL|RF|42|60|91|80|New Ball,Partnership Breaker
Nathan Elsworth|R|BWL|RFM|24|36|84|76|Death Expert
Adam Zeller|R|BWL|LB|28|34|89|76|Mystery
Jackson Hazell|L|BWL|RFM|18|24|91|74|Miser
Marcus Tillman|R|BAT|LB|83|78|45|84|Spin Basher
Alex Dunmore|L|WK|-|82|78|0|88|Safe Hands
Rory Sorrell|L|BWL|LF|34|50|89|74|Swing King,Express
Cooper Langdon|R|BWL|OB|30|32|82|74|Big Turner`),
  T('NZL', 'New Zealand', 'NZ', 4, { shirt: '#15181d', k2: '#7fd3e6', k3: '#ffffff', trouser: '#15181d', cap: '#0c0e11', pat: 4, ink: '#ffffff', ui: '#2b3440', ui2: '#7fd3e6' }, [0, 1, 0, 3], `Finn Allardyce|R|BAT|-|83|93|0|82|Power Hitter,Gap Finder
Devon Carrick|L|BAT|-|85|78|0|84|Anchor
Kieran Wetherall|R|BAT|OB|90|72|34|86|Anchor,Chaser
Dylan Marsden|R|AR|RM|85|84|66|84|Finisher
Tane Rangihuna|R|AR|OB|84|91|68|94|360°,Athlete
Toby Lathbury|L|WK|-|82|74|0|88|Spin Basher
Marcus Sandford|L|AR|SLA|70|76|86|86|Miser|c
Nishan Balaram|L|AR|SLA|83|82|72|84|Gap Finder
Matt Henshaw|R|BWL|RFM|40|56|89|78|New Ball,Swing King
Angus Farquhar|R|BWL|RF|20|36|87|74|Express
Bryce Kelleher|R|BWL|LFM|22|34|90|80|Swing King
Callum Youngson|R|BAT|OB|80|70|22|84|Pace Ace
Jarrod Neave|R|AR|RFM|72|86|74|84|Finisher
Harjit Sandhar|R|BWL|LB|24|30|82|74|Big Turner
Blake Searle|R|BWL|RF|18|30|82|74|Express`),
  T('RSA', 'South Africa', 'SA', 5, { shirt: '#007a4d', k2: '#ffb81c', k3: '#ffffff', trouser: '#007a4d', cap: '#004d30', pat: 6, ink: '#ffffff', ui: '#007a4d', ui2: '#ffb81c' }, [0, 5, 1, 6], `Ruan Dekker|L|WK|-|87|90|0|88|Gap Finder
Riaan Rickert|L|BAT|-|84|87|0|80|Pace Ace
Adriaan Marais|R|BAT|OB|87|84|48|90|Anchor,Safe Hands|c
Themba Mokoena|R|BAT|OB|84|91|34|84|360°
Dirk Millard|L|BAT|-|84|94|0|88|Finisher,Chaser
Hennie Klopper|R|WK|-|86|95|0|82|Spin Basher,Power Hitter
Marius Janse|R|AR|LF|70|82|86|80|New Ball
Corne Vosloo|R|AR|RFM|74|74|78|80|Swing King
Kiran Naidoo|R|BWL|SLA|40|52|87|78|Miser
Sipho Khumalo|L|BWL|RF|30|44|92|78|Express,Partnership Breaker
Pieter Grobler|R|BWL|RF|18|24|87|74|Express
Lwazi Dlamini|R|BAT|-|84|66|0|82|Anchor
Lindani Ngcobo|R|BWL|RFM|14|22|85|72|Death Expert
Yusuf Adams|R|BWL|LWS|16|22|85|72|Mystery
Janco Breytenbach|R|BAT|LB|82|93|34|88|Power Hitter`),
  T('PAK', 'Pakistan', 'PAK', 6, { shirt: '#0b8a4a', k2: '#c9f26b', k3: '#ffffff', trouser: '#0b8a4a', cap: '#054d29', pat: 3, ink: '#ffffff', ui: '#0b8a4a', ui2: '#c9f26b' }, [3, 2, 4, 3], `Sarim Ayaz|L|BAT|OB|84|89|50|82|Gap Finder
Bilal Qureshi|R|BAT|OB|90|78|20|84|Anchor|c
Rehan Mahmood|R|WK|-|87|78|0|90|Chaser,Sprinter
Faraz Zaheer|L|BAT|SLA|84|91|24|82|Power Hitter
Adeel Siddiqui|R|AR|OB|81|80|70|80|Spin Basher
Imtiaz Rana|R|AR|OB|78|90|66|76|Finisher
Shahzeb Khattak|R|AR|LB|72|82|80|90|Athlete
Waqas Durrani|L|AR|SLA|70|78|82|78|Miser,New Ball
Zohaib Afsar|L|BWL|LF|34|60|92|78|Swing King,New Ball
Haider Baloch|R|BWL|RF|16|30|87|74|Express,Death Expert
Nauman Tariq|R|BWL|RF|22|36|88|74|Partnership Breaker
Arsalan Shafi|R|BAT|-|83|68|0|84|Pace Ace
Saad Lodhi|L|BAT|SLA|82|62|24|80|Anchor
Ubaid Ansari|R|BWL|LB|14|18|85|70|Mystery
Hassan Alvi|R|BWL|RFM|28|52|82|78|Death Expert`),
  T('WIN', 'West Indies', 'WI', 7, { shirt: '#7b0f34', k2: '#f4c430', k3: '#ffffff', trouser: '#7b0f34', cap: '#520a22', pat: 3, ink: '#ffffff', ui: '#8d1440', ui2: '#f4c430' }, [6, 5, 6, 5], `Brandon Kingsley|R|BAT|-|83|89|0|82|Gap Finder
Elroy Charlery|L|BAT|-|82|94|0|80|Power Hitter
Shane Hopewell|R|WK|-|87|82|0|86|Anchor|c
Nikolai Baptiste|L|WK|-|85|96|0|82|Spin Basher,Power Hitter
Shamar Hetherington|L|BAT|-|81|94|0|86|Finisher
Denzel Cumberbatch|R|AR|RM|80|95|55|88|Pace Ace
Andre Rawlins|R|AR|RF|79|98|78|86|Finisher,Power Hitter
Keon Alleyne|R|AR|RFM|72|92|78|80|Death Expert
Akeem Husbands|L|BWL|SLA|40|58|86|80|New Ball
Alvaro Josiah|R|BWL|RF|28|46|89|78|Express
Gavin Mootoo|L|BWL|SLA|24|34|83|74|Big Turner
Tyrell Chandler|R|AR|OB|78|70|76|82|Anchor
Kemar Mayhew|L|AR|RFM|80|90|68|80|Pace Ace
Jaden Seabrooke|L|BWL|RFM|18|24|86|74|Swing King
Odean McLeish|L|BWL|LFM|16|30|82|72|Mystery`),
  T('SRI', 'Sri Lanka', 'SL', 8, { shirt: '#123a9c', k2: '#f7b500', k3: '#e8e8e8', trouser: '#123a9c', cap: '#0c2566', pat: 5, ink: '#ffffff', ui: '#123a9c', ui2: '#f7b500' }, [4, 5, 5, 4], `Pasindu Nirmal|R|BAT|-|86|84|0|82|Gap Finder
Kavindu Wijeratne|R|WK|-|85|87|0|84|Spin Basher
Kasun Peiris|L|BAT|-|82|91|0|80|Power Hitter
Chamod Gunasekara|L|BAT|OB|84|84|52|82|Chaser|c
Kalana Madushan|L|AR|OB|86|78|66|86|Anchor
Dinuka Senanayake|R|AR|RM|77|91|64|82|Finisher
Wasantha Hapuarachchi|R|AR|LB|72|84|91|84|Mystery,Partnership Breaker
Dilan Weerakoon|L|AR|SLA|68|68|81|82|Miser
Malith Thilakarathne|R|BWL|OB|26|34|87|78|Mystery,New Ball
Mihira Pathirage|R|BWL|RF|14|22|88|72|Death Expert,Express
Dhanuka Chandrasiri|R|BWL|RF|24|38|86|76|Express
Sandun Abeysinghe|R|BAT|-|81|74|0|82|Anchor
Avindu Fonseka|R|BAT|-|80|84|0|82|Pace Ace
Asiri Ferdinando|R|BWL|RFM|12|20|83|72|Swing King
Prabhath Jayalath|R|BWL|SLA|24|30|84|74|Big Turner`),
  T('BAN', 'Bangladesh', 'BAN', 9, { shirt: '#006a4e', k2: '#f42a41', k3: '#ffffff', trouser: '#006a4e', cap: '#00402f', pat: 1, ink: '#ffffff', ui: '#006a4e', ui2: '#f42a41' }, [4, 3, 5, 4], `Tanvir Hasnat|L|BAT|-|81|88|0|80|Gap Finder
Lipon Dastidar|R|WK|-|84|84|0|86|Pace Ace|c
Nazmul Shikder|L|BAT|OB|82|74|28|84|Anchor
Touhid Rahat|R|BAT|OB|82|84|22|84|Spin Basher
Mehrab Mizan|R|AR|OB|76|66|85|82|Miser
Mahfuz Rahim|R|AR|OB|77|84|62|76|Finisher
Jakir Alam|R|WK|-|77|88|0|82|Finisher
Rashed Hossain|R|AR|LB|54|78|83|80|Big Turner
Tareq Ahmed|R|BWL|RF|30|48|87|74|New Ball,Express
Mostafa Rayhan|L|BWL|LFM|14|22|89|72|Mystery,Death Expert
Shoaib Islam|L|BWL|LF|18|30|83|72|Swing King
Pavel Emon|L|BAT|-|79|87|0|80|Power Hitter
Moin Haque|L|BAT|SLA|81|58|32|80|Anchor
Tajul Bhuiyan|L|BWL|SLA|28|32|85|72|Big Turner
Tanjim Sarkar|R|BWL|RFM|26|36|82|76|Partnership Breaker`),
  T('AFG', 'Afghanistan', 'AFG', 10, { shirt: '#1246b5', k2: '#d32011', k3: '#ffffff', trouser: '#1246b5', cap: '#0b2a70', pat: 6, ink: '#ffffff', ui: '#1b55cf', ui2: '#e2402f' }, [2, 3, 2, 3], `Rahman Gul Stanik|R|WK|-|86|93|0|84|Power Hitter,Gap Finder
Idris Zahir|R|BAT|-|85|78|0|84|Anchor
Sediq Amiri|L|BAT|SLA|80|84|24|80|Pace Ace
Azim Wardak|R|AR|RFM|83|88|79|82|Finisher
Najib Zaland|L|BAT|-|79|90|0|80|Spin Basher
Murad Noorzai|R|AR|OB|78|86|81|80|Miser|c
Karim Jalal|R|AR|RM|73|84|72|82|Sprinter
Rashad Khpalwak|R|AR|LB|58|86|95|88|Mystery,Partnership Breaker
Noorullah Achakzai|R|BWL|LWS|20|34|88|74|Big Turner
Farid Fazli|R|BWL|LFM|12|18|87|72|Swing King,New Ball
Navid Haqyar|R|BWL|RFM|18|30|85|74|Death Expert
Rahmat Sherzad|R|BAT|LB|82|68|34|82|Anchor
Hashim Popal|L|BAT|OB|80|62|20|80|Anchor
Mujtaba Safi|R|BWL|OB|22|36|86|72|Mystery
Gulab Nasiri|R|AR|RFM|74|84|72|80|Power Hitter`)
];

export function rng(seed) { let s = seed >>> 0 || 1; return () => { s = (s + 0x6D2B79F5) | 0; let t = Math.imul(s ^ (s >>> 15), 1 | s); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
const hash = s => { let h = 2166136261; for (const c of s) h = Math.imul(h ^ c.charCodeAt(0), 16777619); return h >>> 0; };
export const SKIN = ['#eebf9f', '#dfa982', '#cc9468', '#b57c52', '#9c6642', '#7c4d31', '#573524'];
const HAIR = ['#120c09', '#1b120c', '#2a1a10', '#4a2f1a', '#7a5128', '#a8763a'];
const cl = (v, a = 5, b = 99) => Math.max(a, Math.min(b, Math.round(v)));

// one body for everyone: hair cut, beard, height, skin and face make each player a different person
export const HAIRS = ['Short', 'Full', 'Cropped', 'Tousled', 'Curly', 'Collar length', 'Tied back'];
// name, how thick, which part of the face (0 all, 1 moustache, 2 goatee, 3 chin strap, 4 moustache over stubble), and hair that stands off the face
export const BEARDS = [['Clean shaven', 0, 0], ['Stubble', .35, 0], ['Short beard', .65, 0], ['Full beard', 1, 0], ['Moustache', 1, 1], ['Goatee', 1, 2], ['Chin strap', .9, 3], ['Moustache and stubble', 1, 4], ['Thick beard', 1, 0, 0], ['Long beard', 1, 0, 1]];
export const beardOf = L => L.bs ?? [0, .35, .65, 1].reduce((a, v, i, q) => Math.abs(v - (L.beard || 0)) < Math.abs(q[a] - (L.beard || 0)) ? i : a, 0);
const shuffle = (a, r) => { for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };
// which of the master bodies a player has: 2 fast bowler, 1 power batter, 0 spinner and slighter players
const bodyOf = (p, i) => isPace(p.bowl) && p.bw > 75 ? 2 : p.pow >= 80 ? 1 : isSpin(p.bowl) && p.bw > 75 || p.role === 'WK' ? 0 : i % 2 * 2;
function dealLooks(id, P) {
  const r = rng(hash(id + 'looks')), n = P.length; let H, B;
  for (let k = 0; k < 200; k++) {
    H = shuffle([0, 0, 0, 2, 2, 2, 1, 1, 3, 3, 3, 4, 4, 5, 6], r); B = shuffle([0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 5, 6, 7, 8, 9], r);
    P.forEach((p, i) => { const t = p.look.tone; if (t >= 5 && (H[i] === 1 || H[i] === 5)) H[i] = 4; if (t < 2 && H[i] === 4) H[i] = 3; });
    if (new Set(P.map((p, i) => H[i] * 10 + B[i])).size === n) break;
  }
  const key = P.map(p => r() + (isPace(p.bowl) && p.bw > 75 ? .45 : p.role === 'WK' ? -.35 : 0)), rank = key.map(k => key.filter(q => q < k).length); // fast bowlers tend to be tall, keepers short
  P.forEach((p, i) => { p.look.style = H[i]; p.look.bs = B[i]; p.look.beard = BEARDS[B[i]][1]; p.look.h = +((170 + 2 * rank[i]) / 182).toFixed(3); p.look.build = bodyOf(p, i); });
}
// saves from before these looks: players nobody had edited take the new ones
export function freshLooks(teams) { const D = buildTeams(), old = buildTeams(true); for (const t of teams) for (const p of t.players) { if (!p.look || p.look.bs !== undefined) continue; const f = T => T.find(q => q.id === t.id)?.players.find(q => q.id === p.id)?.look, a = f(old), b = f(D); if (a && ['tone', 'hair', 'style', 'beard', 'h', 'build'].every(k => a[k] === p.look[k])) Object.assign(p.look, { style: b.style, bs: b.bs, beard: b.beard, h: b.h, build: b.build }); } }
export function buildTeams(plain) {
  return RAW.map(t => {
    const used = new Set();
    const players = t.rows.trim().split('\n').map((row, i) => {
      const [name, hand, role, bowl, bat, pow, bw, fld, sk, cap] = row.split('|'), r = rng(hash(t.id + name)); let num; do num = 1 + Math.floor(r() * 98); while (used.has(num)); used.add(num);
      const B = +bat, W = +bw, j = k => (r() - .5) * k, fair = t.tones[Math.floor(r() * t.tones.length)], light = fair < 2;
      return {
        id: t.id + i, name, num, hand, role, bowl, throwArm: armOf(bowl), cap: cap === 'c', skills: sk ? sk.split(',') : [],
        bat: B, pow: +pow, tim: cl(B + j(8)), vsPace: cl(B + j(10)), vsSpin: cl(B + j(10)), run: cl(70 + j(40) + (sk?.includes('Sprinter') ? 15 : 0)), temp: cl(B * .8 + 15 + j(16)),
        bw: W, pace: BOWL[bowl][1] ? Math.round(BOWL[bowl][1] + j(8) + (sk?.includes('Express') ? 6 : 0)) : 0, acc: W ? cl(W + j(8)) : 10, mov: W ? cl(W + j(12)) : 10, stam: W ? cl(74 + j(30)) : 40,
        fld: +fld, look: { tone: fair, hair: light ? HAIR[Math.floor(r() * 6)] : HAIR[Math.floor(r() * 3)], style: r() < .62 ? 0 : 1, beard: r() < .3 ? 0 : +(r() * .9 + .1).toFixed(2), build: r() < .4 ? 0 : r() < .55 ? 1 : 2, h: +(0.965 + r() * .085 + (isPace(bowl) && W > 75 ? .03 : 0)).toFixed(3), celeb: Math.floor(r() * 22), ton: Math.floor(r() * 10) }
      };
    });
    if (!plain) dealLooks(t.id, players);
    return { id: t.id, name: t.name, code: t.code, rank: t.rank, kit: t.kit, players, xi: defaultXI(players), };
  });
}
// first eleven rows are the default side, in batting order
export const defaultXI = P => P.slice(0, 11).map(p => p.id);

export const VENUES = [
  { id: 'river', name: 'Riverfront Arena', city: 'Ahmedabad', pitch: 'Flat', size: 72, tiers: 3, roof: 1, tint: '#e8833a', seats: ['#e8833a', '#f2f2f2', '#2c5fb3'], hills: 0 },
  { id: 'harbour', name: 'Harbour Oval', city: 'Sydney', pitch: 'Balanced', size: 71, tiers: 2, roof: 1, tint: '#2f7d5b', seats: ['#2f7d5b', '#d8d8d8', '#b7a269'], hills: 1 },
  { id: 'kings', name: 'Kings Meadow', city: 'London', pitch: 'Green', size: 68, tiers: 2, roof: 0, tint: '#eef0f2', seats: ['#eceff1', '#c9d1d6', '#6f8fae'], hills: 2 },
  { id: 'cape', name: 'Table View Park', city: 'Cape Town', pitch: 'Bouncy', size: 67, tiers: 1, roof: 0, tint: '#4b88a2', seats: ['#4b88a2', '#e6e6e6', '#d3a24c'], hills: 3 },
  { id: 'bay', name: 'Emerald Bay Oval', city: 'Bridgetown', pitch: 'Balanced', size: 68, tiers: 1, roof: 1, tint: '#f0b429', seats: ['#f0b429', '#1c7c8c', '#f4f4f4'], hills: 1 },
  { id: 'crown', name: 'Desert Crown Stadium', city: 'Dubai', pitch: 'Dry', size: 70, tiers: 2, roof: 1, tint: '#c9b98f', seats: ['#c9b98f', '#33658a', '#f6f6f6'], hills: 0 },
  { id: 'lanka', name: 'Palm Court Ground', city: 'Colombo', pitch: 'Turning', size: 66, tiers: 1, roof: 0, tint: '#3066be', seats: ['#3066be', '#f7b500', '#f0f0f0'], hills: 1 }
];
// pace / bounce / seam / turn multipliers and how fast the surface wears in a Test
export const PITCHES = {
  Flat: { pace: 1, bounce: .98, seam: .55, turn: .6, wear: .8, bat: 6, note: 'Runs on offer. Bowlers need variety.' }, Balanced: { pace: 1, bounce: 1, seam: 1, turn: 1, wear: 1, bat: 0, note: 'Something for everyone.' },
  Green: { pace: 1.03, bounce: 1.05, seam: 1.8, turn: .5, wear: .7, bat: -5, note: 'Seam movement early on. Bowl first.' }, Bouncy: { pace: 1.05, bounce: 1.16, seam: 1.2, turn: .7, wear: .8, bat: -2, note: 'Steep bounce. Fast bowlers love it.' },
  Dry: { pace: .97, bounce: .94, seam: .7, turn: 1.5, wear: 1.5, bat: -2, note: 'Will turn more as it wears. Bat first.' }, Turning: { pace: .95, bounce: .95, seam: .5, turn: 1.9, wear: 1.4, bat: -4, note: 'Spinners in play from ball one.' }
};
