# 起動中の箱庭と遊ぶ

「里山」→「設定…」の「住民の会話」は村の住民同士が端末内で相談する機能です。外部のプレイヤーには、同じ設定窓の「外部AI」の「操作権限」を使います。まず「観察のみ」で内容を確認し、水や食料を置きたいときは「観察と世話」を選びます。「全操作」は天候、追跡、時間、解体と隕石まで許します。設定で「切」にするか、画面左上の停止ボタンまたは「世界」→「外部AI連携を停止」で停止できます。起動時と世界切替時は切です。試験用起動では別のソケットを開きます。

同じ macOS ユーザーのプロセスを信頼する仕組みです。有効な間は同じユーザーの他のプログラムも接続できます。職場や他人のアカウントと共有する環境では許可範囲に注意してください。通信は所有者専用ディレクトリの Unix ソケット。TCP、常駐サービス、任意のシェルやファイル操作はありません。接続先のAIサービスが外部モデルなら、読む情報をそこへ渡す可能性があります。下の実機試験はMacのループバックだけを使います。

<a id="feedback"></a>
## フィードバックを送る

不具合や機能の要望は [フィードバック窓口](https://kan.2-38.com/feedback) で受け付けています。里山の CLI とローカル MCP は外部に報告を送りません。送信を依頼されたエージェントは、次の手順で別の公開 MCP を使えます。

1. [エージェント向け手順](https://kan.2-38.com/SKILL.md) を読み、送ってよい範囲を確認します。セーブ、会話の原文、認証情報、個人情報や非公開のパスを除き、再現手順や要望を短くまとめます。
2. 公開 MCP `https://kan.2-38.com/mcp` の `get_feedback_challenge` で送信用のチャレンジを取得し、手順に従って回答を用意します。
3. 同じ公開 MCP の `submit_feedback` に、`project` を `kandotrun/satoyama`、`kind` を不具合なら `bug`、機能要望なら `feature` として送ります。ドキュメントの修正は `docs`、質問は `question` です。

## CLI

```sh
cd /path/to/satoyama
open Satoyama.app
# 設定の「外部AI」の「操作権限」で「観察と世話」を選んだ後
cli="$PWD/Satoyama.app/Contents/Helpers/satoyama"
"$cli" observe '{"section":"people"}'
"$cli" observe '{"section":"conversation"}'
# WORLD と person:0 は上で読んだ world と対象の id に差し替えます
"$cli" water '{"world":"WORLD","request":"water-001","target":"person:0"}'
"$cli" observe '{"section":"people"}'
"$cli" food '{"world":"WORLD","request":"meal-002","x":6.2,"z":0.7}'
```

直近の相談を読むときは、CLI と MCP のどちらでも `observe` に `{"section":"conversation"}` を渡します。「観察のみ」で使えます。相談がなければ `conversation` は `null` です。通常の `all` には台詞を含めません。

`lines` はその時点までに話した台詞です。各行に話者の `actor` と `name`、発言 `text`、発言中かを表す `speaking` を含みます。`origin` の値はモデルが作った文が `model`、ゲームが補った文が `game`、出典が記録されていない文が `unknown` です。声をかけなかった場合は `silent` が `true` になり、`lines` は空です。返事の前に避難が始まった場合は、依頼だけが残ります。

`startTick` は話し始めた時点です。記録がある場合だけ返します。`day` は相談を始めた日、`status` は観察した時点の様子です。画面で過去を再生中なら、指定した時点までの発言が読めます。`replay` が `true` の間は世話を含む操作ができません。

観察結果は JSON です。section は people（人・犬猫）、animals（野生）、lots（区画）、events（最近の出来事）、conversation（直近の相談）、all（既定、台詞を除く）。人の名前や画面の表示番号とは別に id を返します。座標は箱庭中央基準で x と z がメートル。操作範囲は両軸の絶対値31未満、隕石は30未満。food と water は target または座標の片方だけを指定します。target は配置時点の位置です。水は備蓄を17増やし、給水地点が180 tick 残ります。配置だけで特定の誰かが飲む保証はありません。

drinks で request と actor を照合します。selectedGift は給水を選び、指定の器で渇きが減った記録です。新しい給水では通行や他の個体を見て場所を選ぶので、返却された x と z が実際の器の位置です。器は1枠です。犬猫は鼻先、人は手元の位置を近似し、縁で停止して向きをそろえ、犬猫は7刻み、人は17刻みの姿勢を取ってから記録します。旧版の給水を再生するときだけ、当時の2.4m以内の判定を再現します。nearbyOnly は近所で飲んだ記録で、その水を選んだ証拠にはできません。before は最初の一口の直前、after は直近の一口の直後の渇き（0〜1）です。個体別にまとめて直近24件を表示。水は共有備蓄で、一口の体積は個別計量していません。

全操作時の follow は target、weather は rain 真偽値、time は speed 0（一時停止）、1、4、16、48、120 のいずれか。demolish と meteor は座標に加え `"confirm":true` が必須。破壊の許可を具体的に受けた場合だけ使用します。全ての変更に観察で得た world と新規 request（半角英数字、ハイフン、下線の1〜80文字）が必要です。再試行には同じ request を使います。同一世界では別操作への使い回しも拒否します。過去再生や地下表示中、世界作成中は操作できません。時間倍率と視点は表示設定です。世界に作用する操作は通常の履歴に記録します。既存の保存がディスクに届く前の強制終了には対応しません。

## Codex での例

利用者が自分で選んだ場合に限り、Codex の設定に次を追加できます。ゲームから設定を変更することはありません。AI連携メニューから stdio の起動コマンドもコピーできます。

```toml
[mcp_servers.satoyama]
command = "/path/to/satoyama/Satoyama.app/Contents/Helpers/satoyama"
args = ["mcp"]
```

「observeで喉の渇いた住民を探し、近くに一度だけ水を置いて。数秒後にもう一度観察し、同じ住民がその水を飲んだか、ほかに誰が飲んだかを教えて」と試せます。

[Codex MCP 設定](https://developers.openai.com/codex/mcp)・[MCP versioning](https://modelcontextprotocol.io/specification/latest/basic/versioning)・[Inspector](https://modelcontextprotocol.io/docs/tools/inspector)・[Ollama tool calling](https://docs.ollama.com/capabilities/tool-calling)

## 検証方法

アプリを起動せずに CLI 引数検証と MCP stdio プロトコル（エラーコード・バージョン交渉）だけを確かめる場合は、ビルド後に次を実行します。

```sh
python3 Tests/bridge_cli.py
```

専用ディレクトリでアプリの実行ファイルに `--benchmark --agent-test` を渡します。試験専用の一時世界でのみ全操作を有効にし、通常のストア、システム通知、音声は使いません。別ターミナルでリポジトリから以下を実行します。

```sh
uv run --no-project --with 'mcp>=1.15,<2' python Tests/agent.py "$PWD/Satoyama.app/Contents/Helpers/satoyama"
```

給水試験は両方のコマンドの末尾に `--care` を付けます。アプリのみさらに `--later` で別の開始時刻になります。試験用の観察と世話を許可し、外側のモデルには observe と water だけを公開。世界を停止して選択を待ち、配置後は試験側で選択対象を追跡し1秒後から通常速で動かします。録画は試験ウインドウのみです。

Mac の Python MCP SDK 1.30.0 は initialize で 2025-11-25。2026-07-28 は独自の JSON-RPC クライアントで各リクエストのメタデータを付与し、server/discover、tools/list、tools/call を照合。Inspector 2.19.0 の CLI でも observe を実行。Codex の既存設定は変更していません。

Ollama qwen3-vl:8b の /api/chat は短い上限で空の応答があり、長くしても再現しました。Tests/agent.py の --native-tools がこの経路です。既定の試験は /api/generate の raw モードで、tools/list の schema から生成可能な JSON を制限します。観察まで給水不可、観察後は実在する住民IDからモデルが選択、給水は一度だけ、結果が得られれば報告のみです。モデルは途中で終了も可能です。対象や場所の正解をテストから入力しません。

実機の初回確認では tick 363 の人5人中3人が同率最大の渇き0.498。モデルは佐々木蒼 person:0 を選択。給水 req1、373に蒼が0.506から0、387に石田美緒 person:3 が0.517から再確認時0.046まで飲みました。応答は観察0.94、給水3.80、再観察0.61、報告3.80秒。931で再生一致。570からの再試験では同じ人を選び、両名が飲みましたがモデルは別の飲み手だけを報告しました。1150で再生一致。発話だけで成否を確定せずログを確認してください。CLI・SDK併用の全操作試験では941で再生一致。別世界、再送（異なる操作で同じIDを含む）、範囲外、不明な対象、破壊同意なし、過去再生中、観察権限での給水を拒否しました。

### 対象別の確認

```sh
"$cli" water_result '{"world":"WORLD","request":"water-001","target":"person:0"}'
```

配置時の対象IDを操作履歴に保持します。この読み取りは対象を指定して配置した水のみ。操作時と違うIDを照会した場合は失敗します。target_drank のときだけ本人の飲水が確認できます。others_only は別個体だけ、no_confirmed_drink は確認できた飲水なし。nearbyOnly は推定で、成功に含みません。expired が偽なら今後飲む可能性があります。保持上限で記録が欠け得る場合は partialHistory、本人の証拠も失われ得る場合は history_incomplete になります。

実機で旧IDの住民を配列から外して別人が同じ位置になった場合に拒否。配置直後の未確認、対象不一致をチェック。MCP で 2100-01-01 を指定したときの -32022 に data.requested と data.supported を返し、同じ stdio 接続で対応版に切り替えました。9ツールの確認は tick 922 で再生一致。

--care --dawn は ./test.sh --water で候補を調べた時刻のひとつ、2250 tick です。最初の試行ではモデルが最大値以外の person:9 を選び、飲水未確認と返しました。次に全住民をIDと渇きの千分率に絞って元の並びで渡すと person:3 を選択。0.717で依頼し、最初の一口直前0.732、照会時0.581。モデルの最終文は本人と結果は正しい一方、渇きの単位が混在しました。判断は water_result の0〜1の数値を使ってください。

最新の water_result は確認済みの本人に対し、飲み始めと最新の一口の渇きを measuredThirstPercent と measuredSummary に同じ百分率で返します。これはゲームで実測した値です。モデルの発言をこれらの欄に使うことはありません。生の targetDrink.before と after は0〜1で、配置時の渇きとは時刻が異なります。

Macでテスト用の小窓を使う場合はアプリの実行ファイルを専用の空フォルダから `--benchmark --visitor` で起動します。通常プレイとは別の試験世界で、同じユーザーの `satoyama --study mcp` だけが使用するソケットを開きます。観察、世話、追跡、速度のみ。開始は停止状態、給水の際に試験用の小窓のみ10秒録画します。自動終了は10分です。自動起動には登録しません。

--visitor 実機の記録は `Tests/Fixtures/visit1.json`。別端末で488から猫 pet:4 に給水し、489で犬 pet:5 と同時に最初の飲水を記録。499で猫60.1%→16.9%、585と592で0%。テスト起動では自動保存を切っていたため、最終状態そのものを採取できた範囲は観察JSONです。操作と種を再現した世界を別ストアで書き戻して再生し、592で備蓄、10人・匹、野生60匹、36区画、6件の飲水記録を観察値と照合しました。`./test.sh --visitor-replay` がこの試験です。

公式 Python SDK 2.3.0 も `uv run --no-project --with mcp==2.3.0 python Tests/sdk2.py "$PWD/Satoyama.app/Contents/Helpers/satoyama" --live` で確認。実機の同一小窓で SDK 2.3.0 が9ツールを読み tick 24 で観察、SDK 1.30.0 が tick 27 で給水し備蓄38.50→55.50。2026-07-28 の tools/list と server/discover は [キャッシュ指定](https://py.sdk.modelcontextprotocol.io/client/caching/) を private、0ms とします。


## 器での接触の試験

`./test.sh --rim` は、既存の小窓で実行した操作をtick488から旧方式で再生してtick592で照合します。同じ初期状態で新方式の対象を猫、犬、人に変え、それぞれ途中保存、再生、避難中の誤検知、1枠の排他、接触距離を検査します。通常速1刻みは実時間0.1秒、ゲーム内0.6分。以下の値はゲーム内の渇きで、実際に飲んだ量を示す単位ではありません。

|対象|初回の飲水tick|最初の一口の直前から最終値|ほかの個体の中心と器の最小距離|
|---|---:|---:|---:|
|猫 pet:4|500|61.0% → 0%|0.420m|
|犬 pet:5|499|23.9% → 0%|0.460m|
|住民 person:2|506|61.5% → 0%|0.460m|

各対象の160刻みの別試行です。誰かが飲んだ後に別の個体も利用できます。野生動物の生態モデルと水への接近は別計算で、この個体別の飲水記録は住民・犬・猫だけです。下げた頭と水面の接触や手の位置は幾何的な近似です。新しい対象を決める実モデルの試験と区別するため、映像再現用の `--benchmark --rim`、接写の `--close`、犬の `--dog`、住民の `--person` では固定した対象をゲームのリクエスト処理へ渡します。
