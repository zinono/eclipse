// Rejoue les vraies parties et montre l'effet d'un nouveau barème, sans rien écrire en ligne.
// node essais/effet.mjs <dossier avec scores.json rejeux.json maps.json joueurs.json et f/*.eclipse> [fichier.sql]
import fs from 'node:fs';
import { ORIGINAUX } from '../src/originaux.js';
import { CARTES } from '../src/cartes.js';
import { fiche, lireMap, lireRejeu, jouer, chemin } from '../src/jeu.js';
import { valeur, total, tolere } from '../src/scores.js';
const D = process.argv[2], f = (n) => JSON.parse(fs.readFileSync(`${D}/${n}.json`))[0].results;
const maps = {}, sql = [];
for (const m of f('maps')) {
  const b = fs.readFileSync(`${D}/f/${m.id}.eclipse`);
  maps[m.id] = await lireMap(b.buffer.slice(b.byteOffset, b.byteOffset + b.length));
  for (const d of JSON.parse(m.diffs)) {
    const c = fiche(maps[m.id].cartes[d.nom], maps[m.id].portes);
    if (c.notes !== d.notes || c.max !== d.max || c.portes !== d.portes || Math.abs(c.etoiles - d.etoiles) > 0.011) console.log('FICHE DIFFÉRENTE', m.titre, d.nom, d, c);
  }
}
const rejeux = new Map(f('rejeux').map((r) => [r.joueur + r.carte, r.donnees])), par = {};
let mal = 0;
for (const s of f('scores')) {
  const [m, ...q] = s.carte.slice(2).split('/'), nom = q.join('/');
  let p = s.points;
  if (!s.carte.startsWith('i:')) {
    const src = s.carte.startsWith('o:') ? CARTES[m] : maps[m], c = src.cartes[nom], r = await lireRejeu(rejeux.get(s.joueur + s.carte));
    const h = performance.now(), v = jouer({ bpm: src.bpm, portes: src.portes, ...c, facile: nom === 'facile' }, r), ms = performance.now() - h;
    const dit = JSON.parse(s.comptes), bien = tolere(v, { comptes: dit, combo: s.combo, score: s.score });
    if (!bien) mal++;
    const F = fiche(c, src.portes), et = chemin(F.etoiles, F.lune, v.lune) * Math.pow(r.vitesse / 100, 0.92);
    const mods = s.mods.split(' ').filter((x) => /^[A-Z]{2}$/.test(x) && x !== 'DT' && x !== 'HT');
    p = Math.max(p, valeur(et, s.precis, s.plein, mods.reduce((a, x) => a * { EZ: 0.5, NF: 0.5, HR: 1.15, HD: 1.1, FI: 1.1, FL: 1.2 }[x], 1), v.eclats / v.frappes));
    console.log(bien ? 'ok ' : 'NON', s.pseudo, nom.padEnd(18), 'dit', dit.join(), s.combo, s.score, '| rejoué', v.comptes.join(), v.combo, v.score, `| éclats ${Math.round((100 * v.eclats) / v.frappes)} % lune ${Math.round(100 * v.lune)} % | ${s.points.toFixed(1)} → ${p.toFixed(1)} pp | ${ms.toFixed(1)} ms`);
    if (p > s.points + 0.001) sql.push(`UPDATE scores SET points = ${p}, eclats = ${v.eclats} WHERE joueur = '${s.joueur}' AND carte = '${s.carte.replaceAll("'", "''")}' AND score = ${s.score};`);
  }
  (par[s.joueur] ??= []).push(p);
}
for (const j of f('joueurs')) console.log(j.pseudo.padEnd(10), Math.round(j.points), '→', Math.round(total((par[j.id] || []).filter((x) => x > 0).sort((a, b) => b - a))));
console.log(mal ? `${mal} partie(s) refusée(s) à tort` : 'toutes les vraies parties sont acceptées');
if (process.argv[3]) fs.writeFileSync(process.argv[3], sql.join('\n') + '\n');
