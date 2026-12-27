# last->first step against the biggest normal step in the half second before it, on the encoded files
for f in "$@"; do n=$(ffprobe -v error -select_streams v -show_entries stream=nb_frames,width,r_frame_rate -of csv=p=0 "$f"); t=$(mktemp -d)
ffmpeg -loglevel error -sseof -0.5 -i "$f" -vf "scale=1600:-1" -fps_mode passthrough "$t/z%03d.png"; ffmpeg -loglevel error -i "$f" -vf "select='lt(n,1)',scale=1600:-1" -fps_mode passthrough "$t/zz%d.png"
ffmpeg -loglevel info -framerate 60 -pattern_type glob -i "$t/z*.png" -vf "tblend=all_mode=difference,signalstats,metadata=print:key=lavfi.signalstats.YAVG" -f null - 2>&1 | grep -oE "YAVG=[0-9.]+" | cut -d= -f2 > $t/v
awk -v n="$(basename "$f" .mov) $n" '{v[NR]=$1} END{m=0; for(i=1;i<NR;i++) if(v[i]>m) m=v[i]; print n, "steps", NR, "usual max", m, "wrap", v[NR], (v[NR]>1.6*m+150)?"CHECK":"ok"}' $t/v; rm -rf $t; done
