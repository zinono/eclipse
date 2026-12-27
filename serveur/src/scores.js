// Scores, classements, défi du jour, profils publics.
import { refuse, maintenant, nombre, entier, frein, simple } from './outils.js';
import { ORIGINAUX } from './originaux.js';
import { profil } from './comptes.js';

const MODS = { EZ: 0.5, NF: 0.5, HR: 1.15, HD: 1.1, FI: 1.1, FL: 1.2, SD: 1, MR: 1, RD: 1 };
const JOUR = 86400;
export const jour = () => Math.floor(Date.now() / 1000 / JOUR);
/** Le défi change à minuit UTC : même morceau, même difficulté et mêmes modificateurs pour tout le monde. */
export function defi(j) {
  const d = Object.keys(ORIGINAUX).sort();
  const h = ((j * 2654435761) >>> 0) / 4294967296, k = ((j * 40503 + 12345) >>> 0) % 1000;
  return { jour: j, carte: d[Math.floor(h * d.length)], mods: [[], ['HD'], ['MR'], ['FI'], ['HR'], ['FL'], ['MR', 'HD']][k % 7], fin: (j + 1) * JOUR };
}
const multi = (mods, vitesse) => {
  const r = vitesse / 100;
  return mods.reduce((a, m) => a * MODS[m], r >= 1 ? 1 + (r - 1) * 0.5 : Math.max(0.2, 1 - (1 - r) * 2));
};
/** Étoiles et nombre de notes d'une carte : « o:id/diff » d'origine, « c:map/diff » de la communauté, « i:empreinte » importée, sans points. */
async function carte(env, x) {
  if (typeof x !== 'string' || x.length > 120) refuse('valeur');
  if (x.startsWith('o:')) return Object.hasOwn(ORIGINAUX, x.slice(2)) ? ORIGINAUX[x.slice(2)] : refuse('introuvable', 404);
  if (x.startsWith('c:')) {
    const [m, ...n] = x.slice(2).split('/');
    const r = await env.DB.prepare("SELECT diffs FROM maps WHERE id = ? AND etat = 'publie'").bind(m).first();
    const d = r && JSON.parse(r.diffs).find((q) => q.nom === n.join('/'));
    return d ? { ...d, map: m } : refuse('introuvable', 404);
  }
  if (/^i:[0-9a-f]{32}$/.test(x)) return { etoiles: 0, notes: 0 };
  refuse('valeur');
}
const rang = (p) => (p >= 96 ? 'S' : p >= 90 ? 'A' : p >= 80 ? 'B' : p >= 70 ? 'C' : 'D');
/** Points d'une partie : la difficulté compte plus que tout, la précision ensuite. */
export function valeur(etoiles, precis, plein, mu) {
  if (precis < 70 || etoiles <= 0) return 0;
  return 12 * Math.pow(Math.min(etoiles, 12), 1.9) * Math.pow((precis - 60) / 40, 2) * Math.min(1.5, mu) * (plein ? 1.05 : 1);
}
const COL = 's.joueur, j.pseudo, j.c1, j.c2, j.embleme, j.titre, s.score, s.precis, s.combo, s.rang, s.mods, s.plein, s.rejeu, s.cree';

