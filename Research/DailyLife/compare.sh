#!/bin/bash
# Local text-only comparisons. Run from a source tree after ./build.sh.
set -euo pipefail
if [[ $# != 3 ]]; then
    echo "usage: bash Research/DailyLife/compare.sh gemma|qwen|muse /path/to/model.gguf new-directory" >&2
    exit 2
fi
case "$1" in gemma|qwen|muse) ;; *) echo "unknown template" >&2; exit 2 ;; esac
root=$(cd "$(dirname "$0")/../.." && pwd)
source="$root/Bridge/Inference/engine.cpp"
inference="$root/.build/inference"
frameworks="$root/Satoyama.app/Contents/Frameworks"
[[ -f "$2" && -d "$frameworks" && -f "$inference/headers/llama.h" ]] || {
    echo "check the model path and run ./build.sh first" >&2
    exit 1
}
umask 077
mkdir "$3"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/satoyama-lines.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
for seed in 731 982; do
    # Match both the llama context and the per-call decode chunk. Keep
    # changes private to the experiment, leaving the signed app intact.
    sed -e 's/std::min(count, 32)/std::min(count, 512)/' \
        -e 's/cp.n_ubatch=32/cp.n_ubatch=512/' \
        -e "s/LLAMA_DEFAULT_SEED/$seed/g" "$source" > "$tmp/worker.cpp"
    grep -Fq 'std::min(count, 512)' "$tmp/worker.cpp"
    grep -Fq 'cp.n_ubatch=512' "$tmp/worker.cpp"
    grep -Fq "llama_sampler_init_dist($seed)" "$tmp/worker.cpp"
    xcrun clang++ -std=c++17 -arch arm64 -mmacosx-version-min=27.0 -O2 \
        -I"$inference/headers" "$tmp/worker.cpp" -L"$inference/llama-b13171" -lllama \
        -Wl,-rpath,"$frameworks" -o "$tmp/lines$seed"
    codesign --force --sign - "$tmp/lines$seed"
    python3 "$root/Research/DailyLife/dialogue.py" "$tmp/lines$seed" "$2" "$1" > "$3/lines-$seed.jsonl"
    python3 "$root/Research/DailyLife/dialogue.py" "$tmp/lines$seed" "$2" "$1" --schedule > "$3/plans-$seed.jsonl"
done
python3 "$root/Research/DailyLife/dialogue.py" --score "$3/plans-731.jsonl" "$3/plans-982.jsonl"
