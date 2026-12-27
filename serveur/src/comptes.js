// Comptes : pseudo et mot de passe, Discord ou Google, profil, amis, suppression.
import { refuse, maintenant, hasard, sha, etirer, pareil, texte, pseudo, cle, couleur, entier, frein, source, grossier } from './outils.js';
import { refaire } from './scores.js';

const JOURS = 180 * 86400;
const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const tirage = (n) => [...crypto.getRandomValues(new Uint8Array(n))].map((x) => ALPHABET[x % 32]).join('');

const FOURNISSEURS = {
  discord: { page: 'https://discord.com/oauth2/authorize', jeton: 'https://discord.com/api/oauth2/token', moi: 'https://discord.com/api/users/@me', portee: 'identify', champ: 'id', nom: 'Discord' },
  google: { page: 'https://accounts.google.com/o/oauth2/v2/auth', jeton: 'https://oauth2.googleapis.com/token', moi: 'https://openidconnect.googleapis.com/v1/userinfo', portee: 'openid', champ: 'sub', nom: 'Google' },
};
function fournisseur(env, nom) {
  const f = Object.hasOwn(FOURNISSEURS, nom) ? FOURNISSEURS[nom] : refuse('introuvable', 404);
  const M = nom.toUpperCase();
  if (!env[M + '_ID'] || !env[M + '_SECRET']) refuse('indisponible', 503);
  // en essai sur ce PC, un faux fournisseur local remplace le vrai
  const e = env.FAUX ? { page: env.FAUX + '/page', jeton: env.FAUX + '/jeton', moi: env.FAUX + '/moi' } : {};
  return { ...f, ...e, id: env[M + '_ID'], secret: env[M + '_SECRET'] };
}
export const disponibles = (env) => ['discord', 'google'].filter((n) => env[n.toUpperCase() + '_ID'] && env[n.toUpperCase() + '_SECRET']);

export const profil = (j) => ({ id: j.id, pseudo: j.pseudo, bio: j.bio, titre: j.titre, c1: j.c1, c2: j.c2, embleme: j.embleme, xp: j.xp, points: Math.round(j.points), parties: j.parties, succes: JSON.parse(j.succes), admin: j.admin === 1, cree: j.cree, vu: j.vu });

export async function session(env, req) {
  const m = /^Bearer ([0-9a-f]{64})$/.exec(req.headers.get('Authorization') || '');
  if (!m) return null;
  const j = await env.DB.prepare('SELECT j.* FROM sessions s JOIN joueurs j ON j.id = s.joueur WHERE s.jeton = ? AND s.fin > ?').bind(await sha(m[1]), maintenant()).first();
  if (j && j.banni) refuse('banni', 403);
  return j;
}
async function ouvrir(env, j) {
  const jeton = hasard();
  const t = maintenant();
  await env.DB.batch([
    env.DB.prepare('INSERT INTO sessions(jeton, joueur, fin) VALUES (?, ?, ?)').bind(await sha(jeton), j.id, t + JOURS),
    env.DB.prepare('DELETE FROM sessions WHERE joueur = ? AND fin < ?').bind(j.id, t),
    env.DB.prepare('UPDATE joueurs SET vu = ? WHERE id = ?').bind(t, j.id),
  ]);
  return { jeton, joueur: { ...profil(j), passe: !!j.passe } };
}
const passe = (x) => (typeof x === 'string' && /^[0-9a-f]{64}$/.test(x) ? x : refuse('valeur'));
async function creer(env, nom, mot) {
  const id = hasard(8), t = maintenant();
  const sel = mot ? hasard(16) : null;
  const code = mot ? tirage(4) + '-' + tirage(4) + '-' + tirage(4) : null;
  const sel2 = mot ? hasard(16) : null;
  const j = await env.DB.prepare('INSERT INTO joueurs(id, pseudo, cle, sel, passe, sel_secours, secours, cree, vu) VALUES (?,?,?,?,?,?,?,?,?) ON CONFLICT(cle) DO NOTHING RETURNING *')
    .bind(id, nom, cle(nom), sel, mot ? await etirer(mot, sel) : null, sel2, code ? await etirer(code, sel2) : null, t, t).first();
  if (!j) refuse('pseudo_pris', 409);
  return [j, code];
}

