// Petits outils communs : erreurs, empreintes, textes, freins.
export class Refus extends Error {
  constructor(code, statut = 400) { super(code); this.statut = statut; }
}
export const refuse = (code, statut) => { throw new Refus(code, statut); };
export const maintenant = () => Math.floor(Date.now() / 1000);
const enc = new TextEncoder();
export const hex = (b) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, '0')).join('');
export const sha = async (s) => hex(await crypto.subtle.digest('SHA-256', enc.encode(s)));
export const hasard = (n = 32) => hex(crypto.getRandomValues(new Uint8Array(n)));

/** Le jeu envoie déjà un mot de passe étiré (PBKDF2, 40 000 tours) ; le serveur l'étire encore avec un sel au hasard. */
export async function etirer(passe, sel) {
  const k = await crypto.subtle.importKey('raw', enc.encode(passe), 'PBKDF2', false, ['deriveBits']);
  return hex(await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt: enc.encode(sel), iterations: 5000 }, k, 256));
}
/** Comparaison en temps constant. */
export function pareil(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string' || a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}
/** Texte sur une ligne ou plusieurs, sans caractères de contrôle ni inversions de sens. */
export function texte(x, max, lignes = false) {
  if (typeof x !== 'string') return '';
  x = x.normalize('NFC').replace(/[\u200b-\u200f\u202a-\u202e\u2060-\u2069\ufeff]/g, '');
  x = lignes ? x.replace(/[\u0000-\u0009\u000b-\u001f\u007f]/g, ' ').replace(/\n{3,}/g, '\n\n') : x.replace(/[\u0000-\u001f\u007f]/g, ' ');
  return [...x.trim()].slice(0, max).join('');
}
export function nombre(x, min, max) {
  if (typeof x !== 'number' || !Number.isFinite(x) || x < min || x > max) refuse('valeur');
  return x;
}
export const entier = (x, min, max) => Math.floor(nombre(x, min, max));
export const couleur = (x) => (typeof x === 'string' && /^[0-9a-f]{6}$/i.test(x) ? x.toLowerCase() : refuse('valeur'));
export const simple = (s) => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');

const LEET = { 0: 'o', 1: 'i', 3: 'e', 4: 'a', 5: 's', 7: 't', '@': 'a', $: 's' };
const INTERDITS = ['nigg', 'negr', 'hitler', 'nazi', 'fdp', 'filsdepute', 'encule', 'salope', 'pute', 'tapette', 'pede', 'faggot', 'cunt', 'rape', 'viol', 'kys'];
const ENTIERS = ['viol', 'rape', 'pede', 'pute', 'fdp', 'kys', 'nazi', 'cunt'];     // trop courts pour être cherchés dans un mot
export function grossier(s) {
  const mots = simple(s).replace(/[013457@$]/g, (c) => LEET[c]);
  const colle = mots.replace(/[^a-z]/g, '');
  const liste = mots.split(/[^a-z]+/);
  return INTERDITS.some((m) => (ENTIERS.includes(m) ? liste.includes(m) || colle === m : colle.includes(m)));
}
const RESERVES = ['admin', 'eclipse', 'moderateur', 'moderator', 'support', 'staff', 'officiel', 'official', 'system', 'systeme'];
export function pseudo(x) {
  if (typeof x !== 'string' || !/^[\p{L}\p{N}_.-]{3,16}$/u.test(x)) refuse('pseudo');
  if (grossier(x) || RESERVES.includes(simple(x))) refuse('pseudo_interdit');
  return x;
}
/** Deux pseudos qui ne diffèrent que par la casse ou les accents sont le même. */
export const cle = (p) => simple(p);

/** Compte les demandes d'une même source ; au-delà de `max` pendant `duree` secondes, refuse. */
export async function frein(env, nom, max, duree) {
  const t = maintenant();
  const r = await env.DB.prepare(
    `INSERT INTO freins(cle, n, fin) VALUES (?1, 1, ?2)
     ON CONFLICT(cle) DO UPDATE SET n = CASE WHEN fin < ?3 THEN 1 ELSE n + 1 END, fin = CASE WHEN fin < ?3 THEN ?2 ELSE fin END RETURNING n`
  ).bind(nom, t + duree, t).first();
  if (r.n > max) refuse('trop_vite', 429);
}
/** L'adresse n'est jamais gardée : seulement une empreinte qui change chaque jour. */
export async function source(req) {
  const ip = req.headers.get('CF-Connecting-IP') || 'local';
  return (await sha('eclipse|' + Math.floor(Date.now() / 86400000) + '|' + ip)).slice(0, 20);
}
