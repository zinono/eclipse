// Le jeu, côté serveur : lit une map publiée, calcule ses étoiles et rejoue une partie touche par touche.
// Mêmes règles que scripts/play.gd et scripts/game.gd ; tout changement là-bas se reporte ici.
const FRAPPE = [0.02, 0.045, 0.09, 0.135], TOT = 0.2, LACHER = [0.07, 0.13, 0.2];
export const MODS = { EZ: 0.5, NF: 0.5, HR: 1.15, HD: 1.1, FI: 1.1, FL: 1.2, SD: 1, MR: 1, RD: 1 };
export const multi = (mods, vitesse) => {
  const r = vitesse / 100;
  return mods.reduce((a, m) => a * MODS[m], r >= 1 ? 1 + (r - 1) * 0.5 : Math.max(0.2, 1 - (1 - r) * 2));
};

/** Étoiles d'un côté : densité soutenue, répétitions de voie, accords. */
export function etoiles(c) {
  if (!c.length) return 0;
  const w = new Map(), la = [-9, -9, -9, -9];
  let av = -9;
  for (const [t, l, d] of c) {
    let v = 1;
    if (t - la[l] < 0.22) v += 0.35;
    if (Math.abs(t - av) < 0.005) v *= 0.8;
    if (d > 0) v += 0.25;
    la[l] = av = t;
    const k = Math.floor(t / 4);
    w.set(k, (w.get(k) || 0) + v);
  }
  const a = [...w.values()].sort((x, y) => x - y);
  const haut = a[Math.floor((a.length - 1) * 0.92)] / 4, milieu = a[a.length >> 1] / 4;
  return 0.52 * Math.pow(haut * 0.75 + milieu * 0.25, 0.92);
}
/** Étoiles du chemin suivi : une partie jouée à moitié côté Lune vaut la moitié de chaque côté. */
export const chemin = (soleil, lune, part) => (lune > 0 && part > 0 ? Math.pow(Math.pow(soleil, 1.9) * (1 - part) + Math.pow(lune, 1.9) * part, 1 / 1.9) : soleil);

const rond = (x) => Math.round(x * 100) / 100;
/** Fiche d'une carte : tout ce que le jeu de l'auteur n'a pas à déclarer. */
export function fiche(c, portes) {
  const lune = c.lune.length > 0 && portes.length > 0;
  const frappes = (a) => a.reduce((n, x) => n + (x[2] > 0 ? 2 : 1), 0);
  return { notes: lune ? Math.min(c.soleil.length, c.lune.length) : c.soleil.length, max: Math.max(1, frappes(c.soleil) + frappes(c.lune)), portes: portes.length, etoiles: rond(Math.min(15, etoiles(c.soleil))), lune: lune ? rond(Math.min(15, etoiles(c.lune))) : 0 };
}

async function gonfler(octets, format, max) {
  const l = new Blob([octets]).stream().pipeThrough(new DecompressionStream(format)).getReader();
  const m = [];
  let n = 0;
  for (;;) {
    const { done, value } = await l.read();
    if (done) break;
    n += value.length;
    if (n > max) { await l.cancel(); throw new Error('trop long'); }
    m.push(value);
  }
  const o = new Uint8Array(n);
  let k = 0;
  for (const x of m) { o.set(x, k); k += x.length; }
  return o;
}
const note = (n) => Array.isArray(n) && n.length === 3 && n.every((x) => typeof x === 'number' && Number.isFinite(x)) && n[0] >= 0 && n[0] <= 7200 && n[2] >= 0 && n[2] <= 7200 && [0, 1, 2, 3].includes(n[1]);
/** Les cartes d'un fichier .eclipse, sans toucher à sa musique. Renvoie null s'il est abîmé. */
export async function lireMap(tampon) {
  try {
    const v = new DataView(tampon), u = new Uint8Array(tampon);
    let k = u.length - 22;
    const bas = Math.max(0, u.length - 65557);
    while (k >= bas && v.getUint32(k, true) !== 0x06054b50) k--;
    if (k < bas) return null;
    let p = v.getUint32(k + 16, true), brut = null;
    const nb = v.getUint16(k + 10, true);
    if (nb < 1 || nb > 2) return null;
    for (let i = 0; i < nb; i++) {
      if (v.getUint32(p, true) !== 0x02014b50) return null;
      const ln = v.getUint16(p + 28, true), nom = new TextDecoder().decode(u.subarray(p + 46, p + 46 + ln));
      if (nom === 'niveau.json') {
        const mode = v.getUint16(p + 10, true), serre = v.getUint32(p + 20, true), la = v.getUint32(p + 42, true);
        const de = la + 30 + v.getUint16(la + 26, true) + v.getUint16(la + 28, true), b = u.subarray(de, de + serre);
        brut = mode === 0 ? b : mode === 8 ? await gonfler(b, 'deflate-raw', 12000000) : null;
      }
      p += 46 + ln + v.getUint16(p + 30, true) + v.getUint16(p + 32, true);
    }
    if (!brut) return null;
    const d = JSON.parse(new TextDecoder().decode(brut));
    if (!Array.isArray(d.order) || !d.charts || d.order.length > 40) return null;
    const portes = (Array.isArray(d.gates) ? d.gates : []).filter((x) => Number.isFinite(x)).sort((a, b) => a - b);
    const cartes = {};
    for (const n of d.order) {
      const c = d.charts[n];
      if (typeof n !== 'string' || !c) return null;
      const o = {};
      for (const s of ['soleil', 'lune']) {
        o[s] = c[s] || [];
        if (!Array.isArray(o[s]) || o[s].length > 30000 || !o[s].every(note)) return null;
        o[s].sort((a, b) => a[0] - b[0]);
      }
      cartes[n] = o;
    }
    return { bpm: Number.isFinite(d.bpm) ? d.bpm : 120, portes, cartes, dapres: typeof d.dapres === 'string' ? d.dapres : '' };
  } catch { return null; }
}

