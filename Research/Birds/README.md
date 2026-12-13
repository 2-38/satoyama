# Scale references for regional bird watching

These are rendering inputs. The two shipped occurrence files determine the eligible scientific names, not this table. Do not infer presence, absence, abundance, seasonality, sex, a local subspecies, or additional breeding agents from this file.

## Reproduce

Use Python 3.10 or later and openpyxl 3.1.5. Supply local copies of the two published workbooks listed below. The extraction is offline and verifies both SHA-256 digests. From the project root, run the following command with the actual location of this script.

```sh
python3 Research/Birds/make_forms.py Assets avonet.xlsx list-ja.xlsx reproduced
cmp reproduced/BirdForm.json Assets/BirdForm.json
```

The input population is 61 + 9 records representing 65 distinct species. The checklist's two parts both give the same name for Zosterops japonicus. An exact, consistent label is kept once. No name substitution is performed. The extractor records six unresolved matches separately, including the gull and tit splits. Historical synonyms in guide accounts are only used for lengths of the corresponding bird, never as a join between occurrence, Japanese label and AVONET. 59 distinct morphology records remain (56 and 8 per bay, five shared). Every record has a reference total length. 57 have an independent reference for span. Use only the subset with matching renders and adequate evidence. A reference row does not mean a bird has been implemented.

## Definitions

- The top-level key is the exact binomial. Use the existing `colID` and `sites` for consistency checks and the game's occurrence index to decide what appears.
- `lengthMM` is the reference bill-tip to tail-tip total, not standing height or the bounding box of a bird with swept wings. `spanMM` is tip-to-tip in horizontal extension. Both are game targets in millimetres. For a published range the midpoint is a design choice, not a measured mean. Bounds are retained. `sexLengthMFMM` and `sexSpanMFMM`, when present, contain quoted male and female lengths in that order. The two midpoints are not necessarily reflected by a single animal.
- `culmenMM` runs from bill tip to skull base. Do not project that whole distance outside the head. `naresMM` runs from tip to the anterior edge of the nostrils. Width and depth are measured at that edge. `tarsusMM` runs from the tibiotarsal joint to the bend of the foot, excluding toes and upper leg.
- `wingMM` is measured on the unflattened wing, carpal joint to longest primary, not half the spread. `kippMM` is the distance between the tip of the first secondary and the longest primary. `tailMM` is longest rectrix tip to the point where the central rectrices enter the skin. Use these anatomical anchors when testing a rig. Natural poses can shorten projected lengths.
- `specimens` and `complete` are the AVONET species totals and the subset with all dimensions. They are not per-measurement sample sizes. The AVONET units here are mm. The inferred nares length for Corvus corone is deliberately null. A missing span for Emberiza fucata or Turdus naumanni is not zero and must not be filled from wing length.
- The summary measurements combine sexes and populations. They are independent of the field-guide scale references, which can refer to a different sample or geographic range. The records for Aythya marila, A. fuligula, Spatula clypeata, Columba livia and Gallinago gallinago use British guides for scale. They are not local Japanese surveys. Cross-check sexual dimorphism, plumage, and location before adding a render.

## Attribution and sources

Morphological fields, sample counts and Avibase concept IDs adapted from Joseph Tobias et al. (2022), [AVONET supplementary dataset 1, version 7](https://doi.org/10.6084/m9.figshare.16586228.v7), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). [Source workbook](https://ndownloader.figshare.com/files/34480856), sheet `AVONET2_eBird`. [Paper](https://doi.org/10.1111/ele.13898). Changes include a geographic and taxon subset, removal of an inferred value, renamed columns, a Japanese label and independent size references. No raw records, photos or location data are redistributed here. Keep credit for the adapted fields in builds.

Japanese names were cross-checked against the Ornithological Society of Japan, [Check-list of Japanese Birds, 8th edition, 2024, list v1](https://ornithology.jp/checklist.html), [workbook](https://ornithology.jp/materials/checklist/jpbirdlist8ed_ver1.xlsx), species rows only. The society allows secondary processing at the user's responsibility.

`proportions.json` is a curated factual lookup. Each record contains its reference URL. Sources include Japan's MLIT Ota River and other regional offices, Niigata City, the Niigata Prefecture bird collection, Aizuwakamatsu City, Gifu Prefecture, Miharu Town, the Akita Forest Support Center, Wildlife Commons, the Hong Kong Bird Watching Society and The Wildlife Trusts. No illustrations, species accounts or sound recordings were copied. Lengths given in cm were converted to mm. Keep these references with the adapted table. The screen labels and models are original game material.
