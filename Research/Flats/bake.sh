#!/bin/bash
# 1. On the Mac run 'bash Saver/build detail' from the repository root.
# 2. In an empty working directory run /path/to/.build/detail/detail --room-fit --write
# 3. In that directory (or a copy on Linux) run
#    bash /path/to/Research/Flats/bake.sh /path/to/Assets/Home.light
set -eu
test "$#" = 1 || { echo 'Usage: bake.sh /path/to/Home.light' >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd)
stage=$(mktemp -d)
trap 'rm -f "$stage/light" "$stage/"*.rgba; rmdir "$stage"' EXIT
opts=(-O3 -ffp-contract=off -std=c++17)
if [[ $(uname) = Linux ]]; then opts+=(-fopenmp); fi
"${CXX:-c++}" "${opts[@]}" "$here/light.cpp" -o "$stage/light"
for plan in suite lobby workroom sitting; do
    "$stage/light" "$plan.tri" "$stage/$plan.rgba"
done
out=$1
if [[ $out != /* ]]; then out=$PWD/$out; fi
(cd "$stage" && python3 "$here/pack.py" "$out")