/** Variables écrites par Godot (var_to_bytes) : seulement les types d'une partie enregistrée. */
function variable(v, p) {
  const h = v.getUint32(p.i, true), type = h & 0xffff, large = (h >>> 16) & 1;
  p.i += 4;
  if (type === 1) { p.i += 4; return v.getUint32(p.i - 4, true) !== 0; }
  if (type === 2) { const x = large ? Number(v.getBigInt64(p.i, true)) : v.getInt32(p.i, true); p.i += large ? 8 : 4; return x; }
  if (type === 3) { const x = large ? v.getFloat64(p.i, true) : v.getFloat32(p.i, true); p.i += large ? 8 : 4; return x; }
  if (type === 4) {
    const n = v.getUint32(p.i, true);
    const s = new TextDecoder().decode(new Uint8Array(v.buffer, v.byteOffset + p.i + 4, n));
    p.i += 4 + n + ((4 - (n % 4)) % 4);
    return s;
  }
  if (type === 27 || type === 28) {
    if (h >>> 16) throw new Error('type');
    const n = v.getUint32(p.i, true) & 0x7fffffff;
    p.i += 4;
    if (n > 200) throw new Error('taille');
    if (type === 28) return Array.from({ length: n }, () => variable(v, p));
    const o = Object.create(null);
    for (let i = 0; i < n; i++) { const c = variable(v, p); o[c] = variable(v, p); }
    return o;
  }
  if (type === 30) {
    const n = v.getUint32(p.i, true);
    p.i += 4;
    if (p.i + n * 4 > v.byteLength) throw new Error('taille');
    const a = new Int32Array(n);
    for (let i = 0; i < n; i++, p.i += 4) a[i] = v.getInt32(p.i, true);
    return a;
  }
  throw new Error('type');
}
export async function lireRejeu(s) {
  try {
    const o = Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
    const b = await gonfler(o.subarray(4), 'deflate', 2000000);
    const [h, t] = variable(new DataView(b.buffer, b.byteOffset, b.length), { i: 0 });
    if (!(t instanceof Int32Array) || t.length % 2 || !Array.isArray(h.perm) || [...h.perm].sort().join() !== '0,1,2,3' || !Array.isArray(h.mods)) return null;
    for (let i = 0; i < t.length; i += 2) if (t[i + 1] < 0 || t[i + 1] > 11 || (i && t[i] < t[i - 2])) return null;
    return { v: h.v || 1, perm: h.perm, mods: h.mods, vitesse: h.vitesse, empreinte: h.empreinte, touches: t };
  } catch { return null; }
}

