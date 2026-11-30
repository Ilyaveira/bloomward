#!/bin/bash
# Petit film du personnage qui traverse la prairie (960x540, 24 images/s, environ 3 s de calcul par image).
# Usage : GODOT=... tools/lab/film.sh sortie.mp4 vue vitesse [images] [images_coupées_au_début] [arguments du labo]
#   vue 4 = trois quarts arrière, 8 = profil ; vitesse 1.5 = marche, 4.5 = course (rester sous 100 images en course).
set -uo pipefail
out=$(realpath -m "$1"); vue=$2; vitesse=$3; n=${4:-124}; coupe=${5:-22}
shift 3; [ $# -gt 0 ] && shift; [ $# -gt 0 ] && shift
export VK_ICD_FILENAMES=${VK_ICD_FILENAMES:-/opt/lavapipe/lvp_icd.json}
tmp=$(mktemp -d)
cd "$(dirname "$0")/../.."
timeout 1500 xvfb-run -a -s "-screen 0 960x540x24" "$GODOT" --audio-driver Dummy --resolution 960x540 --write-movie "$tmp/film.avi" --fixed-fps 24 --quit-after $n -- --lab 3 --lab-view $vue --lab-time 1 --lab-walk $vitesse --lab-perso ${PERSO:-2} "$@" > "$tmp/log.txt" 2>&1
ffmpeg -y -loglevel error -i "$tmp/film.avi" -vf "select='gte(n,$coupe)',setpts=N/24/TB" -an -c:v libx264 -pix_fmt yuv420p -crf 20 "$out" && rm -rf "$tmp" && ls -la "$out"
