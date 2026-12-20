# ひとつの村でたどる近現代

Z の「時代と交通」で表示する年は、日本の各地で起きた出来事を村で眺めるための目安。村の季節は世界を作った時の暦で進む。たとえば広島湾の天候や住民の誕生日を明治時代の日付に置き換えることはない。

## いつ何が変わるか

[年代の判定](../Sources/Horizons.swift)には、作った時刻から満何日過ぎたかを使う。表の左はゲームに表示される日数で、開始時が1日目。季節のある、火山以外の村が対象。

[村の成長](../Sources/Seasons.swift)も必要になる。定住し、家の数、人口、農地を順に増やした村が、満258日、人口12人以上、畑2区画以上を満たすと産業の段階に進める。災害の最中や、食料か水の備蓄が4以下のときは段階が上がらない。産業が発達するのが遅れると、当時に利用できるものから始まる。建築の発展には別に人口の条件があり、街の建物が一日で一斉に変わることはない。

|最も早い日|手がかりにした出来事|里山で見られること|
|---:|---|---|
|259|[国土交通省による新橋と横浜の開業記録、1872年](https://www.mlit.go.jp/policy/shingikai/content/002044933.pdf#page=11)|山あい駅に蒸気列車が発着する。|
|273|[京都市交通局の年表、1895年](https://www.city.kyoto.lg.jp/kotsu/page/0000219240.html)|架線を張った線路を電車が走る。|
|299|[昭和館の灯火管制資料](https://search.showakan.go.jp/search/actualmaterial/detail.php?id=10002647)|戦争による旅客列車の運休、夜の窓を覆う暮らし。|
|303|[広島市の電車復旧の記録、1945年](https://www.city.hiroshima.lg.jp/atomicbomb-peace/1036664/1021115/1043808.html)|電車が少しずつ走り始め、窓に明かりが戻る。|
|306|[日本航空の戦後の国内線開設、1951年](https://www.jal.com/ja-jp/about/jal_history/)|プロペラ機の定期便が上空を通過する。|
|312|[日本航空のジェット機導入、1960年](https://www.jal.com/ja-jp/about/jal-history-75th/index60s.html)|四発ジェット機に代わる。|
|314|[JR東海の東海道新幹線の歩み](https://company.jr-central.co.jp/about/business-history/)|1964年の開業を目安に、流線形の高速列車が現れる。|
|323|[NECの社史、1979年のパソコン発売](https://jpn.nec.com/profile/corp/history/pdf/history-120.pdf#page=29)|机を置ける家にブラウン管のパソコンが現れる。|
|329|[1989年のノートパソコン発売の記録](https://dynabook.com/press-release/20260626.html)|厚い液晶のノート型に代わる。|
|337|[警視庁による新宿での運用開始、2002年](https://www.keishicho.metro.tokyo.lg.jp/kurashi/anzen/anshin/gaitocamera.html)|公共の場所に固定カメラが付き、家の薄型PCでも映像を見られる。|
|341|[Appleの国内発売資料、2008年](https://www.apple.com/jp/newsroom/2008/07/10iPhone-3G-on-Sale-Tomorrow/)|充電中のスマホや、家で指を滑らせる姿を観察できる。|
|347|[国土交通省の2015年からの無人航空機に関する記録](https://www.mlit.go.jp/seisakutokatsu/freight/content/001600205.pdf#page=2)|村を巡る四つのローターの機体を、地上からも機上からも追える。|
|356|[双発機の形状と寸法の一例](https://www.aircraft.airbus.com/en/aircraft/a320-family/a320neo)|現代の双発ジェット機。人口が16人以上で条件を満たせば都市の段階へ進む。|
|731|[JR東日本の平泉駅と小淵沢駅](https://www.jreast.co.jp/eco/ecostation/)の太陽光利用を参考にした駅の改修|駅の上屋に太陽光パネルが並ぶ。計器に当たる日差しの強さが出る。|
|1,826|満5年の村を想像した電動の空の便|海辺では駅と浜、内陸では駅と村の上空を往復する。駅の発着場も街頭映像で見られる。|
|3,651|満10年の節目に置いた架空の未来|上空に翼と胴が一体になった機体が登場し、宇宙船から村のある地球を見られる。|

この表で扱う導入例の日付と、各地の家庭への普及時期には幅がある。空港・鉄道の路線や車両、駅名、機器の意匠は里山のために作った。架空の村における技術の登場順を歴史資料に合わせ、短い時間で比較できるように間隔を縮めている。ゲーム内の出来事の影響が続く長さも独自に決めた。

## 暮らし、外からの視線、記録

- [家庭の机](../Sources/HomeComputer.swift)は、寝床や階段の通り道を避けて置く。居住者がいないロビーに私物は置かない。世帯員の在宅と就寝時刻で机上の明かりが変わる。座った人が手にするものには、年齢、時代、人生の目標、本人ごとの時間帯が関わる。紙、本、スマホ、PC は[ひじ、手指、視線と同じ座標系](../Sources/IndoorDevice.swift)で動かす。
- 街頭の映像は、橋の東詰、西の大通り、港ができた海辺では渡し場、空の便の開業後は駅の発着場の[固定位置](../Sources/Lookout.swift)から描く。カメラから壁を外すこと、住民を指定して追うこと、映像を巻き戻して見ることはできない。過去の村の映像もその時点の世界から描き直す。家の[PC画面](../Sources/HouseMonitor.swift)では別の視点で外の世界を描き、液晶面の奥行きに沿って表示する。カメラやマイクへのアクセスはない。
- 戦争を経験する村では、旅客の運休と灯火管制、復旧を取り上げた。18時から翌朝5時までの間に家にいた5歳以上の住民が、それぞれ最初に経験した夜を記憶する。窓を覆ったことを覚えている人だけが、明かりが戻った夜を以前と結び付ける。戦争後に初めて住民の生活を記録し始めた村には、体験をさかのぼって作らない。地図に選んだ都市の戦災規模、被害者、軍事行動を推計する機能はない。
- スクリーンセーバーへ渡す情報は屋外の景観用。誰がどの本を読んだかという行動、家の中の様子、選択したカメラやその映像、個人の思い出を含めない。

## 遠くを走るもの、飛ぶもの

列車の長さと加速度は、箱庭の鉄橋を渡って駅に停止できる範囲に調整した。詳しい形状の根拠は[鉄道と山あい駅](Railway.md)にまとめた。駅に現れる人は路線を利用する旅客と乗務員で、村の人口には入らない。

[航空機](../Sources/Airliners.swift)は、[Martin 202 の図面](https://rosap.ntl.bts.gov/view/dot/70361/dot_70361_DS1.pdf#page=23)や現代機の縦横比、[NASAの操縦翼面の解説](https://www.grc.nasa.gov/WWW/K-12/VirtualAero/BottleRocket/airplane/airplane.html)を参考にした。旋回と通過の間は航跡と機首の向きを連続させた。飛行範囲、機体と地上の縮尺を箱庭に合わせてある。[NASAの研究機構想](https://www.nasa.gov/eap-aircraft-concepts/n3-x/)から着想を得た未来の機体の就航時期は創作である。

ドローンは[NASAの四発式機体の教材](https://www.nasa.gov/wp-content/uploads/2020/05/aam-science-behind-quadcopters-reader-student-guide_0.pdf#page=5)、[小型機の仕様例](https://www.dji.com/air-3s/specs)を参考にした。飛行中の傾きとジンバルの向きを分け、地面を見下ろす視点ではカメラに機体がかぶらないようにした。

[音](../Sources/JourneySound.swift)は、速度、車輪の回転、列車や機体の相対位置、船内外の違いに従って合成する。[鉄道総研のレール放射音の研究](https://www.rtri.or.jp/publish/rtrirep/2010/is5f1i000000g2zx-att/1009_1.pdf#page=1)、[NASAの小型ローターの広帯域騒音の研究](https://ntrs.nasa.gov/api/citations/20220010078/downloads/SUI_BB-VFS2019_Paper-Pettingill.pdf?attachment=true#page=1)、[宇宙船内の送風機の研究](https://www.nasa.gov/general/nasa-quiet-space-fan-research-to-benefit-commercial-space-stations/)を読み、音源を分ける目安にした。実車や特定機種で観測した音圧の値は用いていない。

## 太陽光の屋根から空の便へ

満2年で山あい駅の屋根に太陽光パネルが付く。[屋根の計器](../Sources/ShuttleDeck.swift)は日の長さ、時刻、パネルの向きと雨で変わる。駅の蓄電池や充電口も描いているが、村の電力の需給や航続距離は計算していない。日付はこの村での改修日と開業日を表す。

[空の移動革命に向けたロードマップ](https://www.meti.go.jp/press/2025/03/20260327005/20260327005-a.pdf#page=1)の二地点間輸送や遊覧の構想と、[国土交通省の離着陸場の検討](https://www.mlit.go.jp/koku/content/001902996.pdf#page=1)にある駅などとの乗り継ぎを手掛かりに、満5年の村に空の便を置いた。[NASAの参考機体](https://www.nasa.gov/reference/uam-refs/)では、ローターや翼の配置次第で飛び方や使える飛行場が変わる。里山では乗り場同士が近いため、6つのローターで垂直に上がり、傾いて進む[二人乗りの機体](../Sources/ShuttleBody.swift)を考えた。開業年や形状、寸法、運動の速さはいずれも箱庭に合わせた創作である。

[飛行](../Sources/AirShuttle.swift)は1周144秒。平行移動、上昇、方向転換、下降の各区間で加速度が連続するように補間し、同じ曲線の微分から機体の姿勢を決める。内陸では折り返し地点に降りず、扉は閉じたまま。駅や浜では着地してローターが止まってから扉を開き、閉じた後で回転を始める。扉、羽根、音、乗り場の映像を同じ時計に合わせてあり、時代を戻せば設備も戻る。見学者が客席の位置から景色を見る乗り物で、住民の移動や人口は変わらない。

機内からは、左に海面を基準にした高さ、右にローターの回転が見える。駅の乗り場は海抜約10メートル、浜は約1.5メートル。高さの針は着地する場所によって違う位置で止まる。

### 窓の下の田畑

[周辺の丘](../Sources/Hinterland.swift)には実際の集落の縁や線路の法面をつなぎ、急斜面や砂浜を避けて農地が広がる。農林水産省の[水田の整備基準](https://www.maff.go.jp/j/nousin/noukan/tyotei/kizyun/attach/pdf/hojouseibi_suiden-2.pdf#page=41)で傾斜や地形に沿った区画を調べ、帯の向きと曲率を谷ごとに変えた。樹木を植えた場所と樹冠の大きさをもとに根元を空ける。村に畑が増え、時代が進むと、車窓からも新しい畦が見えてくる。

[関東農政局の棚田の写真](https://www.maff.go.jp/kanto/syo_an/seikatsu/tenji/attach/pdf/260406-6.pdf#page=3)を参考に、春に薄く水を張り、夏に緑が濃くなり、秋に穂が色づいて冬に刈り跡が残るようにした。水田の隣には、年間を通して緑が残る区画もある。ゲームでは月と区画から見た目を決める。村の外の畑は景観用で、村の収穫量や水収支には含めない。地域ごとの作物や作付け時期、積雪の再現は対象外。

[景観の試験](../Sources/LandscapeStudy.swift)では `--report landscape --year --seasons` で、1年が過ぎた同じ村のコピーを使い、カメラと時刻を固定して5月、7月、9月、12月を比較できる。比較用の月は観察中の世界やセーブには反映しない。

## 十年後の船窓

[民間宇宙飛行の記録](https://www.nasa.gov/news-release/axiom-private-astronauts-headed-to-international-space-station/)と[NASAの観測窓](https://www.nasa.gov/international-space-station/cupola/)を調べた。ゲームでは架空の機体に乗って、発射台、分離、船窓、展開した太陽電池パネルと地球を順に眺められる。飛行時計は一時停止や見たい段階への移動に使える。見学で村の時代や乗客の履歴が変わることはない。

[宇宙船の飛行時計](../Sources/SpaceVoyage.swift)では上昇を約50秒に圧縮する。周回開始時に選択した地域が眼下に来るように合わせる。以後は高度約400 km、[JAXAが説明する一周約90分](https://humans-in-space.jaxa.jp/faq/detail/000467.html)、[地球の自転](https://science.nasa.gov/earth/facts/)を目安にして、船から見える陸地と明暗の境界を動かす。大気の縁は[NASAの大気光観測](https://science.nasa.gov/earth/earth-observatory/iconic-views-of-the-atmosphere-146079/)を参考にした。飛行経路や打ち上げの性能、当地の10年後を予測する用途には使えない。

## 初日からの進行を確かめる

[年表](../Sources/HorizonPanel.swift)の「さらに速く」は、1週/秒と同じ最長18分刻みで進む。相談や食事の途中など、細かい刻みが必要なときは本編と同じ箇所で分割する。[計算用のスレッド](../Sources/CalendarRun.swift)には村のコピーを渡す。進みすぎないよう数日分で待ち、描画側が受け取った時点を現在にする。中断、世界の切り替え、保存、名前の変更を含む別の書き込みがあれば、未反映の部分を破棄する。保存、通知、外の景色の共有は引き続き本編で行う。

本編をビルドしてから実行できる。描画には Metal を使い、ゲームのウインドウは開かない。保存中の村を読み込む必要はない。

```sh
APP=Satoyama.app/Contents/MacOS/Satoyama
"$APP" --report horizons --out /tmp/satoyama-chronology
"$APP" --report shuttle --out /tmp/satoyama-shuttle
"$APP" --report decade --express
"$APP" --report field-trip --small --sound --capture --out /tmp/satoyama-journey
```

- `horizons` は日付の直前の端数、早送り中の停止・復帰、同じ刻みでの編集、留守分の扱い、戦時を再生して現在へ戻るところを検査する。
- `shuttle` は満2年と満5年の切り替わり、2経路の動き、着地、扉、公共カメラと客席の切替、見学後の村と共有データを検査する。`--clearance` で追跡カメラの視線と回転翼が駅や建物の三角形を通らないことを調べる。`--north` は函館湾、`--inland` は内陸で試す。`--capture --sound` で移動中の景色と音を記録する。
- `decade` は初日から満10年まで Z で進み、1週/秒と同じ刻みの参照計算と、村・記録・再生キャッシュを含む保存前の状態を照合する。`--express` は「さらに速く」を使う。`--draw` も指定すると進行中の各コマを非表示の画面へ描く。所要時間は環境により変わる。
- `monitor --terminal` は満5年の村で、各カメラの映像を机の画面に投影して元の映像と比べる。駅の発着場を表す点は海辺では4個目、`--inland` では3個目で光る。
- `field-trip` は地球儀と村の操作を一つの村でたどる。撮影中の最初の年は早送りをさらに2倍または3倍に短縮し、2年目以降の長い区間は数日おきの状態を収める。操作の時点を `timeline.tsv` に残す。`--capture` を外すと操作と節目だけを確認する。
