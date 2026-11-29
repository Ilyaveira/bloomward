#!/bin/bash
# Capture une image du laboratoire de style (rendu logiciel, sans carte graphique).
# Usage : GODOT=... tools/lab/capture.sh sortie.png [arguments du labo]
#   ex. : tools/lab/capture.sh /tmp/x.png --lab-view 3 --lab-time 1 --lab-perso 2 --lab-walk 1.5 --lab-phase 0.9
# Personnage décrit par une fiche : --lab-perso 1 --lab-fiche futur_vegetal (assets/models/mpfb/<nom>.json).
# Vues : 2 dos de près, 3 face, 6 portrait, 7 profil ; --lab-walk en m/s (1.5 marche, 4.5 course), --lab-phase fige le pas.
set -uo pipefail
out=$(realpath -m "$1"); shift
export VK_ICD_FILENAMES=${VK_ICD_FILENAMES:-/opt/lavapipe/lvp_icd.json}
cd "$(dirname "$0")/../.."
timeout 580 xvfb-run -a -s "-screen 0 ${TAILLE:-1600x900}x24" "$GODOT" --audio-driver Dummy --resolution ${TAILLE:-1600x900} -- --lab 3 "$@" --screenshot "$out" 2>&1 \
	| grep -E "SCRIPT ERROR|Parse Error|Capture|shader|at: " | grep -v "ALSA\|audio\|status < 0\|resources still\|cleanup\|clear (" | head -20
test -s "$out"
