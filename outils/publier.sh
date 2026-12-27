#!/bin/bash
# Prépare une version : outils/publier.sh <version> <adresse du dépôt>
# Crée publication/ : Eclipse.pck (mise à jour), version.json (annonce) et Eclipse.zip (jeu complet).
set -e
cd "$(dirname "$0")/.."
V="$1"; PAGE="$2"; OUT="${3:-publication}"
[ -n "$V" ] && [ -n "$PAGE" ] || { echo "usage : publier.sh <version> <adresse>"; exit 1; }
G="$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64"
G="$(cygpath -u "$G")"
rm -rf "$OUT"; mkdir -p "$OUT/Eclipse"
echo "{\"version\": \"$V\", \"page\": \"$PAGE\"}" > version.json
"${G}_console.exe" --headless --path . --import > /dev/null 2>&1
"${G}_console.exe" --headless --path . --script outils/emballer.gd -- "$(cygpath -m "$(realpath "$OUT")")/Eclipse.pck" 2>/dev/null | grep -E "fichiers|ERREUR"
SHA=$(sha256sum "$OUT/Eclipse.pck" | cut -d' ' -f1)
MOTEUR=$("${G}_console.exe" --version | grep -oE '^[0-9]+\.[0-9]+(\.[0-9]+)?'); [[ $MOTEUR == *.*.* ]] || MOTEUR=$MOTEUR.0
echo "{\"version\": \"$V\", \"sha256\": \"$SHA\", \"moteur\": \"$MOTEUR\"}" > "$OUT/version.json"
cp "$OUT/Eclipse.pck" "$OUT/Eclipse/"; cp "${G}.exe" "$OUT/Eclipse/Eclipse.exe"; python outils/icone.py pose "$(cygpath -w "$(realpath "$OUT")/Eclipse/Eclipse.exe")"; cp outils/envoi/*.txt "$OUT/Eclipse/"
powershell -NoProfile -Command "Add-Type -A System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::CreateFromDirectory('$(cygpath -w "$(realpath "$OUT")/Eclipse")','$(cygpath -w "$(realpath "$OUT")")\\Eclipse.zip',[IO.Compression.CompressionLevel]::Optimal,\$true)"
rm -rf "$OUT/Eclipse"; cat "$OUT/version.json"; ls -la "$OUT"
