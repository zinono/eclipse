// Essais du serveur, sur ce PC : node essais/essais.mjs [adresse]
import http from 'node:http';
import crypto from 'node:crypto';
import { ORIGINAUX } from '../src/originaux.js';
const U = process.argv[2] || 'http://127.0.0.1:8791';
let bien = 0, mal = 0;
const ok = (c, s, d) => { if (c) bien++; else { mal++; console.log('ECHEC', s, d === undefined ? '' : JSON.stringify(d).slice(0, 300)); } };
const sha = (s) => crypto.createHash('sha256').update(s).digest('hex');
const api = async (m, p, o = {}) => {
  const h = { 'CF-Connecting-IP': o.ip || '10.0.0.1' };
  if (o.j) h.Authorization = 'Bearer ' + o.j;
  let b = o.b;
  if (b && !Buffer.isBuffer(b)) { b = JSON.stringify(b); h['Content-Type'] = 'application/json'; }
  const r = await fetch(U + p, { method: m, headers: h, body: b, redirect: 'manual' });
  const t = Buffer.from(await r.arrayBuffer());
  let d = t; try { d = JSON.parse(t); } catch {}
  return { s: r.status, d, h: r.headers };
};
const post = (p, b, j, ip) => api('POST', p, { b, j, ip });
const mdp = (x) => sha('mdp' + x);
const S = Math.random().toString(36).slice(2, 7);
const inscrire = async (n, i) => (await post('/v1/inscription', { pseudo: n + S, passe: mdp(n) }, null, '10.1.0.' + i)).d;

// comptes
let r = await post('/v1/inscription', { pseudo: 'Ana_' + S, passe: mdp(1) }, null, '10.2.0.1');
ok(r.s === 200 && r.d.jeton.length === 64 && /^\w{4}-\w{4}-\w{4}$/.test(r.d.secours), 'inscription', r.d);
const ana = r.d;
ok((await post('/v1/inscription', { pseudo: 'aNÁ_' + S, passe: mdp(1) }, null, '10.2.0.2')).d.erreur === 'pseudo_pris', 'même pseudo');
for (const p of ['ab', 'a b c', 'x'.repeat(17), 'admin', '<b>hey', 'n1gg3r', 5, null]) ok((await post('/v1/inscription', { pseudo: p, passe: mdp(1) }, null, '10.2.1.' + Math.floor(Math.random() * 250))).s === 400, 'pseudo refusé ' + p);
ok((await post('/v1/inscription', { pseudo: 'Bob' + S, passe: 'court' }, null, '10.2.0.3')).s === 400, 'mot de passe non étiré');
ok((await post('/v1/connexion', { pseudo: 'ana_' + S, passe: mdp(1) })).s === 200, 'connexion');
ok((await post('/v1/connexion', { pseudo: 'ana_' + S, passe: mdp(2) })).s === 401, 'mauvais mot de passe');
ok((await post('/v1/connexion', { pseudo: 'personne', passe: mdp(2) })).s === 401, 'pseudo inconnu');
ok((await api('GET', '/v1/moi')).s === 401 && (await api('GET', '/v1/moi', { j: 'f'.repeat(64) })).s === 401, 'sans jeton');
r = await api('GET', '/v1/moi', { j: ana.jeton }); ok(r.d.joueur.pseudo === 'Ana_' + S && !JSON.stringify(r.d).includes('secours') && !('sel' in r.d.joueur), 'moi', r.d);
r = await post('/v1/moi', { bio: 'Salut\u202e\n toi', c1: 'FF0000', embleme: 3, xp: 120, succes: ['premier', '<x>', 'premier'] }, ana.jeton);
ok(r.d.joueur.bio === 'Salut  toi' && r.d.joueur.c1 === 'ff0000' && r.d.joueur.succes.length === 1 && r.d.joueur.xp === 120, 'profil', r.d);
ok((await post('/v1/moi', { c1: 'rouge' }, ana.jeton)).s === 400 && (await post('/v1/moi', { embleme: 99 }, ana.jeton)).s === 400, 'profil invalide');
r = await post('/v1/moi', { xp: 10 }, ana.jeton); ok(r.d.joueur.xp === 120 && r.d.joueur.bio !== '', 'xp ne baisse pas');
let n429 = 0; for (let i = 0; i < 12; i++) n429 += (await post('/v1/connexion', { pseudo: 'cible' + S, passe: mdp(i) }, null, '10.3.0.1')).s === 429; ok(n429 === 4, 'essais limités', n429);
// secours
r = await post('/v1/secours', { pseudo: 'Ana_' + S, code: 'AAAA-BBBB-CCCC', passe: mdp(3) }); ok(r.s === 401, 'faux code de secours');
r = await post('/v1/secours', { pseudo: 'Ana_' + S, code: ana.secours.toLowerCase().replaceAll('-', ' '), passe: mdp(3) }); ok(r.s === 200 && r.d.secours !== ana.secours, 'code de secours', r.d);
ok((await api('GET', '/v1/moi', { j: ana.jeton })).s === 401, 'anciennes sessions fermées'); ana.jeton = r.d.jeton;
ok((await post('/v1/connexion', { pseudo: 'Ana_' + S, passe: mdp(1) })).s === 401 && (await post('/v1/connexion', { pseudo: 'Ana_' + S, passe: mdp(3) })).s === 200, 'nouveau mot de passe');
ok((await post('/v1/passe', { ancien: mdp(1), passe: mdp(4) }, ana.jeton)).s === 401, 'changer sans l’ancien');
r = await post('/v1/passe', { ancien: mdp(3), passe: mdp(4) }, ana.jeton); ok(r.s === 200, 'changer'); ana.jeton = r.d.jeton;

