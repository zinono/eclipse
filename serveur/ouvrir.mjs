// Met le serveur en ligne : node ouvrir.mjs (après `npx wrangler login`). Peut être relancé sans risque.
import { execSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
process.chdir(new URL('.', import.meta.url));
const env = { ...process.env, WRANGLER_SEND_METRICS: 'false', WRANGLER_HIDE_BANNER: 'true', CI: '1' };
const w = (c) => execSync('npx wrangler ' + c, { env, encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] });
const json = (c) => { const s = w(c); return JSON.parse(s.slice(s.search(/[[{]/))); };

const trouver = (l, nom, champ) => l.find((x) => x[champ] === nom);
let base = trouver(json('d1 list --json'), 'eclipse', 'name');
if (!base) { w('d1 create eclipse'); base = trouver(json('d1 list --json'), 'eclipse', 'name'); }
const espaces = () => json('kv namespace list').find((x) => /(^|-)FICHIERS$/.test(x.title));
let kv = espaces();
if (!kv) { w('kv namespace create FICHIERS'); kv = espaces(); }
if (!base?.uuid || !kv?.id) throw new Error('base ou espace introuvable');

let c = readFileSync('wrangler.jsonc', 'utf8');
c = c.replace(/("database_id":\s*")[^"]*/, '$1' + base.uuid).replace(/("binding":\s*"FICHIERS",\s*"id":\s*")[^"]*/, '$1' + kv.id);
if (!c.includes(base.uuid) || !c.includes(kv.id)) throw new Error('wrangler.jsonc : identifiants non placés');
writeFileSync('wrangler.jsonc', c);
w('d1 migrations apply eclipse --remote');
const s = w('deploy');
const adresse = /https:\/\/[a-z0-9.-]+\.workers\.dev/.exec(s)?.[0];
if (!adresse) throw new Error('adresse introuvable dans : ' + s);

// une adresse neuve met parfois une minute à répondre
let bon = false;
for (let i = 0; i < 30 && !bon; i++) {
  try { bon = (await fetch(adresse + '/v1/maps')).ok && (await fetch(adresse + '/v1/defi')).ok; } catch { /* pas encore prêt */ }
  if (!bon) await new Promise((r) => setTimeout(r, 3000));
}
if (!bon) throw new Error('en ligne, mais ne répond pas : ' + adresse);
writeFileSync('../serveur.json', JSON.stringify({ adresse }) + '\n');
console.log('Serveur ouvert : ' + adresse);