/** Rejoue une partie. `facile` : aides de la difficulté du même nom. */
export function jouer({ bpm, portes, soleil, lune, facile }, { v, perm, mods, vitesse, touches }) {
  const spb = 60 / bpm, r = vitesse / 100, mu = multi(mods, vitesse), guide = portes.length === 0;
  const win = (facile && !guide ? 1.25 : 1) * r * (mods.includes('EZ') ? 1.4 : mods.includes('HR') ? 0.7 : 1);
  const seg = [], cote = [], tete = [], nb = portes.length + 1;
  for (let i = 0; i < nb; i++) { seg.push([[], []]); cote.push(0); tete.push([0, 0]); }
  [soleil, lune].forEach((c, k) => {
    let s = 0;
    for (const [t, l, d] of c) {
      while (s < portes.length && t > portes[s]) s++;
      seg[s][k].push({ t, l: perm[l], d, e: 0, k });
    }
  });
  const porte = portes.map(() => 0), tenu = [null, null, null, null], n = [0, 0, 0, 0];
  const total = Math.max(1, (soleil.length + lune.length) / (lune.length ? 2 : 1));
  const charge = Math.min(2.6, Math.max(0.15, 400 / total)), debut = soleil.length ? soleil[0][0] : 0;
  let t = -4 * spb - 1.4 * r, clairT = 0, clair = 1, jauge = 0, couronne = -99, cotes = 0, combo = 0, max = 0, score = 0, eclats = 0, lunes = 0, ratees = 0, rompues = 0;
  const m = () => (1 + Math.min(combo, 100) / 100) * (cotes === 1 ? 1 + 1.5 * clair : 1) * (t < couronne ? 2 : 1) * mu;
  const juge = (j, x, eclat) => {
    n[j]++;
    if (j === 3) { combo = 0; ratees++; if (cotes === 1) clair = Math.max(0, clair - 0.12); return; }
    max = Math.max(max, ++combo);
    if (x.k === 1) lunes++;
    if (eclat) eclats++;
    score += Math.floor((j === 0 ? (eclat && v >= 2 ? 320 : 300) : j === 1 ? 200 : 100) * m());
    if (t >= couronne) jauge = Math.min(100, jauge + [1, 0.5, 0.1][j] * charge * (guide ? 1 : cotes === 0 ? 1.35 : 0.8));
  };
  const finir = (l, j, eclat) => { const x = tenu[l]; tenu[l] = null; x.e = 2; if (j === 3) rompues++; juge(j, x, eclat); };
  const avancer = (a) => {
    t = a;
    if (t > 0 && !guide) { const b = Math.min(0.5, Math.max(0, t - clairT)) / spb; clair = Math.min(1, Math.max(0, cotes === 1 ? clair - b / 40 : clair + b / 32)); }
    clairT = t;
    for (let g = 0; g < porte.length; g++) if (porte[g] === 0 && t > portes[g] + FRAPPE[3] * win) { porte[g] = 2; ratees = 0; }
    for (let s = 0; s < nb; s++) {
      const li = seg[s][cote[s]];
      let h = tete[s][cote[s]];
      while (h < li.length && li[h].e !== 0) h++;
      tete[s][cote[s]] = h;
      for (; h < li.length && li[h].t + FRAPPE[3] * win < t; h++) if (li[h].e === 0) { li[h].e = 3; juge(3, li[h]); }
      if (h < li.length && li[h].t > t + 1) break;
    }
    for (let l = 0; l < 4; l++) if (tenu[l] && t >= tenu[l].t + tenu[l].d) finir(l, 0, true);
  };
  const frapper = (l) => {
    if (tenu[l]) return;
    let vu = null, tot = null;
    for (let s = 0; s < nb; s++) {
      const li = seg[s][cote[s]];
      for (let h = tete[s][cote[s]]; h < li.length && li[h].t <= t + TOT * win; h++) {
        const x = li[h];
        if (x.e !== 0 || x.l !== l) continue;
        const e = Math.abs(x.t - t);
        if (x.t > t + FRAPPE[3] * win) tot ??= x;
        else if (e <= FRAPPE[3] * win && (!vu || (v >= 2 && e < Math.abs(vu.t - t) * 0.5))) vu = x;
      }
    }
    if (!vu) { if (tot) { tot.e = 3; juge(3, tot); } return; }
    const e = Math.abs(t - vu.t) / win;
    vu.e = 2;
    if (vu.d > 0) { vu.e = 1; tenu[l] = vu; }
    juge(e <= FRAPPE[1] ? 0 : e <= FRAPPE[2] ? 1 : 2, vu, e <= FRAPPE[0]);
  };
  const espace = () => {
    if (t < 0 && !guide) { cotes = 1 - cotes; cote.fill(cotes); return; }
    if (t >= 0 && t <= debut - 4 * r && (!portes.length || portes[0] > debut)) { t = debut - 2.5 * r; return; }
    for (let i = 0; i < porte.length; i++) {
      if (porte[i] !== 0 || Math.abs(portes[i] - t) > FRAPPE[3] * win) continue;
      porte[i] = 1;
      cotes = 1 - cotes;
      for (let s = i + 1; s < nb; s++) cote[s] = cotes;
      score += Math.floor(1000 * m());
      if (t >= couronne) jauge = Math.min(100, jauge + 12);
      if (ratees === 0 && combo >= 16) { score += Math.floor(3000 * mu); if (t >= couronne) jauge = Math.min(100, jauge + 10); }
      ratees = 0;
      return;
    }
  };
  const jusque = (a) => { while (t + 0.05 < a) avancer(t + 0.05); if (a >= t) avancer(a); };
  for (let i = 0; i < touches.length; i += 2) {
    jusque(touches[i] / 10000);
    const k = touches[i + 1] >> 1, bas = touches[i + 1] % 2 === 1;
    if (k < 4 && bas) frapper(k);
    else if (k < 4) { if (tenu[k]) { const e = (tenu[k].t + tenu[k].d - t) / win; finir(k, e <= LACHER[0] ? 0 : e <= LACHER[1] ? 1 : e <= LACHER[2] ? 2 : 3, e <= FRAPPE[0]); } }
    else if (bas && k === 4) espace();
    else if (bas && k === 5 && jauge >= 100 && t >= couronne) { jauge = 0; couronne = t + 16 * spb; }
  }
  let fin = 0;
  for (const c of [soleil, lune]) for (const x of c) fin = Math.max(fin, x[0] + x[2]);
  jusque(fin + 1);
  const f = n[0] + n[1] + n[2] + n[3];
  return { comptes: n, combo: max, score, eclats, frappes: f, lune: f ? lunes / f : 0, rompues };
}