export const routes = {
  'POST /v1/inscription': async ({ env, req, corps }) => {
    const nom = pseudo(corps.pseudo), mot = passe(corps.passe);
    await frein(env, 'ins|' + (await source(req)), 5, 86400);
    const [j, code] = await creer(env, nom, mot);
    return { ...(await ouvrir(env, j)), secours: code };
  },
  'POST /v1/connexion': async ({ env, req, corps }) => {
    const nom = typeof corps.pseudo === 'string' ? corps.pseudo.slice(0, 32) : '', mot = passe(corps.passe);
    await frein(env, 'cox|' + (await source(req)), 40, 900);
    await frein(env, 'co|' + cle(nom) + '|' + (await source(req)), 8, 900);
    const j = await env.DB.prepare('SELECT * FROM joueurs WHERE cle = ?').bind(cle(nom)).first();
    // le même calcul est fait si le pseudo n'existe pas, pour que la durée ne le révèle pas
    const h = await etirer(mot, j?.sel || 'rien');
    if (!j || !j.passe || !pareil(h, j.passe)) refuse('identifiants', 401);
    if (j.banni) refuse('banni', 403);
    return ouvrir(env, j);
  },
  /** Mot de passe oublié : le code de secours en fixe un nouveau et ferme les autres sessions. */
  'POST /v1/secours': async ({ env, req, corps }) => {
    const nom = typeof corps.pseudo === 'string' ? corps.pseudo.slice(0, 32) : '', mot = passe(corps.passe);
    await frein(env, 'sec|' + cle(nom), 6, 3600);
    await frein(env, 'secx|' + (await source(req)), 12, 3600);
    const j = await env.DB.prepare('SELECT * FROM joueurs WHERE cle = ?').bind(cle(nom)).first();
    const code = String(corps.code || '').toUpperCase().replace(/[^A-Z0-9]/g, '').replace(/^(.{4})(.{4})(.{4})$/, '$1-$2-$3');
    const h = await etirer(code, j?.sel_secours || 'rien');
    if (!j || !j.secours || !pareil(h, j.secours)) refuse('identifiants', 401);
    const neuf = await changer(env, j, mot);     // ferme toutes les sessions, avant d'en ouvrir une
    return { ...(await ouvrir(env, j)), secours: neuf };
  },
  'POST /v1/passe': async ({ env, corps, moi }) => {
    const mot = passe(corps.passe);
    await frein(env, 'mdp|' + moi.id, 8, 3600);
    if (moi.passe && !pareil(await etirer(passe(corps.ancien), moi.sel), moi.passe)) refuse('identifiants', 401);
    const code = await changer(env, moi, mot);
    return { ...(await ouvrir(env, { ...moi, passe: 'oui' })), secours: code };
  },
  'POST /v1/deconnexion': async ({ env, req, corps, moi }) => {
    if (corps.partout) await env.DB.prepare('DELETE FROM sessions WHERE joueur = ?').bind(moi.id).run();
    else await env.DB.prepare('DELETE FROM sessions WHERE jeton = ?').bind(await sha(req.headers.get('Authorization').slice(7))).run();
    return {};
  },
  'GET /v1/moi': async ({ env, moi }) => {
    const t = maintenant();
    if (t - moi.vu > 3600) await env.DB.prepare('UPDATE joueurs SET vu = ? WHERE id = ?').bind(t, moi.id).run();
    const liens = (await env.DB.prepare('SELECT fournisseur FROM liens WHERE joueur = ?').bind(moi.id).all()).results.map((x) => x.fournisseur);
    return { joueur: { ...profil(moi), passe: !!moi.passe, liens } };
  },
  'POST /v1/moi': async ({ env, corps, moi }) => {
    await frein(env, 'moi|' + moi.id, 60, 3600);
    const bio = texte(corps.bio ?? moi.bio, 160), titre = texte(corps.titre ?? moi.titre, 32);
    if (grossier(bio) || grossier(titre)) refuse('texte_interdit');
    let suc = JSON.parse(moi.succes);
    if (Array.isArray(corps.succes)) suc = [...new Set([...suc, ...corps.succes.filter((x) => typeof x === 'string' && /^[a-z0-9_]{2,24}$/.test(x))])].slice(0, 100);
    const j = await env.DB.prepare('UPDATE joueurs SET bio = ?, titre = ?, c1 = ?, c2 = ?, embleme = ?, succes = ?, xp = MAX(xp, ?) WHERE id = ? RETURNING *')
      .bind(bio, titre, couleur(corps.c1 ?? moi.c1), couleur(corps.c2 ?? moi.c2), entier(corps.embleme ?? moi.embleme, 0, 11), JSON.stringify(suc), entier(corps.xp ?? 0, 0, 100000000), moi.id).first();
    return { joueur: { ...profil(j), passe: !!j.passe } };
  },
  /** Efface le compte et tout ce qui s'y rattache. */
  'POST /v1/adieu': async ({ env, corps, moi }) => {
    if (corps.pseudo !== moi.pseudo) refuse('identifiants', 401);
    await frein(env, 'adieu|' + moi.id, 8, 3600);
    if (moi.passe && !pareil(await etirer(passe(corps.passe), moi.sel), moi.passe)) refuse('identifiants', 401);
    const mes = (await env.DB.prepare('SELECT id, fichier, rev FROM maps WHERE auteur = ?').bind(moi.id).all()).results;
    for (const m of mes) if (m.fichier) { await env.FICHIERS.delete(m.fichier); await env.FICHIERS.delete(`notes|${m.id}|${m.rev}`); }
    const q = (s) => env.DB.prepare(s).bind(moi.id);
    const touches = (await q("SELECT DISTINCT s.joueur FROM scores s JOIN maps m ON m.auteur = ?1 AND s.carte LIKE 'c:' || m.id || '/%' WHERE s.joueur != ?1").all()).results.map((x) => x.joueur);
    await env.DB.batch([
      q('UPDATE maps SET aimes = aimes - 1 WHERE id IN (SELECT map FROM aimes WHERE joueur = ?)'), q('UPDATE maps SET coms = coms - 1 WHERE id IN (SELECT map FROM coms WHERE cache = 0 AND joueur = ?)'),
      q("DELETE FROM scores WHERE EXISTS (SELECT 1 FROM maps m WHERE m.auteur = ?1 AND scores.carte LIKE 'c:' || m.id || '/%')"),
      q('DELETE FROM coms WHERE map IN (SELECT id FROM maps WHERE auteur = ?)'), q('DELETE FROM aimes WHERE map IN (SELECT id FROM maps WHERE auteur = ?)'),
      q('DELETE FROM maps WHERE auteur = ?'), q('DELETE FROM aimes WHERE joueur = ?'), q('DELETE FROM coms WHERE joueur = ?'), q('DELETE FROM alertes WHERE joueur = ?'), q('DELETE FROM fiches WHERE joueur = ?'),
      q('DELETE FROM scores WHERE joueur = ?'), q('DELETE FROM anciens WHERE joueur = ?'), q('DELETE FROM rejeux WHERE joueur = ?'), q('DELETE FROM defis WHERE joueur = ?'), q('DELETE FROM amis WHERE joueur = ?1 OR ami = ?1'),
      q('DELETE FROM liens WHERE joueur = ?'), q('DELETE FROM sessions WHERE joueur = ?'), q('DELETE FROM joueurs WHERE id = ?'),
    ]);
    if (touches.length) await refaire(env, touches);
    return {};
  },
  'POST /v1/ami': async ({ env, corps, moi }) => {
    await frein(env, 'ami|' + moi.id, 100, 3600);
    const a = await env.DB.prepare('SELECT id FROM joueurs WHERE id = ? AND banni = 0').bind(String(corps.id)).first();
    if (!a || a.id === moi.id) refuse('introuvable', 404);
    if (corps.oui) {
      const n = await env.DB.prepare('SELECT COUNT(*) n FROM amis WHERE joueur = ?').bind(moi.id).first();
      if (n.n >= 200) refuse('trop');
      await env.DB.prepare('INSERT OR IGNORE INTO amis VALUES (?, ?)').bind(moi.id, a.id).run();
    } else await env.DB.prepare('DELETE FROM amis WHERE joueur = ? AND ami = ?').bind(moi.id, a.id).run();
    return { ami: !!corps.oui };
  },

  // ---------------------------------------------- Discord et Google
  /** Le jeu ouvre le navigateur, puis demande le résultat avec un secret que lui seul connaît. */
  'POST /v1/lien/debut': async ({ env, req, corps }) => {
    fournisseur(env, corps.fournisseur);
    if (!/^[0-9a-f]{64}$/.test(corps.defi || '')) refuse('valeur');
    await frein(env, 'lien|' + (await source(req)), 20, 3600);
    const moi = await session(env, req);      // déjà connecté : on ajoute ce moyen de connexion au compte
    const id = hasard(16), code = tirage(4), t = maintenant();
    await env.DB.batch([
      env.DB.prepare('DELETE FROM flux WHERE fin < ?').bind(t),
      env.DB.prepare('DELETE FROM freins WHERE fin < ?').bind(t),
      env.DB.prepare("INSERT INTO flux(id, fournisseur, defi, code, etat, pour, fin) VALUES (?,?,?,?,'debut',?,?)").bind(id, corps.fournisseur, corps.defi, code, moi?.id ?? null, t + 600),
    ]);
    return { id, code, page: new URL(req.url).origin + '/v1/lien/aller?id=' + id };
  },
  'GET /v1/lien/aller': async ({ env, url }) => {
    const f = await flux(env, url.searchParams.get('id'), 'debut');
    const p = fournisseur(env, f.fournisseur);
    return page('Vérifie le code', `<p>Ton jeu affiche-t-il ce code ?</p><p class="code">${f.code}</p><p>Si tu n’as pas lancé la connexion toi-même depuis ÉCLIPSE, ferme cette page.</p><form method="post" action="/v1/lien/aller?id=${f.id}"><button>Oui, continuer avec ${p.nom}</button></form>`);
  },
  'POST /v1/lien/aller': async ({ env, url }) => {
    const f = await flux(env, url.searchParams.get('id'), 'debut');
    const p = fournisseur(env, f.fournisseur);
    const u = new URL(p.page);
    u.search = new URLSearchParams({ response_type: 'code', client_id: p.id, scope: p.portee, state: f.id, redirect_uri: url.origin + '/v1/lien/retour' }).toString();
    // le retour n'est accepté que dans le navigateur qui a confirmé le code
    return new Response(null, { status: 303, headers: { Location: u.toString(), 'Set-Cookie': `flux=${await sha('flux|' + f.id)}; Path=/v1/lien; HttpOnly; SameSite=Lax; Max-Age=600${url.protocol === 'https:' ? '; Secure' : ''}` } });
  },
  'GET /v1/lien/retour': async ({ env, req, url }) => {
    const f = await flux(env, url.searchParams.get('state'), 'debut');
    if (!(req.headers.get('Cookie') || '').includes('flux=' + (await sha('flux|' + f.id)))) return page('Connexion refusée', '<p>Recommence depuis le jeu, dans un seul navigateur.</p>', 400);
    const code = url.searchParams.get('code');
    if (!code) return page('Connexion annulée', '<p>Tu peux fermer cette page et recommencer depuis le jeu.</p>');
    const p = fournisseur(env, f.fournisseur);
    const r = await fetch(p.jeton, { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded', Accept: 'application/json' }, body: new URLSearchParams({ grant_type: 'authorization_code', code, client_id: p.id, client_secret: p.secret, redirect_uri: url.origin + '/v1/lien/retour' }) });
    const d = r.ok ? await r.json() : {};
    const m = d.access_token ? await fetch(p.moi, { headers: { Authorization: 'Bearer ' + d.access_token } }) : { ok: false };
    const qui = m.ok ? await m.json() : {};
    const externe = String(qui[p.champ] || '');
    if (!externe) return page('Connexion refusée', `<p>${p.nom} n’a pas répondu comme prévu. Recommence depuis le jeu.</p>`, 502);
    const deja = await env.DB.prepare('SELECT joueur FROM liens WHERE fournisseur = ? AND externe = ?').bind(f.fournisseur, externe).first();
    let etat = deja ? 'pret' : 'nouveau', joueur = deja?.joueur ?? null;
    if (f.pour) {
      if (deja && deja.joueur !== f.pour) return page('Déjà utilisé', `<p>Ce compte ${p.nom} est déjà lié à un autre joueur.</p>`, 409);
      await env.DB.prepare('INSERT OR IGNORE INTO liens VALUES (?, ?, ?)').bind(f.fournisseur, externe, f.pour).run();
      etat = 'pret'; joueur = f.pour;
    }
    await env.DB.prepare("UPDATE flux SET etat = ?, externe = ?, joueur = ? WHERE id = ? AND etat = 'debut'").bind(etat, externe, joueur, f.id).run();
    return page('C’est bon', '<p>Tu es connecté. Retourne dans le jeu, tu peux fermer cette page.</p>');
  },
  'POST /v1/lien/suite': async ({ env, corps }) => {
    const f = await flux(env, corps.id);
    if (!pareil(await sha(String(corps.secret || '')), f.defi)) refuse('identifiants', 401);
    if (f.etat === 'debut') return { etat: 'attente' };
    if (f.etat === 'nouveau') {
      if (!corps.pseudo) return { etat: 'nouveau' };
      const [j] = await creer(env, pseudo(corps.pseudo), null);
      await env.DB.batch([env.DB.prepare('INSERT INTO liens VALUES (?, ?, ?)').bind(f.fournisseur, f.externe, j.id), env.DB.prepare('DELETE FROM flux WHERE id = ?').bind(f.id)]);
      return { etat: 'pret', ...(await ouvrir(env, j)) };
    }
    const j = await env.DB.prepare('SELECT * FROM joueurs WHERE id = ?').bind(f.joueur).first();
    await env.DB.prepare('DELETE FROM flux WHERE id = ?').bind(f.id).run();
    if (!j) refuse('introuvable', 404);
    if (j.banni) refuse('banni', 403);
    return { etat: 'pret', ...(await ouvrir(env, j)) };
  },
};
async function changer(env, j, mot) {
  const sel = hasard(16), sel2 = hasard(16), code = tirage(4) + '-' + tirage(4) + '-' + tirage(4);
  await env.DB.batch([
    env.DB.prepare('UPDATE joueurs SET sel = ?, passe = ?, sel_secours = ?, secours = ? WHERE id = ?').bind(sel, await etirer(mot, sel), sel2, await etirer(code, sel2), j.id),
    env.DB.prepare('DELETE FROM sessions WHERE joueur = ?').bind(j.id),
  ]);
  return code;
}
async function flux(env, id, etat) {
  const f = await env.DB.prepare('SELECT * FROM flux WHERE id = ? AND fin > ?').bind(String(id || ''), maintenant()).first();
  if (!f || (etat && f.etat !== etat)) refuse('expire', 410);
  return f;
}
export function page(titre, html, statut = 200) {
  return new Response(`<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${titre} · ÉCLIPSE</title><style>
body{margin:0;min-height:100vh;font:18px/1.55 Bahnschrift,"DIN Alternate","Segoe UI",sans-serif;background:linear-gradient(90deg,#ff9a5c 50%,#0b0d1a 50%);display:grid;place-items:center;color:#fff1df}
main{background:#14101c;padding:40px 44px;border-radius:28px;max-width:640px;margin:24px;box-shadow:0 20px 60px #0006}h1{margin:0 0 12px;font-size:34px}h2{font-size:22px;margin:28px 0 6px}a{color:#ffc857}
.code{font-size:56px;letter-spacing:.18em;color:#ffc857;margin:8px 0;font-weight:700}button,.b{display:inline-block;font:inherit;font-weight:700;background:#ffc857;color:#1a0b12;border:0;border-radius:99px;padding:14px 26px;cursor:pointer;text-decoration:none}
button:focus-visible,a:focus-visible{outline:3px solid #5fe6d2;outline-offset:3px}</style><main><h1>${titre}</h1>${html}</main></html>`,
    { status: statut, headers: { 'Content-Type': 'text/html; charset=utf-8', 'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action *; frame-ancestors 'none'", 'Referrer-Policy': 'no-referrer', 'X-Content-Type-Options': 'nosniff', 'Cache-Control': 'no-store' } });
}
