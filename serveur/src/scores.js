// Scores, classements, profils publics.
import { refuse, maintenant, nombre, entier, frein, simple } from './outils.js';
import { ORIGINAUX } from './originaux.js';
import { CARTES } from './cartes.js';
import { MODS, multi, chemin, jouer, lireMap, lireRejeu } from './jeu.js';
import { profil } from './comptes.js';

/** Étoiles et nombre de notes d'une carte : « o:id/diff » d'origine, « c:map/diff » de la communauté, « i:empreinte » importée, sans points. */
async function carte(env, x) {
  if (typeof x !== 'string' || x.length > 120) refuse('valeur');
  if (x.startsWith('o:')) return Object.hasOwn(ORIGINAUX, x.slice(2)) ? ORIGINAUX[x.slice(2)] : refuse('introuvable', 404);
  if (x.startsWith('c:')) {
    const [m, ...n] = x.slice(2).split('/');
    const r = await env.DB.prepare("SELECT diffs, rev, fichier FROM maps WHERE id = ? AND etat = 'publie'").bind(m).first();
    const nom = n.join('/'), d = r && JSON.parse(r.diffs).find((q) => q.nom === nom);
    return d ? { ...d, map: m, rev: r.rev, fichier: r.fichier } : refuse('introuvable', 404);
  }
  if (/^i:[0-9a-f]{32}$/.test(x)) return { etoiles: 0, notes: 0 };
  refuse('valeur');
}
/** Notes d'une map publiée, gardées à part de sa musique. Une map plus ancienne que ce contrôle est lue à sa première partie. */
export async function notes(env, x, rev, fichier) {
  const nom = `notes|${x}|${rev}`;
  let d = await env.FICHIERS.get(nom, 'json');
  if (!d) {
    const b = await env.FICHIERS.get(fichier, 'arrayBuffer');
    if (!b) refuse('occupe', 503);
    d = (await lireMap(b)) || refuse('abime');
    await env.FICHIERS.put(nom, JSON.stringify(d));
  }
  return d;
}
/** Rejoue la partie envoyée sur la vraie carte. Refuse si elle manque ou si elle ne donne pas ce résultat. */
async function verifier(env, cle, c, rejeu, dit) {
  const r = rejeu && (await lireRejeu(rejeu));
  if (!r) refuse('sans_rejeu');
  if (r.vitesse !== dit.vitesse || [...r.mods].sort().join() !== [...dit.mods].sort().join() || r.empreinte !== c.empreinte) refuse('incoherent');
  const droit = r.mods.includes('MR') ? '3,2,1,0' : '0,1,2,3';
  if (!r.mods.includes('RD') && r.perm.join() !== droit) refuse('incoherent');
  const [m, ...n] = cle.slice(2).split('/'), nom = n.join('/');
  const src = c.map ? await notes(env, m, c.rev, c.fichier) : CARTES[m];
  if (!src.cartes[nom]) refuse('abime');
  const v = jouer({ bpm: src.bpm, portes: src.portes, ...src.cartes[nom], facile: nom === 'facile' }, r);
  if (!tolere(v, dit)) refuse('incoherent');
  return v;
}
/** Refait le total de quelques joueurs, quand des scores ont disparu. */
export const refaire = (env, ids) => env.DB.prepare(`UPDATE joueurs SET points = COALESCE((SELECT SUM(q.p * pow(0.95, q.r)) FROM (SELECT s.points p, ROW_NUMBER() OVER (ORDER BY s.points DESC) - 1 r FROM scores s WHERE s.joueur = joueurs.id AND s.points > 0) q WHERE q.r < 1000), 0)
  + (1250.0 / 3) * (1 - pow(0.995, MIN(1000, (SELECT COUNT(*) FROM scores s WHERE s.joueur = joueurs.id AND s.points > 0)))) WHERE id IN (SELECT value FROM json_each(?))`).bind(JSON.stringify(ids)).run();

