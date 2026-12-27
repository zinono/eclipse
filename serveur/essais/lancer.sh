#!/bin/bash
# Serveur d'essai sur ce PC : essais/lancer.sh <dossier des données> [port]
cd "$(dirname "$0")/.."
export WRANGLER_SEND_METRICS=false WRANGLER_HIDE_BANNER=true CI=1
npx wrangler d1 migrations apply eclipse --local --persist-to "$1" > "$1.log" 2>&1
exec npx wrangler dev --local --persist-to "$1" --port "${2:-8791}" --ip 127.0.0.1 --show-interactive-dev-session=false --var FAUX:http://127.0.0.1:8799 --var DISCORD_ID:d --var DISCORD_SECRET:s --var ANCIENNETE:0 --var GOOGLE_ID:g --var GOOGLE_SECRET:s >> "$1.log" 2>&1
