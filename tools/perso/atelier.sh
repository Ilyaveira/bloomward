#!/bin/bash
# Met en place l'atelier de personnages (Godot, Blender en module Python, MPFB, packs MakeHuman CC0).
# Usage : tools/perso/atelier.sh [pack ...]      ex. : tools/perso/atelier.sh suits02 hair01
# Packs vus en CC0 le 28/11/2026 : dress01 equipment01 gloves01 hair01 hats01 hats02 masks01 pants01 shirts01 shoes01
#   skirts01 suits01 suits02 makehuman_system_assets. Toujours relire la licence sur la page du pack avant usage.
# Dossier : $ATELIER (défaut /tmp/claude-0/atelier). Relançable : ce qui existe déjà n'est pas refait.
# Réseau nécessaire : github.com, pypi.org, files.makehumancommunity.org (packs).
set -euo pipefail
A=${ATELIER:-/tmp/claude-0/atelier}
mkdir -p "$A"
if [ ! -x "$A/godot/Godot_v4.5.1-stable_linux.x86_64" ]; then
	mkdir -p "$A/godot"
	curl -fsSL -o "$A/godot/godot.zip" https://github.com/godotengine/godot/releases/download/4.5.1-stable/Godot_v4.5.1-stable_linux.x86_64.zip
	(cd "$A/godot" && unzip -q -o godot.zip && rm godot.zip)
fi
if [ ! -x "$A/bpyenv/bin/python" ]; then
	uv venv -q --python 3.13 "$A/bpyenv"
	uv pip install -q --python "$A/bpyenv/bin/python" bpy==5.2.5 numpy pillow
fi
if [ ! -d "$A/mpfb2/src/mpfb" ]; then
	git clone -q https://github.com/makehumancommunity/mpfb2 "$A/mpfb2"
	git -C "$A/mpfb2" checkout -q d9648f3
fi
# Les packs sont des fichiers téléchargés : chacun dans son propre dossier, jamais exécutés.
for p in "$@"; do
	if [ ! -d "$A/mh_packs/$p/x" ]; then
		mkdir -p "$A/mh_packs/$p/x"
		# Seule la variante CC0 est acceptée : un pack qui n'existe qu'en CC-BY échoue ici, exprès.
		curl -fsSL -o "$A/mh_packs/$p/$p.zip" "https://files.makehumancommunity.org/asset_packs/$p/${p}_cc0.zip" \
			|| { rmdir "$A/mh_packs/$p/x" "$A/mh_packs/$p"; echo "Pack $p : pas de variante CC0 à cette adresse, pack écarté." >&2; exit 1; }
		(cd "$A/mh_packs/$p/x" && unzip -q -o "../$p.zip" && rm "../$p.zip")
	fi
done
echo "GODOT=$A/godot/Godot_v4.5.1-stable_linux.x86_64"
echo "BPY=$A/bpyenv/bin/python"
echo "MPFB_SRC=$A/mpfb2/src/mpfb"
echo "MH_PACKS=$A/mh_packs"