const rang = (p) => (p >= 96 ? 'S' : p >= 90 ? 'A' : p >= 80 ? 'B' : p >= 70 ? 'C' : 'D');
/** Points d'une partie : la difficulté compte plus que tout, la précision ensuite. */
export function valeur(etoiles, precis, plein, mu, eclat = 0) {
  if (precis < 70 || etoiles <= 0) return 0;
  return 12 * Math.pow(Math.min(etoiles, 12), 1.9) * Math.pow((precis - 60) / 40, 2) * Math.min(1.5, mu) * (plein ? 1.05 : 1) * (1 + 0.1 * eclat);
}
/** La partie rejouée doit retrouver celle annoncée, à quelques frappes près (images sautées, pauses). */
export function tolere(v, { comptes, combo, score }) {
  const n = comptes.reduce((a, x) => a + x, 0), marge = 4 + n * 0.02;
  return comptes.every((x, i) => Math.abs(x - v.comptes[i]) <= marge) && Math.abs(combo - v.combo) <= Math.max(marge * 3, v.combo * 0.25) && score <= v.score * 1.08 + 4000;
}
/** Total d'un joueur, comme dans osu! : sa meilleure partie compte à 100 %, la suivante à 95 %, puis 90 %… plus un bonus pour chaque map jouée. */
export const bonus = (n) => (1250 / 3) * (1 - Math.pow(0.995, Math.min(1000, n)));
export const total = (points) => points.reduce((a, p, i) => a + p * Math.pow(0.95, i), 0) + bonus(points.length);
const COL = 's.joueur, j.pseudo, j.c1, j.c2, j.embleme, j.titre, s.score, s.precis, s.combo, s.rang, s.mods, s.plein, s.rejeu, s.points, s.eclats, s.cree';

