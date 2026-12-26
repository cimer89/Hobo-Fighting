/* Generuje wektory testowe silnika walki z wersji przeglądarkowej (engine/combat.js).
   node gen_vectors.js <ścieżka do combat.js> <wyjście.jsonl> [liczba]   (JOURNAL=1 – z dziennikiem)
   Każda linia: {"in": wejście Combat.run, "out": znormalizowany wynik}. Test w Unity liczy to samo w C# i porównuje. */
const Combat = require(process.argv[2]);
const fs = require('fs');
const N = +(process.argv[4] || 1500);
const D = [[1, 0], [1, -1], [0, -1], [-1, 0], [-1, 1], [0, 1]];
const CH = ['Wiatrak', 'Długi', 'Żyleta', 'Byku', 'Ciotka', 'Pasterz', 'Truchel', 'Sierżant Przemo'];
const rnd = Combat.rng('wektory-hobo');
const ri = k => Math.floor(rnd() * k), pick = a => a[ri(a.length)];
const dist = (q, r) => Math.max(Math.abs(q), Math.abs(r), Math.abs(q + r));
function cells(br) { const o = []; for (let q = -br; q <= br; q++) for (let r = -br; r <= br; r++) if (dist(q, r) <= br) o.push([q, r]); return o }
function near(c, br, k) { return cells(br).filter(x => dist(x[0] - c[0], x[1] - c[1]) <= k) }
function action(ch, pos, ph, br, hasSheep, tb) {
  const all = cells(br), t = rnd();
  if (ch === 'Byku') { if (ph > 0 && t < 0.45) return { t: 'atk', m: null, d: ri(6) }; return { t: 'move', m: pick(near(pos, br, 2)), d: null } }
  if (ch === 'Truchel') { if (t < 0.5) return { t: 'atk', m: null, d: ri(6) }; return { t: 'move', m: pick(all), d: null } }
  if (ch === 'Pasterz') {
    const u = rnd();
    if (u < 0.25) return { t: 'move', m: pick(near(pos, br, 1)), d: null };
    if (u < 0.45) return { t: 'summon', m: pick(near(pos, br, 1)), d: null };
    if (u < 0.6) return { t: 'smove', m: pick(all), d: null };
    if (u < 0.75 && tb) return { t: 'staff', m: null, d: ri(6) };
    return { t: 'atk', m: null, d: ri(6) }
  }
  if (ch === 'Sierżant Przemo' && t < 0.3) return { t: 'drone', m: rnd() < 0.6 ? pick(all) : null, d: null };
  if (ch === 'Żyleta' && tb && ph === 0 && t < 0.25) return { t: 'aim', m: null, d: ri(6) };
  if (ch === 'Żyleta' && tb && ph === 1 && t < 0.4) return { t: 'snipe', m: null, d: null };
  if (t < 0.55) return { t: 'atk', m: null, d: ri(6) };
  return { t: 'move', m: pick(near(pos, br, 1)), d: null }
}
const out = [];
for (let n = 0; n < N; n++) {
  const np = 2 + ri(3), br = np === 2 && rnd() < 0.6 ? 2 : 3, tb = rnd() < 0.25, team = np === 4 && rnd() < 0.3;
  const pool = CH.slice(); for (let i = pool.length - 1; i > 0; i--) { const j = ri(i + 1);[pool[i], pool[j]] = [pool[j], pool[i]] }
  const all = cells(br), round = 1 + ri(12);
  const fighters = pool.slice(0, np).map((ch, i) => {
    const pos = rnd() < 0.15 && i > 0 ? null : pick(all);
    return { id: 'p' + i, ch, pos, hp: 1 + ri(5), plan: [], sh: rnd() < 0.15, dmgb: rnd() < 0.15, drone: ch === 'Sierżant Przemo' ? ri(3) : 0, sheep: ch === 'Pasterz' && rnd() < 0.6 ? pick(all) : null, dg: undefined, tm: team ? (i % 2 ? 'B' : 'A') : null }
  });
  /* część postaci startuje na tym samym polu (kolizje) */
  fighters.forEach((f, i) => { if (!f.pos) f.pos = fighters[ri(i)].pos.slice() });
  fighters.forEach(f => {
    let pos = f.pos; const nph = f.ch === 'Długi' ? 3 : (rnd() < 0.05 ? 3 : 2);
    for (let ph = 0; ph < nph; ph++) { const a = action(f.ch, pos, ph, br, !!f.sheep, tb); if (rnd() < 0.12) a.bd = true; f.plan.push(a); if (a.t === 'move') pos = a.m }
    if (rnd() < 0.1) f.dg = pick(all);
  });
  const pushes = {}; fighters.forEach(f => { if (f.ch === 'Ciotka' && rnd() < 0.6) pushes[f.id] = pick(all) });
  const puddles = []; for (let k = ri(3); k > 0; k--) puddles.push({ k: pick(all).join(','), o: pick(fighters).id, r0: round - 1, b: ri(2) });
  const rules = { tb, pnb: tb && rnd() < 0.7, zone: [3, 2, 1, 0][ri(4)], br, selfLand: tb && rnd() < 0.3, zylR: 9, zyl2: 2 };
  const input = { round, seed: 'vec:' + n, rules, fighters, pushes, puddles };
  let S; try { S = Combat.run(JSON.parse(JSON.stringify(input))) } catch (e) { continue }
  const o = {
    fighters: S.map(x => ({ id: x.id, pos: x.pos, hp: x.hp, out: x.out, sh: x.sh, shUsed: x.shUsed, dmgb: x.dmgb, dmgbUsed: x.dmgbUsed, moved: x.moved, cancel3: x.cancel3, drone: x.drone, pts: x.pts, log: x.log })),
    ev: S.ev, pend: S.pend, sheep: S.sheep, droneOn: S.droneOn, pudNew: S.pudNew, pudAll: S.pudAll
  };
  /* JOURNAL=1: wektory także z dziennikiem rundy (S.journal) */
  if (process.env.JOURNAL) o.journal = S.journal;
  out.push(JSON.stringify({ in: input, out: o }));
}
fs.writeFileSync(process.argv[3], out.join('\n') + '\n');
console.log('wektory:', out.length);
