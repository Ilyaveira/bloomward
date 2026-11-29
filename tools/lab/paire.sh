#!/bin/bash
# Deux captures en parallèle (le maximum raisonnable en rendu logiciel : environ 4 minutes la paire).
# Usage : GODOT=... tools/lab/paire.sh "a.png --lab-view 3 ..." "b.png --lab-view 6 ..."
d=$(dirname "$0")
$d/capture.sh $1 & p1=$!
$d/capture.sh $2 & p2=$!
wait $p1; r1=$?
wait $p2; r2=$?
exit $((r1 + r2))
