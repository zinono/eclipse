# Serveur d'ÉCLIPSE

Un Worker Cloudflare (offre gratuite), une base D1 et un espace KV pour les fichiers.

- Essayer sur son PC : `bash essais/lancer.sh <dossier des données>`, puis `node essais/essais.mjs`.
- Ouvrir le vrai serveur : `npx wrangler login`, puis `node ouvrir.mjs`. Le script crée la base et l'espace, met le serveur en ligne, le vérifie et écrit son adresse dans `../serveur.json`. Il peut être relancé sans risque.
- Il reste à envoyer `serveur.json` sur la branche `main` du dépôt : tous les jeux déjà installés s'y connectent alors, sans mise à jour.

## Discord et Google
Chaque bouton apparaît dans le jeu dès que ses deux clés existent :
- adresse de retour à déclarer chez eux : `<adresse du serveur>/v1/lien/retour`
- `npx wrangler secret put DISCORD_ID`, puis `DISCORD_SECRET`
- `npx wrangler secret put GOOGLE_ID`, puis `GOOGLE_SECRET`

## Modérateur
`npx wrangler d1 execute eclipse --remote --command "UPDATE joueurs SET admin = 1 WHERE pseudo = 'TonPseudo'"`

## Scores vérifiés
Chaque score arrive avec sa partie : `src/jeu.js` la rejoue avec les règles de `scripts/play.gd` et refuse ce qui ne colle pas. **Une règle changée dans l'un doit l'être dans l'autre**, puis `node essais/essais.mjs`. Les étoiles des maps sont calculées ici, jamais crues sur parole.
`node essais/effet.mjs <dossier>` montre ce qu'un changement de barème ferait aux vrais joueurs, sans rien écrire.

Quand un morceau d'origine change : `godot --path .. -- --originaux`, puis `npx wrangler deploy`.
