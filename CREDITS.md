# 素材とデータ

- 舗装した道には Rob Tuytel による [Asphalt 02](https://polyhaven.com/a/asphalt_02)（Poly Haven、[CC0](https://polyhaven.com/license)）を使いました。幅3 mの路面を撮影した素材です。色、法線、高さ、ARMの各画像は2Kです。
- 道と畝には [Stony Dirt Path](https://polyhaven.com/a/stony_dirt_path)（eye-candy.xyz、Poly Haven、[CC0](https://polyhaven.com/license)）を使いました。撮影幅2.2 mに合わせ、色（diffuse）と法線（OpenGL normal）には4K、高さとARMには2KのJPEGを使います。道の中央は踏み固めた土の起伏を浅くし、雨が降ると土の色が濃くなります。
- 林床と草地には Poly Haven の [Forest Ground 04](https://polyhaven.com/a/forest_ground_04) と [Grass Path 2](https://polyhaven.com/a/grass_path_2) を使いました。色、法線、高さ、ARMは2Kです。いずれも [CC0](https://polyhaven.com/license) で、[地表素材の照合用ハッシュ](Research/Ground.sha256) を記録しました。
- Poly Haven の [Wood Table 001](https://polyhaven.com/a/wood_table_001) と [Rocky Terrain 02](https://polyhaven.com/a/rocky_terrain_02) は、色、法線、ARMに1Kの画像を使いました。[CC0](https://polyhaven.com/license) です。
- [MakeHuman Community / MPFB2](https://github.com/makehumancommunity/mpfb2/tree/0bf1118c5918b60c6f86c7ad7f05fa3cf1012613/src/mpfb/data) の `base.obj` と `asian-{male,female}-young.target.gz` を加工して頭と手を作りました。頬や顎が年齢とともに変わる様子には、同じ系列の `child` と `old` も使っています。[加工手順と照合方法](Research/Portraits.md#年齢による輪郭の変化)を記録しました。[コア素材は CC0](https://github.com/makehumancommunity/mpfb2/blob/0bf1118c5918b60c6f86c7ad7f05fa3cf1012613/LICENSE.md) です。元のプログラムは配布物に含めていません。
- 犬・猫・野ウサギ・キツネの連続面は Art/quadrupeds.py の自作距離場を等値面化し、近距離と遠距離向けに簡略化。その他の立体、葉の切り抜き、天候、環境音（川・風・雨・波）はコード生成。野鳥 5 種の鳴き声は CC0 / CC BY の実録音を使用。
- [ETOPO 2022](https://www.ncei.noaa.gov/products/etopo-global-relief-model) NOAA National Centers for Environmental Information, 2022. ETOPO 2022 15 Arc-Second Global Relief Model, NOAA NCEI, [doi:10.25921/fd45-gt74](https://doi.org/10.25921/fd45-gt74)。60秒角版の氷面を2分角に再標本化し、符号付き平方根を8ビット量子化。全球表示とオフライン代替用。
- 広島湾・函館湾の派生標高は [Copernicus DEM GLO-30](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM)。produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved. 樹木や建築物を含む DSM を縮小・丸めて使用。
- © ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium. [WorldCover v200 2021](https://esa-worldcover.org/en/data-access)、[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)。水域クラス80を二値化し2地点を抽出。
- 任意地点の追加地形は [Mapzen Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) 。[必須の地域別クレジット](Research/Terrain-attribution.md)。データ配信元への接続は地点の選択時のみ。
- [TerraClimate v1.1](https://www.climatologylab.org/terraclimate.html) Abatzoglou et al. (2018), Scientific Data, [doi:10.1038/sdata.2017.191](https://doi.org/10.1038/sdata.2017.191)。1991–2020年の各年から月平均を再計算。任意地点で取得できた場合は2019年の単年値。
- [GBIF](https://www.gbif.org/)、[OBIS](https://obis.org/) の CC0 の出現記録と [Catalogue of Life 2026-12 Base](https://doi.org/10.48580/dgzzv) の受容学名およびIDのみを集計。出現地点・写真・原資料の文章は含めない。地域と方法は Research 内に記録。
- Poly Haven [Mossy Rock](https://polyhaven.com/a/mossy_rock)、[Bark Brown 02](https://polyhaven.com/a/bark_brown_02)、[Weathered Brown Planks](https://polyhaven.com/a/weathered_brown_planks) の 1K diffuse・OpenGL normal・ARM。[CC0](https://polyhaven.com/license)。

### 近景用の表情

[MakeHuman 公式パック一覧](https://static.makehumancommunity.org/assets/assetpacks.html) の各 CC0 区分から、以下のみを頭部用に加工。配布ファイルにはパック本体、写真原版、外部コードを含めない。

- Mika Suominen の [Faceunits 01](https://static.makehumancommunity.org/assets/assetpacks/faceunits01.html) と [Visemes 02](https://static.makehumancommunity.org/assets/assetpacks/visemes02.html) は目、眉、頬、口元、母音の一部を既存頭部に適用し、位置・法線の差分を再計算して量子化。
- Mindfront の [Eyebrows 01](https://static.makehumancommunity.org/assets/assetpacks/eyebrows01.html) と [Eyelashes 01](https://static.makehumancommunity.org/assets/assetpacks/eyelashes01.html) の各 mindfront_*_01。個別の mhclo にも CC0 の表記あり。三頂点の対応から毛の位置を再構成し、独立した毛束を間引いた。
- Toigo の [Skins 01](https://static.makehumancommunity.org/assets/assetpacks/skins01.html) および [Skins 02](https://static.makehumancommunity.org/assets/assetpacks/skins02.html) の各 CC0 アーカイブ内の light skin female bronze、light skin male bronze。頭部の UV に対応する色だけを抽出し、額の中央値で正規化して自作の頂点色と合成。

## 住民の仕事着

[広島県の中世衣装資料](https://www.pref.hiroshima.lg.jp/uploaded/attachment/492128.pdf) の筒袖・括袴と、[岩手県立博物館の野良着](https://jmapps.ne.jp/iwtkhk/det.html?data_id=12729) の布と袖の構成を形状設計の参考にしました。地域や時代を正確に復元した衣装ではありません。資料画像や型紙の複製はありません。襟、帯、袖口、膝・肘の屈曲時の折れ、布地の反射を自作の頂点とシェーダーで表現します。布の物理シミュレーションは行わず、体型や強い動作によっては腕・掌と袖が干渉します。

## 住民の端末内会話

[モデルの出典](Assets/Residents.txt)と[Apache 2.0 全文](Assets/Apache-2.0.txt)を同梱。テキスト用 GGUF 本体は初回取得後にアプリ外で保持します。Google の公式 QAT 版と Qwen3-VL 8B（Ollama qwen3-vl:8b 配布のテキスト用 Q4_K_M）のうち選択中の一つを取得します。後者は [配布時のマニフェスト](Research/Residents/qwen3-vl-8b-manifest.json) の model 層と同一の SHA-256 を使用し、[対応する license 層](Assets/Qwen-registry-license.txt) も同梱します。[llama.cpp b13171](https://github.com/ggml-org/llama.cpp/releases/tag/b13171) は MIT。公式 macOS arm64 アーカイブの共有ライブラリを署名し、元の LICENSE を Resources/llama-license.txt に収録します。アーカイブとヘッダーは [ビルド手順](Bridge/Inference/build) で SHA-256 を照合します。

## 地球儀の両湾の周辺

広島湾・函館湾の128 × 96 kmは Copernicus DEM GLO-30 と ESA WorldCover 2021 v200 を平均・集計した表示用データです。出典表記と改変内容は [RegionalNotice.txt](Assets/RegionalNotice.txt) に、取得・変換・照合用スクリプトと原データのチェックサムは [Research/Bays](Research/Bays) に収録しました。投影の近似、水面率の推定、森林・農地・市街の簡略化を含みます。現地の地下や港、建築物の実測には使っていません。
- スギは里山用に生成した枝先の曲面と透過マスクです。[参考資料と生成手順](Research/Sugi/Shoots.md) に着想を得た林業資料を記載しています。実在の個体のスキャンや分布を表すものではありません。

空は里山用に計算した散乱光の[光量表と再生成手順](Research/Daylight/Atmosphere.md)を使用します。地上近くと海面の反射に適用し、夜と天候はゲームの簡易合成です。

### 地域の鳥

Joseph Tobias et al. (2022), [AVONET v7](https://doi.org/10.6084/m9.figshare.16586228.v7) [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)。種の抽出、推定値の除外、列名の変更、日本鳥学会の和名と独立した全長・翼開長資料の追加を行った。個々の出典は [BirdForm](Assets/BirdForm.json)、詳細と再生成は [Research/Birds](Research/Birds/README.md)。スズメ・メジロ・ハクセキレイ・カワセミ・ツバメの 5 種の鳴き声（`Assets/Audio/*.m4a`）は iNaturalist の研究グレード実録音（CC0 1.0 / CC BY 4.0）からトリミング・48 kHz モノラル変換・音量調整して収録。各録音の録音者・ID・出典 URL・ライセンス・加工内容の詳細は本体とセーバーに同梱の [BirdCredits.txt](Assets/BirdCredits.txt) に記載。

## 紹介映像（MIT ライセンス対象外）

- `Art/Film/Satoyama.mp4` は里山の紹介用プロモーション映像（ゲームの環境音に ElevenLabs で制作したピアノ・川音・鳥の声の音声を重ねて編集したもの）であり、**All Rights Reserved** です。リポジトリのコードに適用される [MIT License](LICENSE) の対象外であり、映像・音声の再配布や二次利用は許諾されていません。
- 上記に記載した各第三者のデータセット・テクスチャ・3D 素材・音源・モデル・ライブラリは、それぞれ記載の原ライセンスに従います。
