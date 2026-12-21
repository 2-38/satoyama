# 村を見ながら操作する

本編と遊ぶ用で同じ AppKit の操作を使います。保存先やシミュレーション、スクリーンセーバーの操作はこの変更の対象外です。

## よく使う操作

|やりたいこと|入口|キーボード|
|---|---|---|
|広島湾や函館湾を選ぶ|ツールバーの地球儀。数値指定では緯度の欄に `34.3,132.4,60,81` のように貼り付けられる|⌘N → 1 または 2。数値指定は E|
|村の水を調べる|下の時刻 → 水収支 → 日付の行。左に流入、右に使い道が並ぶ|「観察」メニューからも開ける|
|速度を選ぶ|倍率の横の下向き矢印。倍率の右クリックも使える|空白で停止と再開。早送り中は F で等速へ|
|前の景色に戻る|ツールバーの戻る矢印|⌘[、進むときは ⌘]|
|一人の暮らしや村の歴史をたどる|下の「住民」「できごと」「時代」|N、J、Z|
|過去から戻る|下の「現在へ」|T|
|景色だけを眺める|「表示」メニューで操作を隠す|H。上のツールバーだけなら ⌥⌘T|
|通知、会話、セーバー、外部AIを設定する|歯車から開き、上の項目を切り替える|⌘, → 設定内で ⌘1〜⌘4|

## 画面の組み立て

- [Apple のゲーム向け指針](https://developer.apple.com/design/human-interface-guidelines/designing-for-games)と[ツールバーの指針](https://developer.apple.com/design/human-interface-guidelines/toolbars)を参考に、世界の作成や視点の移動はウインドウ上部の `NSToolbar` に置きました。下には時間、観察、世話の操作が並びます。過去を見ている間は時点の移動と現在への復帰を優先します。
- [AppKit の Liquid Glass](https://developer.apple.com/videos/play/wwdc2025/310/)に沿って、ボタンを `NSGlassEffectView.contentView` に載せ、近くの操作を `NSGlassEffectContainerView` にまとめます。Metal の景色をウインドウ上端まで伸ばし、詳細パネルは `contentLayoutRect` に収めます。ボタン同士の隙間と、グループ間で景色が見える部分を区別してクリックを判定します。
- [マテリアル](https://developer.apple.com/design/human-interface-guidelines/materials)と[アクセシビリティ](https://developer.apple.com/design/human-interface-guidelines/accessibility)を参考に、透明度を下げる場合はシステムの背景色で覆い、コントラストを上げる場合は輪郭と補足文字を強めます。視差軽減時は操作面の動きを抑えます。選択中の項目には、色に加えてマークや文字を使います。
- [設定の指針](https://developer.apple.com/design/human-interface-guidelines/settings)を参考に、設定の切り替えには専用ウインドウのツールバーを使います。開いたページとダウンロード中の状態を保ち、進捗だけを更新できます。

## ウインドウを表示しない確認

macOS 27 の開発環境でリポジトリのルートから実行します。以下は検査用の世界で実行します。設定の検査には新しい空の出力先を使います。

```sh
set -eu
./build.sh
bin="$PWD/Satoyama.app/Contents/MacOS/Satoyama"
out=$(mktemp -d)
mkdir "$out/settings"
"$bin" --report interface --light --out "$out/light"
"$bin" --report interface --out "$out/dark"
SATOYAMA_SETTINGS_REPORT="$out/settings" "$bin" --report settings-layout
printf '%s\n' "$out"
```

`interface` は地球儀、時刻、倍率、過去再生、住民、年表などの配置、クリック先、数値指定と日本語変換中の切り替えを検査します。ツールバーには画面に出さないウインドウを使います。地球儀から村に戻った直後、地点情報があった場所が透明に戻り、村のボタンをクリックできることも確認します。設定と動画の書き出し画面は `settings-layout` で検査します。保存ダイアログは表示しません。

通常時はガラスの種類、階層、操作への反応を検査します。PNG では背景の合成を行う WindowServer を使えないため、操作部分を「透明度を下げる」相当で記録します。実際の屈折や反射、物理入力、VoiceOver の読み上げ音声はこの画像からは判定できません。

画面にウインドウを開いて自分のアプリを収録する既存の `--benchmark --glass` は、これらの非表示検査とは別の手動確認です。使う場合は専用の空の作業ディレクトリで実行します。OS 合成の記録は `*-window.png` と `panels.mp4`、表示キャッシュは `*-cache.png` です。
