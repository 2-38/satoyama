# 住民の判断と台詞の比較試験

試験は Mac のプロジェクト直下の `.build/lab` に隔離する。本編の既定モデルや推論の実装を変更しない。モデルの配布物、ユーザーのセーブ、実行ファイルはコミット対象外。

## 条件

* M4 Max 128 GiB。比較用の実行ファイルは [llama.cpp b13171](https://github.com/ggml-org/llama.cpp/releases/tag/b13171) の arm64 macOS 配布物（MIT）。tar.gz の SHA-256 は `2aabc6be47f7287c30c734c6af2118a765b8e1db17bde84af3a34c134561d84b`。各モデルを別プロセスで1本ずつ起動。オフライン、ループバックのみ、実験ごとのランダムなポートと認証キー、Web UI 無効。試験後に停止する。製品の実装方式は未定。
* 対照は実機の Ollama が既に保持する qwen3-vl:8b のテキスト重みだけを読み取り専用で開く。[配布マニフェスト](qwen3-vl-8b-manifest.json)の Q4_K_M テキスト層は 5,028,391,424 バイト。設定には Thinking 系の表記があるが、公式 GGUF との同一性は仮定しない。現行の ChatML と同じ assistant 開始までを渡す。標準テンプレートでの予備試験は reasoning off でも10件とも出力上限までに本文が得られなかった。他の候補は各 GGUF のテンプレート、共通指示と入力文を一つに連結し、思考を無効化。画像の投影器は使わない。
* [Gemma 4 E4B](https://huggingface.co/google/gemma-4-E4B-it-qat-q4_0-gguf) と [12B](https://huggingface.co/google/gemma-4-12B-it-qat-q4_0-gguf) は Google の公式 QAT。[Qwen3.5-9B](https://huggingface.co/Qwen/Qwen3.5-9B) は [Unsloth](https://huggingface.co/unsloth/Qwen3.5-9B-GGUF)、[llm-jp-4-8b-instruct](https://huggingface.co/llm-jp/llm-jp-4-8b-instruct) は [mmnga-o](https://huggingface.co/mmnga-o/llm-jp-4-8b-instruct-gguf) による第三者の Q4_K_M。各モデルカードのライセンス表示は Apache-2.0。取得対象の版、容量とハッシュは candidates.json に固定。
* コンテキスト2048、出力上限110、バッチとマイクロバッチ32、乱数種731、判断の温度0.25、発話0.67。JSON Schema で判断、時刻、台詞を別々に制約。ゲームの表現検査、再試行、断り、行動の実行と履歴照合を共通化。台詞の採用率だけでは自然な日本語や正しい記憶を保証できない。

最初の6件は seed 13、tick 2530 の出会いを分けて、相手の普請中と休憩中で散歩・水・食事を比較。残る4件は初対面、以前も17時に会って散歩した、以前水を届けてもらったという文脈だけを変える3件と、通勤で18時に限る1件。すべて条件を設定した比較。通常プレイで自然発生した履歴とは区別する。声を掛けない判断は無発言とし、全文の採否に含めない。散歩の確認文は別枠でゲームが組み立てる。モデルの判断、採用した依頼と返事、補完、実行と再生の結果を dialogue.json に保存。

## 再現手順

アプリと同じ Xcode・xcodegen 環境で実行します。テスト専用に `--report encounter` で生成した一つの記録をプロジェクトの `Captures/late1/encounter.plist` に置き、そのまま全モデルで共有します。今回使った記録の SHA-256 は `b2648f00699821bba679df4a9f265282527accbd4fc8e2a1a0ccd25ab52b0ce3`。同じ種でも推論時間が変われば記録の時刻と視点は変わります。`current` は元の実機にあるものと同一の重みが読める場合だけ対象になります。新規の4件で約23.1 GB必要です。

```sh
mkdir -p .build/lab
cp Research/Residents/* .build/lab/
cd .build/lab
curl --fail --location --proto '=https' --proto-redir '=https' https://github.com/ggml-org/llama.cpp/releases/download/b13171/llama-b13171-bin-macos-arm64.tar.gz -o llama.tgz
echo '2aabc6be47f7287c30c734c6af2118a765b8e1db17bde84af3a34c134561d84b  llama.tgz' | shasum -a 256 -c - && tar xzf llama.tgz
python3 fetch.py
python3 prepare.py
(cd trial && ./build.sh)
for model in current e4b g12 q35 jp; do
    python3 run.py "$model" round3
    python3 summary.py "round3/$model"
done
```

`prepare.py` は試験用のソースのコピーに限り推論要求と評価条件を差し替えます。`run.py` は取得済みのファイルを再検証し、実行後はサーバーを停止します。キャッシュを含む実行なのでロード時間と推論時間を分けます。負荷は保存された会話開始14刻み後の静止視点、3840×2160で、推論なし3秒・同じ相談の再推論中・終了後3秒を3回。出力は過去に反映しません。提示時刻が得られない場合は描画完了間隔を集計。試験中のプロセスRSSは0.5秒間隔の標本で、Metalを含む全システムの最大使用量ではありません。端末で同時に実行されている作業、モデルファイルの直列取得、メモリキャッシュの影響を完全には排除していません。

### 入力と採点

1. `python3 template.py e4b.gguf g12.gguf q35.gguf jp.gguf` で GGUF に含まれるテンプレート末尾を点検できます。現行の対照には Ollama が参照している同じハッシュのテキスト重みを使います。そのテンプレートは assistant 直後に思考開始タグを置き、思考制御の変数を持ちません。現行アプリと同じく assistant 開始までの ChatML を使います。
2. 予備試験で Gemma E4B は chat/completions の思考無効指定でも上限までに本文が出ない例がありました。比較本試験は全モデルで completion API に JSON Schema を直接渡し、最初の生成トークンから制約します。候補には apply-template で各モデルの書式を適用します。台詞内容には関与しないテンプレートの末尾も記録します。
3. `python3 review.py round3 >review.md` で形式の一致、結果の再生、全文採用、再試行、時間をまとめます。発話が全文採用されたときは同じ入力事例のモデル出力内に実際に存在したかを照合します。推論した依頼・返信の二者を対象とし、無発言と最終時刻の定型確認を区別します。補完を含む最終文に加えて、発話前の判断、発話の再試行前後、ゲームでの結果が照合できます。
4. 条件ごとに、日本語の助詞・話し手の一致・約束と返事の矛盾・根拠のない記憶・過去の手助けへの言及を確認します。条件試験の散歩で雨が降った場合、正しい中止を不成立の誤りに含めません。普請中の配達は、本人の辞退とゲームの強制的な拒否を分けて読みます。現代の都市、長時間の会話、話し方の主観評価へこの小標本の率を一般化できません。

### 自由発話の対照

元の同世帯の二人に「初対面」と加えた7件目は、関係が家族のままで前提が衝突します。この1件は形式・計算量と全10件の動作試験には残し、初対面の意味を採点する際には除きます。独立試験は関係の文脈から作り、モデルが使うべき例文を与えません。役割8件は試験用 `residents-roles.json` の system、cases[].case、text、schema から毎回1件ずつ。別に同じ12条件を乱数種731と982で比較し、初対面、再会、お礼と世話の方向、控えめと気さくな人、先約、別時刻、物資の依頼と返答を調べます。判断を変える効果は測らず、設定された状況を自由に言語化できるかの切り分けです。

```sh
for model in current e4b g12 q35 jp; do
    python3 run.py "$model" free1 --free
done
python3 blind.py free1 private-results review-blind
```

`panel.json` が独立8件、`extra.json` が追加分です。速度から候補が分かりにくいように、秒数は別のファイルに出します。設問ごとに独立にラベルを無作為化します。private-results に置いた対応表と速度は採点完了まで伏せます。

[llm-jp の配布元](https://huggingface.co/llm-jp/llm-jp-4-8b-instruct) は Harmony 形式を指定しています。この GGUF ではテンプレートの終端が assistant の直後なので、試験時に限りその直後に最終発言チャンネルの開始記号を補ってから文法を適用します。元ファイルは変更せず、テンプレート本体もリポジトリには含めません。

`python3 metrics.py round3` は描画完了系列の3試行の中央値を取ります。秒数の列は静止画試験の時間でなく、10場面の適用に成功した会話の判断と台詞が出そろうまでの秒数です。無発言でも意思決定時間はかかるため、発言ありに限った値も並べます。

品質優先で上限を比べる追加試験にのみ [Google Gemma 4 26B-A4B IT QAT](https://huggingface.co/google/gemma-4-26B-A4B-it-qat-q4_0-gguf) を使います。テキスト重み14.44 GBを別途 `python3 fetch.py g26` で取得し、上のコマンドでモデルを g26 に指定します。合計は約37.56 GBで、通常のビルドには一切含めません。候補のファイル名は試験領域内の e4b.gguf、g12.gguf、q35.gguf、jp.gguf、g26.gguf。現行の比較対象は既存ファイルの読み取りのみで、この領域には複製していません。

8件の役割試験に限り別実装の Apple SystemLanguageModel.default も比較可能です。協力者の AFMFixed.swift が同じ8件を @Generable、greedy、上限110トークンで生成しました。動作条件が異なり、Apple Intelligence 無効時の代替や4K統合試験の対象にはしていません。出力配列 case, line, seconds を blind.py の第4引数に渡すと、候補ごとの JSON の書式からモデルが識別できないように line を解析して並べます。表記の変換、空白の除去、文章の修正はせず、欠落時は null で残します。

比較時点のツールは旧版の通信層だけを試験用に置換します。再現には `git worktree add --detach ../satoyama-bench 7c82845a205ea1b42546380e0ffb65e6b1730535` で比較時点のソースを取り出して使ってください。製品では比較用のサーバーを使用しません。

### 本編の検証

`./test.sh --speech Tests/Fixtures/resident-dev.json` と `.build/test --speech Tests/Fixtures/held-new.json` は端末モデルを呼ばず、発言の役割、品物、合意、時刻の整合を検査します。前者の初回は62/66、未提示の後者は初回25/33。12件とも有効な口語を棄却しました。漢数字や主語・品物の省略、時間表現と辞退の言い換えへの対応後は66/66と33/33です。調整に用いたため最終値は回帰確認です。自由文のすべての矛盾は検出できません。

ビルド済み本体を作業用の空フォルダから `--benchmark --resident --fetch-resident` で起動すると、そのフォルダの TrialWeights だけを使って自動取得・相談・録画・保存再生を試せます。以後の試験は取得フラグを外します。再試験時は空フォルダに TrialWeights のみ移します。Qwen を試す場合だけ `--qwen` も指定します。`--report choices` では seed13 の同じ二人について欲求・予定を変えて検査し、両モデルとも各6条件で全文12、時刻の確認をゲームが2件追加しました。`--report recall` は同じ2人の前日の記録を3通りに差し替え、受領・配達・中止に対して誤った発言を直接渡した場合の拒否、相談時点の在庫不変、再生一致を確認します。フレーズは確率的で実行ごとに異なります。

異常時の検証には、書込み可能な空の試験フォルダから `sandbox-exec -p '(version 1)(allow default)(deny network*)' /絶対パス/Satoyama.app/Contents/MacOS/Satoyama --fetch-resident --report resident-failures` を実行します。通信を禁止するのは試験プロセスのみです。会話を切った空の状態、通信不能、1バイトの短いファイル、正しい長さで中身が異なる疎ファイル、空き容量検査に0バイトを渡した状態を区別します。モデルなしの各ケースで100刻みずつ本編が進行し、選択モデルの削除後にも別モデルを模したファイルと別保存が残ることを検査します。実使用のディスクは満杯にしません。
