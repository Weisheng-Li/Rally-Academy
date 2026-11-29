#!/bin/sh
# Punch clear on vs off, one process per slice (Lua is single-threaded: this uses the cores).
# Run from the repo root:  sh tools/sim/parallel_punch.sh [matches per slice] [slices per level]
# Each level: `slices` slices of punch vs plain clear, 2 of the control (both punch).
N=${1:-50}
K=${2:-6}
LOVE="${LOVE:-/c/Program Files/LOVE/lovec.exe}"
OUT=$(mktemp -d)
i=0
for lvl in 5 6; do
  s=1
  while [ $s -le $K ]; do
    "$LOVE" tools/sim punch "$N" "$lvl" vs $((lvl * 1000 + s)) > "$OUT/$i.txt" 2>&1 &
    i=$((i + 1)); s=$((s + 1))
  done
  for s in 1 2; do
    "$LOVE" tools/sim punch "$N" "$lvl" ctrl $((lvl * 1000 + 500 + s)) > "$OUT/$i.txt" 2>&1 &
    i=$((i + 1))
  done
done
wait
cat "$OUT"/*.txt | grep '^RAW' | awk '
  { k = $2 " " $3; m[k] += $4; w[k] += $5; a[k] += $6; b[k] += $7 }
  END {
    for (k in m) {
      split(k, p, " ")
      name = (p[1] == 5) ? "National" : "Elite"
      what = (p[2] == "vs") ? "punch vs plain clear" : "control, both punch "
      wr = w[k] / m[k]; pr = a[k] / (a[k] + b[k])
      printf "%-8s %s: %4d matches  wins %4.1f%% +-%4.1f   points %4.1f%% +-%3.1f\n", name, what, m[k],
        wr * 100, 196 * sqrt(wr * (1 - wr) / m[k]), pr * 100, 196 * sqrt(pr * (1 - pr) / (a[k] + b[k]))
    }
  }' | sort
rm -rf "$OUT"
