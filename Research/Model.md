# 里山の世界モデルと資料

## 地表と水

[秋吉台の水文観測](https://www.jstage.jst.go.jp/article/jagh1987/34/3/34_183/_pdf)と[乾燥地域のシフ洞窟の滴下計測](https://hydrometeorology-lab.huji.ac.il/publications/integrated-cave-drip-monitoring-epikarst-recharge-estimation-dry)から、先行降雨による蓄えと応答時間の違いを採用した。数値は箱庭内の比較用で、現地固有の透水係数や閾値は当てはめていない。Reservoir は通常速の1秒ごとに表土・割れ目・浸透を更新する。土壌貯留4を超えた量の27%を速い経路、残りの0.6%を遅い経路に送り、それぞれ毎秒22%、1.2%を排出する。表示用の濡れ前線は指数平滑化の3層。滴下の観測基準は流量0.02超。

初期貯留0と3.95に同量の雨8.7を30秒間に分けて与えると、最初の滴下まで通常速で16秒と2秒だった。これは実地の日数を表さない。150秒時点の収支誤差の絶対値はどちらも4×10⁻¹⁵未満。[仙台管区気象台の雲の教材](https://www.data.jma.go.jp/sendai/knowledge/kyouiku/yoho/a_kumo_ws.pdf)の上昇・冷却・凝結を参考にした Atmosphere では、気温・日射・風・蒸発散を簡略化し、海起源の水を混合比で追う。3万回の収支試験には強制降雨40秒も含む。外部追加分11.6を別に計上した残差は約−3.6×10⁻¹³。生活用の備蓄と水文学の貯留とは単位の違う別勘定。

[USGS 地球の内部](https://pubs.usgs.gov/gip/dynamic/inside.html)に沿い、岩盤下の地殻とマントル、液体の外核、固体の内核を深度で区別する。洞窟自体は創作。実深度と表示距離は異なる。[国立天文台の潮汐](https://eco.mtk.nao.ac.jp/koyomi/wiki/C4ACBCAE.html)と[中国運輸局の離島交通](https://wwwtb.mlit.go.jp/chugoku/content/000320173.pdf)を背景に、124.2秒周期と120秒周期の合成潮位、75秒の小舟の往復を作った。旅客は予約席数で、住民を個別に船内へ移す仕組みはない。輸送台帳は往路で食料を最大4、復路で最大7動かす。

[気象庁の地震](https://www.jma.go.jp/jma/kishou/know/svd/text/chapter_2.html)、[津波](https://www.jma.go.jp/jma/kishou/know/jishin/tsunami/generation.html)、[火山災害](https://www.jma.go.jp/jma/kishou/know/kazan/volsaigai/saigai.html)を参考に距離・震源深さ、海底変位と浸水、風向と火口からの流路を分けた。3000刻みごとの発生抽選や震源、被害係数はゲーム独自。地形データ上で災害リスクを推定する用途には使えない。

## 生物相と行動

[東京周辺の都市鳥類](https://www.jstage.jst.go.jp/article/jila/74/5/74_507/_article/-char/en)を参考に、都市化による農地・草地の減少と残る緑地を餌や生息条件に使う。出現記録が少ないことを不在や少数個体と断定しない。広島湾・函館湾の地域指数と、親子関係を持つ野生8群と犬猫は計算粒度が異なる。地域記録は Research 内の JSON と取得スクリプトを参照。

* [本州中部の飼育下ニホンノウサギ](https://www.jstage.jst.go.jp/article/jmammsocjapan/19/2/19_2_83/_article/-char/en)は妊娠43〜45日、1〜4仔、平均1.6。ゲームは44×80刻み、1〜4仔の抽選で期待値約1.55。野生で一定とは仮定できない。[北米の別種の実験](https://pubmed.ncbi.nlm.nih.gov/17755536/)は餌補助と天敵の有無を組み合わせる比較法だけに使用。
* [キツネの食性調査](https://www.jstage.jst.go.jp/article/jvms/87/8/87_25-0199/_pdf)に見られる食性の幅を野生個体すべてに再現できていない。ゲームではノウサギと介入餌への依存が強く、[初回試験](kin-isolation-tests.txt)で天敵あり4シードの両背景とも13万刻み後にウサギが絶滅した。色素の淘汰方向をこの結果から推定することはできない。
* [屋外池でのメダカの繁殖行動](https://www.jstage.jst.go.jp/article/suisan/78/5/78_922/_article/-char/en)、[水田で採食するサギの観察](https://www.jstage.jst.go.jp/article/osj/11/2/11_95/_pdf)から、水辺の小魚の産卵と採食時の距離を意識した。ゲームの小魚はメダカそのものではない。サギの捕獲判定0.79 m、確率24%はゲーム用。カワセミとゴジュウカラは[日本の鳥百科のカワセミ](https://www.suntory.co.jp/eco/birds/encyclopedia/detail/1408.html)と[ゴジュウカラ](https://www.suntory.co.jp/eco/birds/encyclopedia/detail/1522.html)を参照。
* [呉市でのゲンジボタルの夜間活動](https://www.jstage.jst.go.jp/article/kontyu/11/3/11_KJ00005496805/_article/-char/en)と[高知の越冬トンネル](https://www.jstage.jst.go.jp/article/sinh/14/0/14_48/_article/-char/ja/)を参考に、夜行性と、寒冷時のコウモリの退避を表現。種別の越冬温度、幼虫や蛹の形態の再現は未対応。[蝶の訪花観察](https://www.jst.go.jp/cpse/gsc/about/happyou/29_6.pdf#page=72)は花と生息場所を考える参考で、色選好の数値は転用していない。

## 遺伝と試験

形質ごとに親から2コピーのうち1つずつを受け継ぎ、平均で形質を表す。コピーごとに0.9%で±0.12〜0.32の変異を試み、範囲0〜1に制限。外見5座と気質3座を分離する。本人の体験で変わる行動パラメーターは相続しない。現実のヒトや動物の遺伝率、性格の予測を目的としない。

川の両岸の蝶では、翅色・斑紋・探索傾向を使い、交配受容を形質間の二乗距離 d に対し exp(−15d) とした。両岸の成熟個体数と雌雄、世代の中央値、同じ岸と対岸との受容率比0.38未満、少なくとも1つの外見差0.14超と探索差0.10超、連続3世代で同方向の差を求める。分岐後は交配を遮断する架空のルール。単離の期間を現実の進化時間に換算しない。初版で隔離8例中2例、交流継続と8100刻み目の再交流でそれぞれ8例中0例。比較条件と無変化例は [隔離試験](isolation.txt) に記録。

## 学習

リポジトリ直下で NumPy を使用し `python3 Training/train.py` を実行する。簡略化した行動と生産のシミュレーターが発生させる軌跡から12入力・5行動の期待報酬を回帰し、Assets/policy.json に書く。報酬は資源不足、復旧、経験、雨や危険などの結果から算出する。未使用シードで一様選択と比べた結果は [results.txt](../Training/results.txt)。実アプリでは確率を気質で調整し、移動と災害回避、成熟、資源などの制約を別途適用する。住民の相談用の任意の言語モデルとは独立している。
