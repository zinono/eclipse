// Fabrique, pour les essais, des fichiers de map et des parties enregistrées comme le jeu les écrit.
import zlib from 'node:zlib';
import { jouer } from '../src/jeu.js';
const u32 = (x) => { const b = Buffer.alloc(4); b.writeUInt32LE(x >>> 0); return b; };
function variable(x) {
  if (x instanceof Int32Array) return Buffer.concat([u32(30), u32(x.length), Buffer.from(x.buffer)]);
  if (Array.isArray(x)) return Buffer.concat([u32(28), u32(x.length), ...x.map(variable)]);
  if (typeof x === 'number') return Buffer.concat([u32(2), u32(x)]);
  if (typeof x === 'string') { const b = Buffer.from(x); return Buffer.concat([u32(4), u32(b.length), b, Buffer.alloc((4 - (b.length % 4)) % 4)]); }
  return Buffer.concat([u32(27), u32(Object.keys(x).length), ...Object.entries(x).flatMap(([k, v]) => [variable(k), variable(v)])]);
}
export function rejeu({ perm = [0, 1, 2, 3], mods = [], vitesse = 100, empreinte, touches }) {
  const b = variable([{ v: 2, perm, mods, vitesse, empreinte }, Int32Array.from(touches)]);
  return Buffer.concat([u32(b.length), zlib.deflateSync(b)]).toString('base64');
}
/** Une partie du côté Soleil, ou Lune dès le départ, frappée `ecart` secondes trop tard ; une note sur `rate` est oubliée. */
export function partie({ carte, src, nom, empreinte, mods = [], vitesse = 100, ecart = 0, lune = false, rate = 0 }) {
  const c = src.cartes[nom], perm = mods.includes('MR') ? [3, 2, 1, 0] : [0, 1, 2, 3], ev = lune ? [[-1, 9]] : [];
  c[lune ? 'lune' : 'soleil'].forEach(([t, l, d], i) => { if (!rate || (i + 1) % rate) ev.push([t + ecart, perm[l] * 2 + 1], [t + ecart + (d > 0 ? d : 0.03), perm[l] * 2]); });
  ev.sort((a, b) => a[0] - b[0]);
  const touches = Int32Array.from(ev.flatMap(([t, k]) => [Math.round(t * 1e4), k])), q = { v: 2, perm, mods, vitesse, empreinte, touches };
  const v = jouer({ bpm: src.bpm, portes: src.portes, ...c, facile: nom === 'facile' }, q);
  return { carte, empreinte, comptes: v.comptes, combo: v.combo, score: v.score, mods, vitesse, rejeu: rejeu(q), eclats: v.eclats };
}
/** Fichier .eclipse : la carte compressée, puis une fausse musique. */
export function fichierMap(niveau, musique) {
  const l = [], c = [];
  let k = 0;
  for (const [nom, brut] of [['niveau.json', Buffer.from(JSON.stringify(niveau))], ['audio.mp3', musique]]) {
    const n = Buffer.from(nom), z = zlib.deflateRawSync(brut), t = Buffer.alloc(30), e = Buffer.alloc(46);
    t.writeUInt32LE(0x04034b50, 0); t.writeUInt16LE(8, 8); t.writeUInt32LE(z.length, 18); t.writeUInt32LE(brut.length, 22); t.writeUInt16LE(n.length, 26);
    e.writeUInt32LE(0x02014b50, 0); e.writeUInt16LE(8, 10); e.writeUInt32LE(z.length, 20); e.writeUInt32LE(brut.length, 24); e.writeUInt16LE(n.length, 28); e.writeUInt32LE(k, 42);
    l.push(t, n, z); c.push(e, n);
    k += 30 + n.length + z.length;
  }
  const d = Buffer.concat(c), f = Buffer.alloc(22);
  f.writeUInt32LE(0x06054b50, 0); f.writeUInt16LE(2, 8); f.writeUInt16LE(2, 10); f.writeUInt32LE(d.length, 12); f.writeUInt32LE(k, 16);
  return Buffer.concat([...l, d, f]);
}
