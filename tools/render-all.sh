#!/bin/bash
# Renders the videos that are missing from videos/. Takes about three hours on an M4.
cd "$(dirname "$0")"; T=$(mktemp -d); swiftc -O render.swift -o "$T/render"; cp scenes.metal "$T/"
names=(aurora tide cloudline silk abyss ridgeline snowfall fireflies rain neon warp lava planet contour blocks ember clay nightshift orb twins koi lanterns train island jellyfish pixels network chat ribbons garden robots)
moods=(dawn day dusk night)
one() { [ -f "../videos/$2.mov" ] || { nice "$T/render" "$1" "$T/$2.mov" && mv "$T/$2.mov" ../videos/ && echo "$2"; }; }
list=(); for i in 16 17 15 18 19 9 10 11 12 13 14 8 7 0 3 4 20 21 22 24 25 26 27 28 29 30 23; do list+=("$i ${names[$i]}"); done
for i in 6 5 1 2; do for m in 0 1 2 3; do list+=("$i:$m ${names[$i]}-${moods[$m]}"); done; done
for k in 0 1; do ( for ((n=k;n<${#list[@]};n+=2)); do one ${list[$n]}; done ) & done; wait