// maps
const bob = await inscrire('Bob', 1), cyd = await inscrire('Cyd', 2), dan = await inscrire('Dan', 3);
const mid = crypto.randomBytes(6).toString('hex');
const fichier = Buffer.concat([Buffer.from('PK\x03\x04'), crypto.randomBytes(3_000_000)]);
const fiche = (x = {}) => ({ id: mid, titre: 'Nuit ' + S, artiste: 'Moi', texte: 'Ma map\nà moi', droits: true, bpm: 128, duree: 90, c1: 'ff0000', c2: '00ff00', rev: 1800000010, taille: fichier.length, sha: sha(fichier), diffs: [{ nom: 'normal', notes: 100, max: 220, portes: 3, etoiles: 3.21, empreinte: 'a'.repeat(32) }], ...x });
ok((await post('/v1/maps', fiche())).s === 401, 'publier sans compte');
for (const [k, x] of [['droits', { droits: false }], ['trop_gros', { taille: 21 * 1024 * 1024 }], ['titre', { titre: '  ' }], ['valeur', { diffs: [] }], ['valeur', { bpm: 'x' }], ['valeur', { id: '../../x' }], ['texte_interdit', { texte: 'fdp' }], ['valeur', { diffs: [{ nom: 'a', notes: 1, etoiles: 99, empreinte: 'a'.repeat(32) }] }]]) ok((await post('/v1/maps', fiche(x), bob.jeton)).d.erreur === k, 'fiche refusée ' + k + JSON.stringify(x).slice(0, 40));
ok((await api('PUT', `/v1/maps/${mid}/fichier`, { b: fichier, j: bob.jeton })).s === 410, 'fichier sans fiche');
ok((await post('/v1/maps', fiche(), bob.jeton)).d.pret, 'fiche');
ok((await api('GET', '/v1/maps/' + mid)).s === 404, 'invisible avant le fichier');
ok((await api('PUT', `/v1/maps/${mid}/fichier`, { b: fichier.subarray(0, 1000), j: bob.jeton })).s === 400, 'fichier tronqué');
ok((await api('PUT', `/v1/maps/${mid}/fichier`, { b: fichier, j: cyd.jeton })).s === 410, 'fichier par un autre');
r = await api('PUT', `/v1/maps/${mid}/fichier`, { b: fichier, j: bob.jeton }); ok(r.s === 200 && r.d.map.mienne && r.d.map.titre === 'Nuit ' + S, 'publier', r.d);
r = await api('GET', `/v1/maps?q=nuit%20${S}`); ok(r.d.maps.length === 1 && r.d.maps[0].auteur.pseudo === 'Bob' + S && !r.d.maps[0].mienne, 'chercher', r.d);
r = await api('GET', `/v1/maps?q=bob${S}`); ok(r.d.maps.length === 1, 'chercher par auteur');
r = await api('GET', `/v1/maps?q=%25`); ok(r.d.maps.length === 0, 'caractère spécial');
for (const t of ['recents', 'aimes', 'jouees', 'faciles', 'durs', 'constructor']) ok((await api('GET', '/v1/maps?tri=' + t)).s === 200, 'tri ' + t);
r = await api('GET', `/v1/maps/${mid}/fichier`, { j: cyd.jeton }); ok(r.s === 200 && Buffer.compare(r.d, fichier) === 0 && r.h.get('x-sha256') === sha(fichier), 'télécharger', r.s);
await api('GET', `/v1/maps/${mid}/fichier`, { j: cyd.jeton }); await new Promise((z) => setTimeout(z, 300));
ok((await api('GET', '/v1/maps/' + mid)).d.map.recus === 1, 'compté une fois');
ok((await post('/v1/maps', fiche({ rev: 1800000011 }), cyd.jeton)).d.erreur === 'pas_a_toi', 'voler une map');
ok((await post('/v1/maps', fiche(), bob.jeton)).d.erreur === 'deja', 'même version');
await post(`/v1/maps/${mid}/aime`, { oui: true }, cyd.jeton); r = await post(`/v1/maps/${mid}/aime`, { oui: true }, cyd.jeton); ok(r.d.aimes === 1, 'aimer une fois', r.d);
r = await api('GET', '/v1/maps?aimees=1', { j: cyd.jeton }); ok(r.d.maps.length === 1 && r.d.maps[0].aime, 'mes préférées');
r = await post(`/v1/maps/${mid}/aime`, { oui: false }, cyd.jeton); ok(r.d.aimes === 0, 'ne plus aimer');
await post(`/v1/maps/${mid}/commentaire`, { texte: 'Trop bien <b>!' }, cyd.jeton); ok((await post(`/v1/maps/${mid}/commentaire`, { texte: ' ' }, cyd.jeton)).s === 400, 'commentaire vide');
r = await api('GET', '/v1/maps/' + mid, { j: cyd.jeton }); ok(r.d.coms.length === 1 && r.d.coms[0].mien && r.d.map.coms === 1, 'commentaire', r.d);
ok((await api('DELETE', '/v1/commentaires/' + r.d.coms[0].id, { j: bob.jeton })).s === 404, 'effacer celui d’un autre');
ok((await api('DELETE', '/v1/commentaires/' + r.d.coms[0].id, { j: cyd.jeton })).s === 200 && (await api('GET', '/v1/maps/' + mid)).d.map.coms === 0, 'effacer le sien');

