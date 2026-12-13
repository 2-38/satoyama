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

## 雨雲と食事の時間

雨が近づいてお腹がすいた人がいるとき、住民は散歩の誘いよりも食事の相談を優先することがあります。水が欲しいときも同じです。空腹か渇きが50％以上で、しばらく近くにいそうな相手がいる場合に限ります。昼食や夕食を頼む台詞については、頼んだときと返事が届いたときの両方で、すぐに届けても時間帯に合うかを確かめます。

手がかりは水循環の計算で求めた雲の水量と直近の蒸発量です。このまま蒸発が続くと、雨が降り始める水量にいつ達するかを見積もります。雨が近いと判断する目安は、通常速で1.8秒以内、4倍速で等速換算の4秒以内です。実際の凝結量とは違うため、予想は外れることがあります。天候や乱数を先に進める処理はありません。

4倍速では相談相手を探す間隔を実時間で2秒から1秒に短縮しました。二人が承諾しても、返事が届く前に雨が降ったり相手が遠ざかったりすると、相談は成立しません。移動や雨、欲求の解消で相談の必要がなくなると、通常は8秒後に始める次の探索を一度だけ2秒後に早めます。元の8秒が過ぎるまで、同じ二人を同じ用件で選び直すことはありません。辞退や声を掛けない判断も尊重します。

### 同じ時点での比較

`./test.sh --weather-talk` で48の村（シード201〜248）を2日ずつ進め、10刻みごとに候補を比較します。両方式とも同じ世界の同じ時点で相手と用件を選び、指定の時間がたった後で相談が可能かを調べました。通常速は18刻み、4倍速は72刻み先まで相手が近くにいそうかを見積もります。4倍速で実際の返事がもっと早い場合と遅い場合も調べました。

|速度|仮定した待ち時間|候補数|以前の優先順で有効|変更後に有効|うち散歩の誘い（前→後）|
|---|---:|---:|---:|---:|---:|
|等速|1.8秒|11,365|10,481|10,555|2,096 → 2,039|
|4倍|1.2秒|11,221|8,847|9,061|1,573 → 1,568|
|4倍|1.8秒|11,077|7,551|7,741|1,138 → 1,138|
|4倍|3.0秒|10,885|5,615|5,740|552 → 552|

この試験ではモデルを呼ばず、住民に約束もさせません。同じ二人が続けて候補になるため、各行を独立した試行とはみなせません。等速で散歩の機会が減る点にも注意してください。

### 端末モデルを使った再開試験

M4 Maxで通信を禁じた試験用アプリにGemma 4 E4Bを用意し、`--report matched-talk --fast-only` と、それに `--additional` を加えた試験を行いました。最初の候補が現れた保存から320刻みの間に4倍速で相談を始め、返事を待ってから記録を照合しました。

6つの村のうち、変更前（`92698ca`）は1つ、変更後は4つの村で相談が記録されました。候補数も6件から10件に増えています。どちらも全件の返事を確認し、再生後の世界が元の保存内容と一致しました。起動時の照合や推論にかかる時間、台詞、相談を始める時刻は毎回変わります。雨雲の判定だけの効果はこの再開試験からは分かりません。

### 新しい村で2日間続けた結果

前の試験と同じM4 Maxで、新しい村を4倍速で約120秒ずつ動かしました。シードは13、81、37の3種類です。各回の最後に途中の保存を使わず最初から再生すると、6回とも世界が記録と一致しました。

|版|相談の候補|承諾を記録|辞退を記録|受け渡し|散歩完了|本人が受け取り|中止|終了時に進行中|
|---|---:|---:|---:|---:|---:|---:|---:|---:|
|87|16|11|1|8|2|1|0|1|
|88|19|11|2|5|0|2|4|2|

この試験では承諾してから実際に会ったり届けたりした件数は10件から5件に減りました。散歩3件と給水1件が約束の後で中止になりました。候補が増えても、約束を最後まで果たせるとは限りません。開始時刻や選んだ予定が違うため、何が中止の原因かは、この比較だけでは分かりません。
