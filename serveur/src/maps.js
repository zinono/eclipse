// Maps de la communauté : publication, recherche, téléchargement, avis, modération.
import { refuse, maintenant, texte, nombre, entier, couleur, simple, frein, grossier } from './outils.js';
import { fiche as ficheDe, lireMap } from './jeu.js';
import { refaire } from './scores.js';

export const TAILLE = 20 * 1024 * 1024;
const PAR_JOUR = 12, PAR_JOUEUR = 60, PAGE = 24;
const TRIS = { recents: 'm.maj DESC', aimes: 'm.aimes DESC, m.maj DESC', jouees: 'm.recus DESC, m.maj DESC', faciles: 'm.etoiles ASC, m.maj DESC', durs: 'm.etoiles DESC, m.maj DESC' };
const id = (x) => (typeof x === 'string' && /^[0-9a-z_-]{6,40}$/i.test(x) ? x : refuse('valeur'));

const vue = (m, moi) => ({ id: m.id, titre: m.titre, artiste: m.artiste, texte: m.texte, dapres: m.dapres, auteur: { id: m.auteur, pseudo: m.pseudo }, bpm: m.bpm, duree: m.duree, c1: m.c1, c2: m.c2, diffs: JSON.parse(m.diffs), rev: m.rev, taille: m.taille, sha: m.sha, aimes: m.aimes, recus: m.recus, coms: m.coms, choix: m.choix === 1, etat: m.etat, maj: m.maj, aime: !!m.aime, mienne: !!moi && moi.id === m.auteur });

async function lire(env, x, moi) {
  const m = await env.DB.prepare('SELECT m.*, j.pseudo, EXISTS(SELECT 1 FROM aimes a WHERE a.map = m.id AND a.joueur = ?2) aime FROM maps m JOIN joueurs j ON j.id = m.auteur WHERE m.id = ?1').bind(id(x), moi?.id ?? '').first();
  if (!m || (m.etat !== 'publie' && !(moi && (moi.id === m.auteur || moi.admin)))) refuse('introuvable', 404);
  return m;
}

/** Retire du classement les scores de cartes changées ou supprimées, puis refait les totaux des joueurs touchés. */
async function oublier(env, x, noms, rev) {
  const c = JSON.stringify(noms.map((n) => `c:${x}/${n}`)), q = (s) => env.DB.prepare(s).bind(c), W = 'WHERE carte IN (SELECT value FROM json_each(?1))';
  const qui = (await q(`SELECT DISTINCT joueur FROM scores ${W}`).all()).results.map((j) => j.joueur);
  await env.DB.batch([
    ...(rev ? [env.DB.prepare(`INSERT OR REPLACE INTO anciens SELECT joueur, carte, ?2, score, precis, combo, rang, mods, points, cree FROM scores ${W}`).bind(c, rev)] : [q(`DELETE FROM anciens ${W}`)]),
    q(`DELETE FROM scores ${W}`), q(`DELETE FROM rejeux ${W}`),
  ]);
  if (qui.length) await refaire(env, qui);
}
/** Marque courte des notes d'une carte, pour savoir si elles ont changé. */
function marque(c, portes) {
  let h = 7;
  for (const s of ['soleil', 'lune']) for (const [t, l, d] of [...c[s], [0, s.length, 0]]) h = (Math.imul(h, 31) + Math.round(t * 1e4) * 7 + l * 3 + Math.round(d * 1e4)) | 0;
  for (const g of portes) h = (Math.imul(h, 31) + Math.round(g * 1e4)) | 0;
  return h;
}