// scores
const [ck, co] = Object.entries(ORIGINAUX)[1];
const jeu = (x = {}) => ({ carte: 'o:' + ck, empreinte: co.empreinte, comptes: [co.notes, 0, 0, 0], combo: co.notes, score: co.notes * 500, mods: [], vitesse: 100, rejeu: Buffer.alloc(300, 7).toString('base64'), ...x });
r = await post('/v1/scores', jeu(), bob.jeton); ok(r.s === 200 && r.d.record && r.d.place >= 1 && r.d.points > 0, 'score', r.d);
const pb = r.d.points;
r = await post('/v1/scores', jeu({ score: 1000 }), bob.jeton); ok(!r.d.record && r.d.points === pb, 'moins bon score');
for (const [k, x] of [['trop de points', { score: 1e9 }], ['trop peu de notes', { comptes: [3, 0, 0, 0], combo: 3 }], ['trop de notes', { comptes: [9000, 0, 0, 0] }], ['combo', { combo: 99999 }], ['mod', { mods: ['XX'] }], ['mod hérité', { mods: ['constructor'] }], ['vitesse', { vitesse: 500 }], ['carte', { carte: 'o:rien/normal' }], ['autre version', { empreinte: 'b'.repeat(32) }], ['négatif', { comptes: [-1, 200, 0, 0] }]]) ok((await post('/v1/scores', jeu(x), cyd.jeton)).s >= 400, 'score refusé : ' + k);
r = await post('/v1/scores', { carte: `c:${mid}/normal`, empreinte: 'a'.repeat(32), comptes: [90, 10, 0, 5], combo: 60, score: 30000, mods: ['HD'], vitesse: 150 }, cyd.jeton); ok(r.s === 200 && r.d.valeur > 0, 'score sur une map', r.d);
r = await post('/v1/scores', { carte: 'i:' + 'c'.repeat(32), comptes: [90, 10, 0, 5], combo: 60, score: 30000, mods: [], vitesse: 100 }, cyd.jeton); ok(r.s === 200 && r.d.valeur === 0, 'score importé sans points', r.d);
r = await api('GET', '/v1/scores?carte=' + encodeURIComponent('o:' + ck), { j: bob.jeton }); ok(r.d.mien && r.d.scores.some((x) => x.pseudo === 'Bob' + S), 'tableau', r.d);
r = await api('GET', `/v1/rejeu?joueur=${bob.joueur.id}&carte=${encodeURIComponent('o:' + ck)}`); ok(r.s === 200 && r.d.donnees.length > 100, 'rejeu');
for (const k of [0, 2, 3]) await post('/v1/scores', { ...jeu({ mods: k ? ['HD'] : [] }), carte: 'o:' + Object.keys(ORIGINAUX)[k], ...((o) => ({ empreinte: o.empreinte, comptes: [o.notes, 0, 0, 0], combo: o.notes, score: o.notes * 400 }))(Object.values(ORIGINAUX)[k]) }, bob.jeton);
r = await api('GET', '/v1/joueurs/' + bob.joueur.id); { const p = r.d.scores.map((x) => x.points).filter((x) => x > 0); ok(p.length === 4 && r.d.joueur.points === Math.round(p.reduce((a, x, i) => a + x * 0.95 ** i, 0) + (1250 / 3) * (1 - 0.995 ** p.length)) && r.d.joueur.bonus === Math.round((1250 / 3) * (1 - 0.995 ** 4)), 'pp dégressifs et bonus', [p, r.d.joueur]); }
r = await api('GET', '/v1/classement'); const li = r.d.joueurs.map((x) => x.points); ok(li.every((x, i) => i === 0 || li[i - 1] >= x), 'classement trié');
// amis et profils
ok((await post('/v1/ami', { id: bob.joueur.id, oui: true }, cyd.jeton)).d.ami && (await post('/v1/ami', { id: cyd.joueur.id, oui: true }, cyd.jeton)).s === 404, 'amis');
r = await api('GET', '/v1/classement?amis=1', { j: cyd.jeton }); ok(r.d.joueurs.length === 2, 'classement des amis', r.d);
r = await api('GET', '/v1/joueurs/' + encodeURIComponent('bob' + S), { j: cyd.jeton }); ok(r.d.joueur.ami && r.d.joueur.maps === 1 && r.d.scores.length >= 1 && !('admin' in r.d.joueur), 'profil public', r.d);
// signalements
for (const q of [ana, cyd, dan]) await post('/v1/alerte', { genre: 'map', cible: mid, raison: 'test' }, q.jeton);
ok((await api('GET', '/v1/maps/' + mid)).s === 404 && (await api('GET', '/v1/maps/' + mid, { j: bob.jeton })).d.map.etat === 'cache', 'masquée après trois signalements');
ok((await post('/v1/maps', fiche({ rev: 1800000099 }), bob.jeton)).d.erreur === 'retiree', 'republier une map masquée');
ok((await api('GET', '/v1/moderation', { j: bob.jeton })).s === 403 && (await post('/v1/moderation', { action: 'montrer', cible: mid }, bob.jeton)).s === 403, 'modération réservée');

