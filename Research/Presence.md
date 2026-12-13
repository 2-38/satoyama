# 返事まで話せる相手を選ぶ

## 仕組み

通常速で18刻み、4倍で72刻み先までの滞在見込みを評価します。目安は実時間1.8秒で、実機のモデル応答を踏まえたゲーム用設定です。現時点の速度と目的地から次の行き先変更まで直進すると仮定します。次の行動予定や6時間ごとの切り替わりが近いときは確信度を下げます。道を外れそうな二人、対岸へ向かう人、互いの距離が広がりそうな人への加点を抑えます。

散歩では過去の交流、家族関係、社交性、配達では空腹や渇き、距離も引き続き考慮します。返事まで人を足止めしません。危険発生時は処理中の会話を停止します。実際の発話と行動を記録する前に、時刻、双方の居場所、在庫、天気、予定、発言と行動の一致を再確認します。同じ依頼で同じ二人の直近の辞退がある場合、600刻み未満は再依頼を控えます。

## 同じ場面の比較

`./test.sh --presence` は種13、81、37、31、72、71をそれぞれ9600刻み進めます。2実秒ごとの同じ時点を旧方式と新方式で評価し、1.8秒後の実際の世界で相談可能かを再判定します。候補選定は現在の値を読むだけです。比較中に推論や約束の追加を行わないため、両方式は同じ世界の経過を見ます。

|速度|方式|候補|再検証を通過|異なる住民|最多の住民の割合|
|---|---|---:|---:|---:|---:|
|通常|旧|1603|1445|119|4.49%|
|通常|新|1603|1514|122|3.90%|
|4倍|旧|390|262|112|4.23%|
|4倍|新|390|302|112|2.95%|

人数は種と住民IDの組で区別。割合の分母は候補数の2倍です。判定の有効性を比較した数で、会話の承諾率や実際に散歩できた割合を示すものではありません。曲がり角や通行待ち、その後の天候は予測していません。

## 実モデルの確認

`--benchmark --first-four` は起動時から4倍速で進める試験です。`--report restart-talk` は各種の最初の候補が現れた時点で保存し、通常速と4倍でそれぞれ同じ保存を読み、各13秒進めます。読み込みとモデルの準備を含むため、最初に推論する時刻は一致しません。新しい試験ディレクトリの TrialWeights に検証済みの選択モデルを用意して実行します。会話切と過去再生で推論が始まらず、再生後の記録、ディスクから読んだ世界と再計算した世界が一致することも検査します。

試験ログの candidate は候補選定、result は返答と再検証の結果です。agree はモデルが承諾、declined は辞退、silent は声をかけず見送り。記録されるのは recorded の場合だけです。helper-left と requester-left はそれぞれ返答側と依頼側の資格喪失を示し、移動のほか渡船や外出、避難などを含みます。rain は雨、expired は160刻みを超えたものです。

M4 Max で既取得の E4B と通信禁止の試験プロセスを使った比較では、通常速は前後とも候補3、記録3。4倍は候補6から5、記録は前後とも0でした。4倍では各方式で3件の返答があり、各1件が雨、各2件が居場所の変化で失効しました。残りは13秒の試験終了時点で返答待ちでした。実際の記録数が増えた証拠はありません。6シードの同一時点で有効な組が増え、選ばれる人の偏りが小さくなったことから、選定時の加点だけを採用しました。

## ゲーム内の経過を合わせた追試

`--report matched-talk` は上記3種でそれぞれ320刻み、通常速と4倍で同じ経過時間まで新規候補を募ります。終了時に推論中なら時計を止めず、その返答を処理してから検証します。通常速では3件中3件、4倍では3件中0件を記録しました。4倍では相手の移動2件、雨1件で失効しました。いずれも結果の残らない打ち切りは0件です。

`--projected --report matched-talk` は試験時の4倍速だけで、二人の現在の予定と速度を複製し、次の意思決定まで最大56刻み歩かせる比較です。将来の天候・乱数・在庫を参照しません。予測で除外した候補は0件、記録件数は0件のままでした。現時点の行き先だけでは予測できない移動もあるため、この追加の除外判定は通常プレイに採用していません。

## A short roadside glance

A discarded experiment capped walking speed at 0.22 m/s while waiting for
inference, only away from the bridge and on the same clear roadside.
Paired tests sampled seeds 1–40 every 80 ticks through tick 2399. At 18
ticks latency this activated on 18/456 candidates, involving 33 of 282
distinct (seed, person) speakers. Eligibility never improved. At 72 ticks
it activated on 17/456, involving 32 of 279 speakers. One case changed
(seed 26 tick 1040) because slowing down delayed meeting a need. The
bridge exit count in these windows was 11 in both arms, and person-ticks
within 55 cm of another pedestrian went from 40 to 38. These sparse
exposures do not establish a traffic benefit. At restart on 13/81/37 and
31/72/71 the experimental build applied 6/6 at 1× and 0/6 at 4×. Four
expired in rain and two after a participant left. No new movement rule,
replay event, speed cap or agreement was retained from that experiment.

The shipped gesture is visual feedback for a pending inference. Only after
the initiator chooses to ask, the pair can briefly glance at one another
if already on the same side away from the bridge with room for pedestrians.
No pause, routing change or simulated time prediction. This transient cue
is absent from timeline playback and reload. Accepted conversation and
outcomes continue to use the existing records. Run `./test.sh --glance`.
In an isolated trial directory with the verified trial weight, use
`--report matched-talk --fast-only` (also `--additional`) to compare
restart opportunities. Use `--benchmark --days 13` (or 81, 37) for a
fresh world at 4× with normal rendering, model preparation and two
simulation days, followed by replay from origin without checkpoints.
Wall-clock model latency affects the first candidate. Fixed-seed samples
are not guaranteed to involve the same event.