export const routes = {
  'POST /v1/scores': async ({ env, corps, moi }) => {
    await frein(env, 'sco|' + moi.id, 120, 3600);
    const c = await carte(env, corps.carte);
    const n = Array.isArray(corps.comptes) && corps.comptes.length === 4 ? corps.comptes.map((x) => entier(x, 0, 60000)) : refuse('valeur');
    const total = n[0] + n[1] + n[2] + n[3];
    if (total < 1) refuse('valeur');
    const mods = Array.isArray(corps.mods) && corps.mods.length < 9 && corps.mods.every((m) => Object.hasOwn(MODS, m)) ? [...new Set(corps.mods)] : refuse('valeur');
    const vitesse = entier(corps.vitesse, 70, 150), mu = multi(mods, vitesse);
    // tout ce qui peut être recalculé l'est ; le reste doit rester possible
    const precis = Math.round((10000 * (n[0] + n[1] * 0.7 + n[2] * 0.35)) / total) / 100;
    const combo = entier(corps.combo, 0, total);
    if (c.empreinte && corps.empreinte !== c.empreinte) refuse('autre_version', 409);
    if (c.notes && (total < c.notes * 0.55 || total > c.max)) refuse('incoherent');
    const score = entier(corps.score, 0, (n[0] * 300 + n[1] * 200 + n[2] * 100) * 10 * mu + 14000 * 10 * mu * 40);
    if (score > (n[0] * 300 + n[1] * 200 + n[2] * 100) * 10 * mu + (c.portes ?? 60) * 13000 * mu) refuse('incoherent');
    const plein = n[3] === 0 && combo === total ? 1 : 0;
    const pts = valeur(c.etoiles * Math.pow(vitesse / 100, 0.92), precis, plein, multi(mods, 100));
    const txt = [...(vitesse !== 100 ? [vitesse === 150 ? 'DT' : vitesse === 75 ? 'HT' : (vitesse / 100).toFixed(2) + 'x'] : []), ...mods].join(' ');
    const t = maintenant();
    let rejeu = null;
    if (typeof corps.rejeu === 'string' && corps.rejeu.length > 20 && corps.rejeu.length < 120000 && /^[A-Za-z0-9+/=]+$/.test(corps.rejeu)) rejeu = corps.rejeu;
    const avant = await env.DB.prepare('SELECT score, points FROM scores WHERE joueur = ? AND carte = ?').bind(moi.id, corps.carte).first();
    const mieux = !avant || score > avant.score;
    const q = [];
    if (mieux) {
      q.push(env.DB.prepare('INSERT OR REPLACE INTO scores VALUES (?,?,?,?,?,?,?,?,?,?,?,?)').bind(moi.id, corps.carte, score, precis, combo, rang(precis), txt, JSON.stringify(n), plein, Math.max(pts, avant?.points ?? 0), rejeu ? 1 : 0, t));
      q.push(rejeu ? env.DB.prepare('INSERT OR REPLACE INTO rejeux VALUES (?,?,?)').bind(moi.id, corps.carte, rejeu) : env.DB.prepare('DELETE FROM rejeux WHERE joueur = ? AND carte = ?').bind(moi.id, corps.carte));
    } else if (pts > avant.points) q.push(env.DB.prepare('UPDATE scores SET points = ? WHERE joueur = ? AND carte = ?').bind(pts, moi.id, corps.carte));
    if (c.map) q.push(env.DB.prepare('UPDATE maps SET jouees = jouees + 1 WHERE id = ?').bind(c.map));
    const d = defi(jour());
    let auDefi = false;
    if (corps.defi === d.jour && corps.carte === 'o:' + d.carte && vitesse === 100 && mods.slice().sort().join() === d.mods.slice().sort().join()) {
      auDefi = true;
      q.push(env.DB.prepare('INSERT INTO defis VALUES (?,?,?,?,?) ON CONFLICT(jour, joueur) DO UPDATE SET score = MAX(score, excluded.score), precis = CASE WHEN excluded.score > score THEN excluded.precis ELSE precis END').bind(d.jour, moi.id, score, precis, t));
    }
    if (q.length) await env.DB.batch(q);
    const p = (await env.DB.prepare('SELECT points FROM scores WHERE joueur = ? AND points > 0 ORDER BY points DESC LIMIT 100').bind(moi.id).all()).results;
    const somme = p.reduce((a, x, i) => a + x.points * Math.pow(0.95, i), 0);
    await env.DB.prepare('UPDATE joueurs SET points = ?, parties = parties + 1, vu = ? WHERE id = ?').bind(somme, t, moi.id).run();
    const place = (await env.DB.prepare('SELECT COUNT(*) + 1 n FROM scores WHERE carte = ? AND score > ?').bind(corps.carte, mieux ? score : avant.score).first()).n;
    return { record: mieux, place, points: Math.round(somme), gain: Math.round(somme - moi.points), valeur: Math.round(pts), defi: auDefi };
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
    const [s, m, a, p] = await env.DB.batch([
      env.DB.prepare('SELECT carte, score, precis, rang, mods, plein, points, rejeu FROM scores WHERE joueur = ? ORDER BY points DESC, score DESC LIMIT 8').bind(j.id),
      env.DB.prepare("SELECT COUNT(*) n, COALESCE(SUM(aimes),0) aimes FROM maps WHERE auteur = ? AND etat = 'publie'").bind(j.id),
      env.DB.prepare('SELECT 1 x FROM amis WHERE joueur = ? AND ami = ?').bind(moi?.id ?? '', j.id),
      env.DB.prepare('SELECT COUNT(*) + 1 n FROM joueurs WHERE banni = 0 AND points > ?').bind(j.points),
    ]);
    const { admin, ...vu } = profil(j);
    return { joueur: { ...vu, place: j.points > 0 ? p.results[0].n : 0, maps: m.results[0].n, aimes: m.results[0].aimes, ami: a.results.length > 0 }, scores: s.results };
  },
  'GET /v1/defi': async ({ env, moi }) => {
    const d = defi(jour());
    const r = (await env.DB.prepare('SELECT d.joueur, j.pseudo, j.c1, j.c2, j.embleme, j.titre, d.score, d.precis FROM defis d JOIN joueurs j ON j.id = d.joueur WHERE d.jour = ? AND j.banni = 0 ORDER BY d.score DESC, d.cree LIMIT 50').bind(d.jour).all()).results;
    return { defi: d, scores: r };
  },
};