// Discord et Google, avec un faux fournisseur
let qui = 'ext' + S;
const faux = http.createServer((q, s) => { let b = ''; q.on('data', (x) => (b += x)); q.on('end', () => { s.setHeader('Content-Type', 'application/json'); if (q.url === '/jeton') s.end(JSON.stringify(b.includes('code=bon') ? { access_token: 'T' } : { error: 'x' })); else s.end(JSON.stringify(q.headers.authorization === 'Bearer T' ? { id: qui, sub: qui } : {})); }); }).listen(8799, '127.0.0.1');
const lier = async (f, j, codeOk = 'bon', garder = true) => {
  const secret = crypto.randomBytes(32).toString('hex');
  const d = (await post('/v1/lien/debut', { fournisseur: f, defi: sha(secret) }, j, '10.7.0.' + Math.floor(Math.random() * 250))).d;
  const p1 = await fetch(d.page); const h1 = await p1.text();
  const p2 = await fetch(d.page, { method: 'POST', redirect: 'manual' });
  const u = new URL(p2.headers.get('location'));
  const p3 = await fetch(`${U}/v1/lien/retour?state=${u.searchParams.get('state')}&code=${codeOk}`, { headers: garder ? { Cookie: p2.headers.get('set-cookie').split(';')[0] } : {} });
  return { d, secret, h1, u, p3, suite: (x = {}) => post('/v1/lien/suite', { id: d.id, secret, ...x }) };
};
let l = await lier('discord');
ok(l.h1.includes(l.d.code) && l.u.searchParams.get('scope') === 'identify' && l.p3.status === 200, 'page Discord', l.d);
ok((await post('/v1/lien/suite', { id: l.d.id, secret: 'x' })).s === 401, 'mauvais secret');
ok((await l.suite()).d.etat === 'nouveau' && (await l.suite({ pseudo: 'Bob' + S })).d.erreur === 'pseudo_pris', 'nouveau joueur Discord');
r = await l.suite({ pseudo: 'Dis' + S }); ok(r.d.etat === 'pret' && r.d.jeton && !r.d.joueur.passe, 'compte Discord', r.d); const dis = r.d;
ok((await l.suite()).s === 410, 'flux utilisé une fois');
l = await lier('discord'); r = await l.suite(); ok(r.d.etat === 'pret' && r.d.joueur.pseudo === 'Dis' + S, 'retour Discord', r.d);
l = await lier('google', null, 'faux'); ok(l.p3.status === 502 && (await l.suite()).d.etat === 'attente', 'code refusé');
l = await lier('google', null, 'bon', false); ok(l.p3.status === 400, 'autre navigateur refusé');
qui = 'goo' + S; l = await lier('google', dis.jeton); ok((await l.suite()).d.joueur.pseudo === 'Dis' + S && (await api('GET', '/v1/moi', { j: dis.jeton })).d.joueur.liens.length === 2, 'lier Google en plus');
qui = 'ext' + S; l = await lier('discord', bob.jeton); ok(l.p3.status === 409, 'Discord déjà lié à un autre');
faux.close();