export const routes = {
  'GET /v1/maps': async ({ env, url, moi }) => {
    const p = url.searchParams, t = Object.hasOwn(TRIS, p.get('tri')) ? TRIS[p.get('tri')] : TRIS.recents;
    const page = Math.min(200, Math.max(0, parseInt(p.get('page')) || 0));
    const w = ["m.etat = 'publie'"], v = [];
    for (const mot of simple(p.get('q') || '').split(/\s+/).filter(Boolean).slice(0, 5)) { w.push("m.cherche LIKE ? ESCAPE '\\'"); v.push('%' + mot.slice(0, 40).replace(/[\\%_]/g, '\\$&') + '%'); }
    if (p.get('auteur')) { w.push('m.auteur = ?'); v.push(p.get('auteur')); if (moi && moi.id === p.get('auteur')) w[0] = "m.etat != 'attente'"; }
    if (p.get('choix')) w.push('m.choix = 1');
    if (p.get('aimees') && moi) { w.push('EXISTS(SELECT 1 FROM aimes b WHERE b.map = m.id AND b.joueur = ?)'); v.push(moi.id); }
    const r = (await env.DB.prepare(`SELECT m.*, j.pseudo, EXISTS(SELECT 1 FROM aimes a WHERE a.map = m.id AND a.joueur = ?) aime FROM maps m JOIN joueurs j ON j.id = m.auteur WHERE ${w.join(' AND ')} ORDER BY ${t} LIMIT ${PAGE + 1} OFFSET ${page * PAGE}`).bind(moi?.id ?? '', ...v).all()).results;
    return { maps: r.slice(0, PAGE).map((m) => vue(m, moi)), suite: r.length > PAGE };
  },
  'GET /v1/maps/:': async ({ env, arg, moi }) => {
    const m = await lire(env, arg, moi);
    const c = (await env.DB.prepare('SELECT c.id, c.texte, c.cree, c.joueur, j.pseudo, j.c1, j.c2, j.embleme FROM coms c JOIN joueurs j ON j.id = c.joueur WHERE c.map = ? AND c.cache = 0 ORDER BY c.id DESC LIMIT 40').bind(m.id).all()).results;
    return { map: vue(m, moi), coms: c.map((x) => ({ ...x, mien: !!moi && (moi.id === x.joueur || moi.admin === 1) })) };
  },
  /** Fiche d'abord, fichier ensuite. La map n'apparaît qu'une fois le fichier reçu en entier. */
  'POST /v1/maps': async ({ env, corps, moi }) => {
    const x = id(corps.id), t = maintenant();
    const titre = texte(corps.titre, 80), artiste = texte(corps.artiste, 80), mot = texte(corps.texte, 300, true);
    if (!titre) refuse('titre');
    if (grossier(titre + ' ' + mot)) refuse('texte_interdit');
    if (corps.droits !== true) refuse('droits');
    if (!Array.isArray(corps.diffs) || corps.diffs.length < 1 || corps.diffs.length > 12) refuse('valeur');
    const diffs = corps.diffs.map((d) => ({ nom: texte(d.nom, 40) || refuse('valeur'), notes: entier(d.notes, 1, 30000), max: entier(d.max, 1, 120000), portes: entier(d.portes, 0, 500), etoiles: Math.round(nombre(d.etoiles, 0, 15) * 100) / 100, empreinte: /^[0-9a-f]{8,64}$/.test(d.empreinte) ? d.empreinte : refuse('valeur') }));
    if (new Set(diffs.map((d) => d.nom)).size !== diffs.length) refuse('valeur');
    const rev = entier(corps.rev, 1, 4e9), taille = entier(corps.taille, 100, 1e12);
    if (taille > TAILLE) refuse('trop_gros', 413);
    if (!/^[0-9a-f]{64}$/.test(corps.sha || '')) refuse('valeur');
    await frein(env, 'pub|' + moi.id, PAR_JOUR, 86400);
    const la = await env.DB.prepare('SELECT auteur, rev, etat FROM maps WHERE id = ?').bind(x).first();
    if (la && la.auteur !== moi.id) refuse('pas_a_toi', 403);
    if (la && la.etat === 'cache') refuse('retiree', 403);
    if (la && la.etat === 'publie' && rev <= la.rev) refuse('deja');
    // les mêmes notes, publiées par quelqu'un d'autre : c'est sa map
    if (await env.DB.prepare("SELECT 1 FROM maps m, json_each(m.diffs) e WHERE m.auteur != ? AND m.id != ? AND json_extract(e.value, '$.empreinte') IN (SELECT value FROM json_each(?)) LIMIT 1").bind(moi.id, x, JSON.stringify(diffs.map((d) => d.empreinte))).first()) refuse('copie');
    if (!la) {
      const n = await env.DB.prepare('SELECT COUNT(*) n FROM maps WHERE auteur = ?').bind(moi.id).first();
      if (n.n >= PAR_JOUEUR) refuse('trop');
    }
    const fiche = JSON.stringify([titre, artiste, mot, simple(`${titre} ${artiste} ${moi.pseudo}`), nombre(corps.bpm, 20, 999), nombre(corps.duree, 1, 1300), couleur(corps.c1), couleur(corps.c2), JSON.stringify(diffs), Math.max(...diffs.map((d) => d.etoiles)), rev, taille, corps.sha]);
    // la fiche attend à part : une mise à jour interrompue laisse l'ancienne version intacte
    await env.DB.batch([env.DB.prepare('DELETE FROM fiches WHERE fin < ?').bind(t), env.DB.prepare('INSERT OR REPLACE INTO fiches VALUES (?,?,?,?)').bind(x, moi.id, fiche, t + 3600)]);
    return { pret: true };
  },
  'PUT /v1/maps/:/fichier': async ({ env, req, arg, moi }) => {
    const x = id(arg);
    const f = JSON.parse((await env.DB.prepare('SELECT donnees FROM fiches WHERE map = ? AND joueur = ? AND fin > ?').bind(x, moi.id, maintenant()).first())?.donnees || 'null');
    if (!f) refuse('expire', 410);
    const [titre, artiste, mot, cherche, bpm, duree, c1, c2, dites, , rev, taille, somme] = f;
    if (Number(req.headers.get('Content-Length')) !== taille || !req.body) refuse('valeur');
    await frein(env, 'fic|' + moi.id, PAR_JOUR * 2, 86400);
    const la = await env.DB.prepare('SELECT auteur, fichier, etat, diffs, rev FROM maps WHERE id = ?').bind(x).first();
    if (la && (la.auteur !== moi.id || la.etat === 'cache')) refuse('pas_a_toi', 403);
    const b = await req.arrayBuffer();
    if (b.byteLength !== taille) refuse('valeur');
    // étoiles et nombre de notes viennent du fichier, jamais de ce que le jeu annonce
    const lu = (await lireMap(b)) || refuse('abime');
    const liste = JSON.parse(dites).map((d) => {
      const c = Object.hasOwn(lu.cartes, d.nom) ? lu.cartes[d.nom] : refuse('abime');
      if (!c.soleil.length && !c.lune.length) refuse('abime');
      return { nom: d.nom, empreinte: d.empreinte, ...ficheDe(c, lu.portes), h: marque(c, lu.portes) };
    });
    const diffs = JSON.stringify(liste), etoiles = Math.max(...liste.map((d) => Math.max(d.etoiles, d.lune))), dapres = texte(lu.dapres, 80);
    const nom = `map|${x}|${rev}`, t = maintenant();
    await env.FICHIERS.put(nom, b);
    await env.FICHIERS.put(`notes|${x}|${rev}`, JSON.stringify(lu));
    const ok = await env.DB.prepare(`INSERT INTO maps(id, auteur, titre, artiste, texte, cherche, bpm, duree, c1, c2, diffs, etoiles, rev, taille, sha, fichier, etat, cree, maj, dapres) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,'publie',?17,?17,?18)
      ON CONFLICT(id) DO UPDATE SET titre=?3, artiste=?4, texte=?5, cherche=?6, bpm=?7, duree=?8, c1=?9, c2=?10, diffs=?11, etoiles=?12, rev=?13, taille=?14, sha=?15, fichier=?16, etat='publie', maj=?17, dapres=?18 WHERE auteur = ?2 AND etat != 'cache'`)
      .bind(x, moi.id, titre, artiste, mot, cherche, bpm, duree, c1, c2, diffs, etoiles, rev, taille, somme, nom, t, dapres).run();
    if (!ok.meta.changes) refuse('pas_a_toi', 403);
    await env.DB.prepare('DELETE FROM fiches WHERE map = ? AND joueur = ?').bind(x, moi.id).run();
    if (la?.fichier && la.fichier !== nom) {
      await env.FICHIERS.delete(la.fichier);
      await env.FICHIERS.delete(`notes|${x}|${la.rev}`);
      const change = JSON.parse(la.diffs).filter((d) => { const n = liste.find((q) => q.nom === d.nom); return !n || n.empreinte !== d.empreinte || ('h' in d && d.h !== n.h); });
      if (change.length) await oublier(env, x, change.map((d) => d.nom), la.rev);
    }
    return { map: vue(await lire(env, x, moi), moi) };
  },
  'GET /v1/maps/:/fichier': async ({ env, req, arg, moi, plus }) => {
    const m = await lire(env, arg, moi);
    const b = await env.FICHIERS.get(m.fichier, { type: 'stream' });
    if (!b) refuse('introuvable', 404);
    if (moi && moi.id !== m.auteur) plus(compter(env, m.id, moi.id));
    return new Response(b, { headers: { 'Content-Type': 'application/zip', 'Content-Length': String(m.taille), 'X-Sha256': m.sha, 'X-Content-Type-Options': 'nosniff', 'Content-Disposition': 'attachment; filename="map.eclipse"' } });
  },
  'POST /v1/maps/:/aime': async ({ env, arg, corps, moi }) => {
    const m = await lire(env, arg, moi);
    await frein(env, 'aime|' + moi.id, 200, 3600);
    const r = corps.oui ? await env.DB.prepare('INSERT OR IGNORE INTO aimes VALUES (?, ?)').bind(moi.id, m.id).run() : await env.DB.prepare('DELETE FROM aimes WHERE joueur = ? AND map = ?').bind(moi.id, m.id).run();
    if (r.meta.changes) await env.DB.prepare('UPDATE maps SET aimes = (SELECT COUNT(*) FROM aimes WHERE map = ?1) WHERE id = ?1').bind(m.id).run();
    return { aime: !!corps.oui, aimes: (await env.DB.prepare('SELECT aimes FROM maps WHERE id = ?').bind(m.id).first()).aimes };
  },
  'POST /v1/maps/:/commentaire': async ({ env, arg, corps, moi }) => {
    const m = await lire(env, arg, moi), s = texte(corps.texte, 240);
    if (!s) refuse('vide');
    if (grossier(s)) refuse('texte_interdit');
    await frein(env, 'com|' + moi.id, 20, 3600);
    await env.DB.batch([env.DB.prepare('INSERT INTO coms(map, joueur, texte, cree) VALUES (?,?,?,?)').bind(m.id, moi.id, s, maintenant()), env.DB.prepare('UPDATE maps SET coms = coms + 1 WHERE id = ?').bind(m.id)]);
    return {};
  },
  'DELETE /v1/commentaires/:': async ({ env, arg, moi }) => {
    const r = await env.DB.prepare('UPDATE coms SET cache = 1, texte = \'\' WHERE id = ? AND cache = 0 AND (joueur = ? OR ?) RETURNING map').bind(parseInt(arg) || 0, moi.id, moi.admin).first();
    if (!r) refuse('introuvable', 404);
    await env.DB.prepare('UPDATE maps SET coms = MAX(0, coms - 1) WHERE id = ?').bind(r.map).run();
    return {};
  },
  'DELETE /v1/maps/:': async ({ env, arg, moi }) => {
    const m = await lire(env, arg, moi);
    if (m.auteur !== moi.id) refuse('pas_a_toi', 403);
    await env.FICHIERS.delete(m.fichier);
    await env.FICHIERS.delete(`notes|${m.id}|${m.rev}`);
    await oublier(env, m.id, JSON.parse(m.diffs).map((d) => d.nom));
    await env.DB.batch(['DELETE FROM coms WHERE map = ?', 'DELETE FROM aimes WHERE map = ?', "DELETE FROM alertes WHERE genre = 'map' AND cible = ?", "DELETE FROM scores WHERE carte LIKE 'c:' || ? || '/%'", "DELETE FROM rejeux WHERE carte LIKE 'c:' || ? || '/%'", 'DELETE FROM maps WHERE id = ?'].map((s) => env.DB.prepare(s).bind(m.id)));
    return {};
  },
  /** Trois vrais joueurs suffisent à masquer une map ou un commentaire, le temps qu'un modérateur regarde. Un compte trop neuf est lu par le modérateur, mais ne compte pas. */
  'POST /v1/alerte': async ({ env, corps, moi }) => {
    const genre = ['map', 'com', 'joueur'].includes(corps.genre) ? corps.genre : refuse('valeur'), cible = String(corps.cible).slice(0, 40);
    await frein(env, 'al|' + moi.id, 15, 86400);
    const table = { map: 'maps', com: 'coms', joueur: 'joueurs' }[genre];
    if (!(await env.DB.prepare(`SELECT 1 FROM ${table} WHERE id = ?`).bind(cible).first())) refuse('introuvable', 404);
    await env.DB.prepare('INSERT OR REPLACE INTO alertes VALUES (?,?,?,?,?)').bind(moi.id, genre, cible, texte(corps.raison, 160), maintenant()).run();
    const n = (await env.DB.prepare('SELECT COUNT(*) n FROM alertes a JOIN joueurs j ON j.id = a.joueur WHERE a.genre = ? AND a.cible = ? AND j.banni = 0 AND j.parties >= 5 AND j.cree <= ?').bind(genre, cible, maintenant() - Number(env.ANCIENNETE ?? 3 * 86400)).first()).n;
    if (n >= 3 && genre === 'map') await env.DB.prepare("UPDATE maps SET etat = 'cache' WHERE id = ? AND choix = 0").bind(cible).run();
    if (n >= 3 && genre === 'com') await env.DB.prepare('UPDATE coms SET cache = 1 WHERE id = ?').bind(cible).run();
    return {};
  },
  'GET /v1/moderation': async ({ env, moi }) => {
    if (!moi.admin) refuse('interdit', 403);
    const a = (await env.DB.prepare("SELECT a.genre, a.cible, COUNT(*) n, GROUP_CONCAT(a.raison, ' / ') raisons, COALESCE(m.titre, c.texte, j.pseudo) nom, m.etat FROM alertes a LEFT JOIN maps m ON a.genre='map' AND m.id=a.cible LEFT JOIN coms c ON a.genre='com' AND c.id=a.cible LEFT JOIN joueurs j ON a.genre='joueur' AND j.id=a.cible GROUP BY a.genre, a.cible ORDER BY n DESC LIMIT 50").all()).results;
    return { alertes: a };
  },
  'POST /v1/moderation': async ({ env, corps, moi }) => {
    if (!moi.admin) refuse('interdit', 403);
    const q = { cacher: "UPDATE maps SET etat = 'cache' WHERE id = ?", montrer: "UPDATE maps SET etat = 'publie' WHERE id = ?", choisir: 'UPDATE maps SET choix = 1 - choix WHERE id = ?', bannir: 'UPDATE joueurs SET banni = 1 WHERE id = ? AND admin = 0', gracier: 'UPDATE joueurs SET banni = 0 WHERE id = ?', effacer: "UPDATE coms SET cache = 1 WHERE id = ?" };
    if (!Object.hasOwn(q, corps.action)) refuse('valeur');
    await env.DB.batch([env.DB.prepare(q[corps.action]).bind(String(corps.cible)), env.DB.prepare('DELETE FROM alertes WHERE cible = ?').bind(String(corps.cible))]);
    return {};
  },
};
/** Un téléchargement par joueur et par jour compte. */
async function compter(env, m, j) {
  try { await frein(env, `dl|${m}|${j}`, 1, 86400); } catch { return; }
  await env.DB.prepare('UPDATE maps SET recus = recus + 1 WHERE id = ?').bind(m).run();
}
