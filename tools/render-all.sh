#!/bin/bash
# Renders the videos that are missing from videos/. Takes several hours on an M4.
cd "$(dirname "$0")"; T=$(mktemp -d); swiftc -O render.swift -o "$T/render"; cp scenes.metal "$T/"
names=(aurora tide cloudline silk abyss ridgeline snowfall fireflies rain neon warp lava planet contour blocks ember clay nightshift orb twins koi lanterns train island jellyfish pixels network chat ribbons garden robots)
moods=(dawn day dusk night)
one() { [ -f "../videos/$2.mov" ] || { nice "$T/render" "$1" "$T/$2.mov" && mv "$T/$2.mov" ../videos/ && echo "$2"; }; }
list=(); for i in 0 3 4 9 10 11 12 13 14 15 19 20 21 23 24 25 26 28 29 30; do list+=("$i ${names[$i]}"); done
for i in 6 5 1 2; do for m in 0 1 2 3; do list+=("$i:$m ${names[$i]}-${moods[$m]}"); done; done
for k in 0 1; do ( for ((n=k;n<${#list[@]};n+=2)); do one ${list[$n]}; done ) & done; wait
# the scenes in web/ are drawn by Chrome
export PW="$PWD/web/node_modules" ENC="-vf scale=3200:1800:flags=lanczos:out_color_matrix=bt709:out_range=tv,format=p010le -c:v hevc_videotoolbox -profile:v main10 -b:v 8M -g 60 -tag:v hvc1 -colorspace bt709 -color_primaries bt709 -color_trc bt709"
for f in web/*.html; do id=$(basename "$f" .html); [ -f "../videos/$id.mov" ] || { nice node web/render.mjs "$f" "$T/$id.mov" 1200 && mv "$T/$id.mov" ../videos/ && echo "$id"; }; done
