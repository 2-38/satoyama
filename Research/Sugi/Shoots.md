# Young sugi shoot

Original Satoyama geometry, light mask and generator. No third-party images, textures or mesh data are used. The design takes inspiration from botanical observations, not measurements of a particular plantation. It does not represent a scientific assessment of tree growth.

* The [Hokkaido Research Organization, Forest Products Research Institute](https://www.hro.or.jp/forest/research/fpri/koho/default/doumoku-index/sugi.html) describes the spiral arrangement and incurved needles of Cryptomeria japonica. The shoots here follow a spiral with a small jitter. A two-segment taper approximates each curved needle.
* [Forestry and Forest Products Research Institute, publication 161, table 4, pp. 82–83](https://www.ffpri.go.jp/fic/s/documents/161-6.pdf#page=10) gives measurements grouped by leaf forms. The illustrative generator draws lengths around 9.3–13.3 mm, opening angles around 27–41 degrees and spacing around 1.05–1.33 mm on a nominal 1 m branch. The ranges are chosen for the game using several groups as references. Variation within a spray and the shortening of growing tips change the final distribution. The width, bend, and branching hierarchy are artistic choices. The study concerned smaller specimens. The result is scaled in the game, so needles are not independently dimensioned at every distance.
* [World Agroforestry species record](https://apps.worldagroforestry.org/treedb2/AFTPDFS/Cryptomeria_japonica.PDF) gives additional context on the young conical crown, lower branches and foliage.

## Reproduce

In an empty working directory with a C++17 compiler and zlib, run

```sh
c++ -std=c++17 -O2 -ffp-contract=off cedar.cpp -lz -o cedar
./cedar sugi 37
python3 -IB auditBranch.py .
```

Files generated on Apple Silicon with Clang matched the three original digests on Linux x86-64 with GCC 15.2 during preparation. Compiler, libm and zlib versions may change the exact bytes.

`sugi.png` is a linear 512 × 512 two-channel PNG, grey value and straight coverage. The projected top view resolves the closest foliage over 4 × 4 samples per texel and shades from the stem to new growth. On a loader that premultiplies RGB, recover grey using R / max(A, epsilon) after rejecting low-alpha fragments. With non-premultiplied data, use R directly. Do not apply an sRGB conversion. For this specific seed, a box-filter estimate of the opaque area with a 0.32 threshold is 35.7% at 512 px, 43.5% at 64 px and 49.2% at 16 px. Moving the threshold gradually towards 0.5 at LOD 3 keeps those areas closer. Use the same mask for the sun shadow and the visible surface. Verify the result with the actual Metal texture, as perspective, compression and interpolation change these values.

`sugi.json` is the near mesh (12 triangles), `sugiFar.json` the reduced mesh (4 triangles). Faces are indexed triangles with normals pointing upward. Each row is local XYZ position, XYZ normal, UV and a flex weight in [0,1]. +Z from base to tip, +X across, +Y up. V=1 is the root and V=0 the tip. Full span 0.6 for length 1. The middle at Z=0 is exactly at the model origin. A single branch has a curved axis and drooping sides. The distance model samples these needles from the light and opacity mask.

## Foreground

The same generator also writes `sugiShoots.json`. Each row holds the positions at 0, 0.5 and 1 on a quadratic shoot, the two radii and the average brightness. `Sources/Evergreen.swift` evaluates this centreline again at the requested resolution. Its foreground model places clusters of recurved blades around these axes and brightens their tips. The number and spacing of the rendered blades vary with distance. The shader carries the primary axis's wind offset into secondary growth.