export const routes = {
  'POST /v1/scores': async ({ env, corps, moi }) => {
    await frein(env, 'sco|' + moi.id, 120, 3600);
    const c = await carte(env, corps.carte);
    const n = Array.isArray(corps.comptes) && corps.comptes.length === 4 ? corps.comptes.map((x) => entier(x, 0, 60000)) : refuse('valeur');
    const frappes = n[0] + n[1] + n[2] + n[3];
    if (frappes < 1) refuse('valeur');
    const mods = Array.isArray(corps.mods) && corps.mods.length < 9 && corps.mods.every((m) => Object.hasOwn(MODS, m)) ? [...new Set(corps.mods)] : refuse('valeur');
    const vitesse = entier(corps.vitesse, 70, 150), mu = multi(mods, vitesse);
    // tout ce qui peut être recalculé l'est ; le reste doit rester possible
    const precis = Math.round((10000 * (n[0] + n[1] * 0.7 + n[2] * 0.35)) / frappes) / 100;
    const combo = entier(corps.combo, 0, frappes);
    if (c.empreinte && corps.empreinte !== c.empreinte) refuse('autre_version', 409);
    if (c.notes && (frappes < c.notes * 0.55 || frappes > c.max)) refuse('incoherent');
    const score = entier(corps.score, 0, (n[0] * 320 + n[1] * 200 + n[2] * 100) * 10 * mu + 14000 * 10 * mu * 40);
    if (score > (n[0] * 320 + n[1] * 200 + n[2] * 100) * 10 * mu + (c.portes ?? 60) * 13000 * mu) refuse('incoherent');
    const plein = n[3] === 0 && combo === frappes ? 1 : 0;
    const txt = [...(vitesse !== 100 ? [vitesse === 150 ? 'DT' : vitesse === 75 ? 'HT' : (vitesse / 100).toFixed(2) + 'x'] : []), ...mods].join(' ');
    const t = maintenant();
    let rejeu = null;
    if (typeof corps.rejeu === 'string' && corps.rejeu.length > 20 && corps.rejeu.length < 120000 && /^[A-Za-z0-9+/=]+$/.test(corps.rejeu)) rejeu = corps.rejeu;
    const v = corps.carte.startsWith('i:') ? null : await verifier(env, corps.carte, c, rejeu, { comptes: n, combo, score, mods, vitesse });
    const pts = v ? valeur(chemin(c.etoiles, c.lune || 0, v.lune) * Math.pow(vitesse / 100, 0.92), precis, plein, multi(mods, 100), v.eclats / v.frappes) : 0;
    const eclats = v ? Math.min(v.eclats, n[0]) : entier(corps.eclats ?? 0, 0, n[0]);
    const avant = await env.DB.prepare('SELECT score, points FROM scores WHERE joueur = ? AND carte = ?').bind(moi.id, corps.carte).first();
    const mieux = !avant || score > avant.score;
    const q = [];
    if (mieux) {
      q.push(env.DB.prepare('INSERT OR REPLACE INTO scores(joueur, carte, score, precis, combo, rang, mods, comptes, plein, points, rejeu, cree, eclats, avant) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)').bind(moi.id, corps.carte, score, precis, combo, rang(precis), txt, JSON.stringify(n), plein, Math.max(pts, avant?.points ?? 0), rejeu ? 1 : 0, t, eclats, avant?.score ?? 0));
      q.push(rejeu ? env.DB.prepare('INSERT OR REPLACE INTO rejeux VALUES (?,?,?)').bind(moi.id, corps.carte, rejeu) : env.DB.prepare('DELETE FROM rejeux WHERE joueur = ? AND carte = ?').bind(moi.id, corps.carte));
    } else if (pts > avant.points) q.push(env.DB.prepare('UPDATE scores SET points = ? WHERE joueur = ? AND carte = ?').bind(pts, moi.id, corps.carte));
    if (c.map) q.push(env.DB.prepare('UPDATE maps SET jouees = jouees + 1 WHERE id = ?').bind(c.map));
    if (q.length) await env.DB.batch(q);
    const p = (await env.DB.prepare('SELECT points FROM scores WHERE joueur = ? AND points > 0 ORDER BY points DESC LIMIT 1000').bind(moi.id).all()).results;
    const somme = total(p.map((x) => x.points));
    await env.DB.prepare('UPDATE joueurs SET points = ?, parties = parties + 1, vu = ? WHERE id = ?').bind(somme, t, moi.id).run();
    const place = (await env.DB.prepare('SELECT COUNT(*) + 1 n FROM scores WHERE carte = ? AND score > ?').bind(corps.carte, mieux ? score : avant.score).first()).n;
    const rival = await env.DB.prepare('SELECT s.joueur id, j.pseudo, s.score, s.rejeu FROM scores s JOIN joueurs j ON j.id = s.joueur WHERE s.carte = ? AND s.joueur != ? AND s.score > ? AND j.banni = 0 ORDER BY s.score LIMIT 1').bind(corps.carte, moi.id, mieux ? score : avant.score).first();
    return { rival, record: mieux, avant: avant?.score ?? 0, place, points: Math.round(somme), gain: Math.round(somme - moi.points), valeur: Math.round(pts) };
  },
  'GET /v1/scores': async ({ env, url, moi }) => {
    const c = url.searchParams.get('carte') || refuse('valeur');
    const amis = url.searchParams.get('amis') && moi;
    const r = (await env.DB.prepare(`SELECT ${COL} FROM scores s JOIN joueurs j ON j.id = s.joueur WHERE s.carte = ?1 AND j.banni = 0 ${amis ? 'AND (s.joueur = ?2 OR s.joueur IN (SELECT ami FROM amis WHERE joueur = ?2))' : ''} ORDER BY s.score DESC, s.cree LIMIT 50`).bind(...(amis ? [c, moi.id] : [c])).all()).results;
    let mien = null;
    if (moi) {
      const m = await env.DB.prepare(`SELECT ${COL} FROM scores s JOIN joueurs j ON j.id = s.joueur WHERE s.carte = ? AND s.joueur = ?`).bind(c, moi.id).first();
      if (m) mien = { ...m, place: (await env.DB.prepare('SELECT COUNT(*) + 1 n FROM scores WHERE carte = ? AND score > ?').bind(c, m.score).first()).n };
    }
    return { scores: r, mien };
  },
  /** Ce qui s'est passé depuis la dernière lecture : places perdues, messages reçus, nouvelles maps. */
  'GET /v1/nouvelles': async ({ env, moi }) => {
    const de = Math.max(moi.lu, moi.cree), q = (s) => env.DB.prepare(s).bind(moi.id, de);
    const [p, c, m, n] = await env.DB.batch([
      q(`SELECT a.carte, a.score, a.joueur id, j.pseudo, b.score mien, m.titre FROM scores b JOIN scores a ON a.carte = b.carte AND a.joueur != b.joueur AND a.score > b.score AND a.avant <= b.score AND a.cree > ?2
        JOIN joueurs j ON j.id = a.joueur AND j.banni = 0 LEFT JOIN maps m ON a.carte LIKE 'c:%' AND m.id = substr(a.carte, 3, instr(a.carte, '/') - 3) WHERE b.joueur = ?1 AND b.cree <= a.cree ORDER BY a.cree DESC LIMIT 12`),
      q("SELECT c.map, c.texte, j.pseudo, m.titre FROM coms c JOIN maps m ON m.id = c.map AND m.auteur = ?1 JOIN joueurs j ON j.id = c.joueur AND j.banni = 0 WHERE c.joueur != ?1 AND c.cree > ?2 AND c.cache = 0 ORDER BY c.id DESC LIMIT 12"),
      q("SELECT m.id, m.titre, j.pseudo FROM maps m JOIN joueurs j ON j.id = m.auteur WHERE m.auteur != ?1 AND m.cree > ?2 AND m.etat = 'publie' ORDER BY m.cree DESC LIMIT 12"),
      q("SELECT COUNT(*) n FROM maps WHERE auteur != ?1 AND cree > ?2 AND etat = 'publie'"),
    ]);
    return { places: p.results, coms: c.results, maps: m.results, combien: n.results[0].n, quand: maintenant() };
  },
  'POST /v1/nouvelles': async ({ env, corps, moi }) => {
    await env.DB.prepare('UPDATE joueurs SET lu = MAX(lu, ?) WHERE id = ?').bind(Math.min(maintenant(), entier(corps.quand, 0, 4e9)), moi.id).run();
    return {};
  },
  'GET /v1/rejeu': async ({ env, url }) => {
    const r = await env.DB.prepare('SELECT r.donnees, s.score, s.precis, s.mods, j.pseudo FROM rejeux r JOIN scores s ON s.joueur = r.joueur AND s.carte = r.carte JOIN joueurs j ON j.id = r.joueur WHERE r.joueur = ? AND r.carte = ?').bind(url.searchParams.get('joueur') || '', url.searchParams.get('carte') || '').first();
    return r || refuse('introuvable', 404);
  },
  'GET /v1/classement': async ({ env, url, moi }) => {
    const amis = url.searchParams.get('amis') && moi;
    const r = (await env.DB.prepare(`SELECT id, pseudo, c1, c2, embleme, titre, points, parties, xp FROM joueurs WHERE banni = 0 AND ${amis ? '(id = ?1 OR id IN (SELECT ami FROM amis WHERE joueur = ?1))' : 'points > 0'} ORDER BY points DESC, xp DESC LIMIT 100`).bind(...(amis ? [moi.id] : [])).all()).results;
    const place = moi ? (await env.DB.prepare('SELECT COUNT(*) + 1 n FROM joueurs WHERE banni = 0 AND points > ?').bind(moi.points).first()).n : null;
    return { joueurs: r.map((x) => ({ ...x, points: Math.round(x.points) })), place };
  },
  'GET /v1/joueurs/:': async ({ env, arg, moi }) => {
    const j = await env.DB.prepare('SELECT * FROM joueurs WHERE (id = ?1 OR cle = ?2) AND banni = 0').bind(arg, simple(arg)).first();
    if (!j) refuse('introuvable', 404);
    const [s, m, a, p, b] = await env.DB.batch([
      env.DB.prepare('SELECT carte, score, precis, rang, mods, plein, points, rejeu FROM scores WHERE joueur = ? ORDER BY points DESC, score DESC LIMIT 8').bind(j.id),
      env.DB.prepare("SELECT COUNT(*) n, COALESCE(SUM(aimes),0) aimes FROM maps WHERE auteur = ? AND etat = 'publie'").bind(j.id),
      env.DB.prepare('SELECT 1 x FROM amis WHERE joueur = ? AND ami = ?').bind(moi?.id ?? '', j.id),
      env.DB.prepare('SELECT COUNT(*) + 1 n FROM joueurs WHERE banni = 0 AND points > ?').bind(j.points),
      env.DB.prepare('SELECT COUNT(*) n FROM scores WHERE joueur = ? AND points > 0').bind(j.id),
    ]);
    const { admin, ...vu } = profil(j);
    return { joueur: { ...vu, place: j.points > 0 ? p.results[0].n : 0, maps: m.results[0].n, aimes: m.results[0].aimes, ami: a.results.length > 0, bonus: Math.round(bonus(b.results[0].n)) }, scores: s.results };
  },
};
