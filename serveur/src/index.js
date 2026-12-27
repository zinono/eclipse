// ÉCLIPSE en ligne. Toutes les réponses du jeu sont en JSON ; une erreur donne { erreur: "code" }.
import { Refus, refuse, frein, source } from './outils.js';
import { routes as comptes, session, disponibles, page } from './comptes.js';
import { routes as maps } from './maps.js';
import { routes as scores } from './scores.js';

const ROUTES = { ...comptes, ...maps, ...scores };
const LIBRES = new Set(['POST /v1/inscription', 'POST /v1/connexion', 'POST /v1/secours', 'POST /v1/lien/debut', 'POST /v1/lien/suite', 'GET /v1/lien/aller', 'POST /v1/lien/aller', 'GET /v1/lien/retour',
  'GET /v1/maps', 'GET /v1/maps/:', 'GET /v1/maps/:/fichier', 'GET /v1/scores', 'GET /v1/rejeu', 'GET /v1/classement', 'GET /v1/joueurs/:', 'GET /v1/defi']);
const json = (d, statut = 200) => new Response(JSON.stringify(d), { status: statut, headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' } });

function trouver(methode, chemin) {
  const k = methode + ' ' + chemin;
  if (Object.hasOwn(ROUTES, k)) return [k, null];
  const m = /^(\/v1\/[a-z]+)\/([^/]{1,60})(\/[a-z]+)?$/.exec(chemin);
  if (!m) return [null];
  const q = `${methode} ${m[1]}/:${m[3] || ''}`;
  try { return Object.hasOwn(ROUTES, q) ? [q, decodeURIComponent(m[2])] : [null]; } catch { return [null]; }
}
async function repondre(req, env, ctx) {
  const url = new URL(req.url);
  if (url.pathname === '/') return accueil(env);
  if (url.pathname === '/regles') return regles();
  if (url.pathname === '/v1') return json({ jeu: 'eclipse', version: 1, liens: disponibles(env) });
  const [k, arg] = trouver(req.method, url.pathname);
  if (!k) refuse('introuvable', 404);
  let corps = {};
  if (req.method === 'POST' && k !== 'POST /v1/lien/aller') {
    if (Number(req.headers.get('Content-Length') || 0) > 200000) refuse('trop_gros', 413);
    const s = await req.text();
    if (s.length > 200000) refuse('trop_gros', 413);
    try { corps = s ? JSON.parse(s) : {}; } catch { refuse('valeur'); }
    if (typeof corps !== 'object' || corps === null || Array.isArray(corps)) refuse('valeur');
  }
  const moi = k.startsWith('POST /v1/lien') || k.startsWith('GET /v1/lien') ? null : await session(env, req);
  if (!moi && !LIBRES.has(k)) refuse('connexion', 401);
  const r = await ROUTES[k]({ env, req, url, corps, moi, arg, plus: (p) => ctx.waitUntil(p) });
  return r instanceof Response ? r : json(r);
}
export default {
  async fetch(req, env, ctx) {
    try { return await repondre(req, env, ctx); } catch (e) {
      if (e instanceof Refus) return json({ erreur: e.message }, e.statut);
      console.error(req.method, new URL(req.url).pathname, e?.stack || e);
      return json({ erreur: 'panne' }, 500);
    }
  },
};
const accueil = (env) => page('ÉCLIPSE', `<p>Un jeu de rythme à quatre touches, entre Soleil et Lune. Crée tes maps, partage-les, et bats les scores des autres joueurs.</p><p><a class="b" href="${env.JEU}/releases/latest">Télécharger le jeu</a></p><p><a href="/regles">Règles et données personnelles</a></p>`);
const regles = () => page('Règles et données', `<h2>Règles</h2><p>Publie seulement des maps dont tu as le droit de partager la musique. Pas d’insultes, pas de contenu haineux ou sexuel, pas de triche. Une map ou un message signalé par trois joueurs est masqué, puis un modérateur décide.</p>
<h2>Ce qui est gardé</h2><p>Ton pseudo, ton profil, tes scores, tes maps, tes messages et, si tu te connectes avec Discord ou Google, un simple numéro de compte. Ton adresse e-mail n’est jamais demandée ni lue. Ton mot de passe n’est gardé que sous une forme illisible. Ton adresse IP n’est pas enregistrée ; une empreinte qui change chaque jour limite les abus.</p>
<h2>Tout effacer</h2><p>Dans le jeu : Compte, puis Supprimer mon compte. Tout disparaît aussitôt, y compris tes maps.</p>`);