// tout effacer
ok((await post('/v1/adieu', { pseudo: 'Bob' + S, passe: mdp('x') }, bob.jeton)).s === 401, 'supprimer sans mot de passe');
ok((await post('/v1/adieu', { pseudo: 'Bob' + S, passe: mdp('Bob') }, bob.jeton)).s === 200, 'supprimer');
ok((await api('GET', '/v1/moi', { j: bob.jeton })).s === 401 && (await api('GET', '/v1/joueurs/' + bob.joueur.id)).s === 404 && (await api('GET', '/v1/maps/' + mid)).s === 404, 'tout est effacé');
ok((await post('/v1/deconnexion', {}, cyd.jeton)).s === 200 && (await api('GET', '/v1/moi', { j: cyd.jeton })).s === 401, 'déconnexion');
// requêtes abîmées
for (const b of ['[1]', '{', 'null']) ok((await fetch(U + '/v1/connexion', { method: 'POST', body: b })).status === 400, 'corps abîmé ' + b);
ok((await api('GET', '/v1/maps/%E0%A4%A')).s < 500 && (await api('GET', '/v1/rien')).s === 404 && (await api('GET', '/')).s === 200 && (await api('GET', '/regles')).s === 200, 'chemins');
console.log(mal ? `SERVEUR ECHEC : ${mal}` : 'SERVEUR OK', bien, 'vérifications');
process.exit(mal ? 1 : 0);
