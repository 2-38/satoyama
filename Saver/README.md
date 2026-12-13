# 里山のスクリーンセーバー

macOS 27、Apple Silicon 用の [ScreenSaverView](https://developer.apple.com/documentation/screensaver/screensaverview) モジュールです。アプリを終了していても動作します。Xcode の SDK と swiftc で次のように作れます。

```sh
bash Saver/build
bash Saver/install
```

インストールは任意です。現在のユーザーの `~/Library/Screen Savers/Satoyama.saver` に同名の項目がなければ配置します。アドホック署名で、公証や配布用の署名はありません。[Apple の設定手順](https://support.apple.com/ja-jp/guide/mac-help/mchl4b68853d/27/mac/27) に従い、システム設定の壁紙からスクリーンセーバーを開き、Satoyama または里山を選んでプレビューします。設定側で未対応または許可されない場合はセキュリティ設定を緩めず、下記のテストホストで確認できます。使用をやめる場合は別のスクリーンセーバーに切り替え、Finder の「フォルダへ移動」から `~/Library/Screen Savers` を開いて Satoyama.saver だけをゴミ箱へ移動してください。画面ロックや解除手順は変更しません。

通常プレイでは起動・世界の変更・保存・終了時とプレイ中に、現在の景色を自動反映します。試験用の世界や過去再生中の変更は対象外です。操作メニューの「自動反映を止めて内蔵の景色に戻す」で記録を消し、次の起動後も停止します。「スクリーンセーバーに自動反映」で再開できます。時刻、種、時代、天候、区画、地形の高さ、被害・贈り物、住民と動物の位置や外観を記録します。氏名、発言、自由入力、世界ID、保存先をコピーしません。設定が見えない場合は内蔵の山里を表示します。

保存先は [ScreenSaverDefaults](https://developer.apple.com/documentation/screensaver/screensaverdefaults) のモジュール run.kan.satoyama.scenery、キー view.v1。表示中に本編の保存は開きません。通知、通信、音、AI推論、操作用ソケットは使いません。巡回は12秒ごとに9種類の構図を移り、映像の重ね合わせで遠景と接写を切り替えます。通常は最大1920×1080で20Hz、プレビューは最大640×360で10Hz。OSの「視差効果を減らす」で移動幅を26%にし、切り替えを長めにします。映像信号に掛ける上限係数は0.82から210秒で0.60へ下がります。焼き付きを完全に防げる保証はありません。ディスプレイのスリープやロックは変更しません。

## 専用ホスト

```sh
bash Saver/host
mkdir -p Captures/saver-test
cd Captures/saver-test
../../.build/Viewer.app/Contents/MacOS/Viewer "$PWD/../../Satoyama.saver"
```

空の試験用ディレクトリで実行します。本編とは独立したプロセスがモジュールの principalClass を読み、通常表示とプレビューを同時に開始し、停止と再開を確認します。テスト中は内蔵の山里を使用します。ScreenCaptureKit はこのホスト自身の通常表示ウインドウだけを録画します。システム設定のサムネイル表示、待機時間からの起動、複数の物理モニター、ロック後の解除、実消費電力は未検証です。

### 受け渡しと停止の試験

本体とモジュールをビルドし、空の試験用フォルダを使う下記の処理をリポジトリ直下から実行できます。設定は毎回UUID付きの試験専用領域を使います。

- `bash Saver/host && bash Saver/test` で別プロセスへの受け渡し、解除、同一ビューの再開を確認します。停止後にさらに30回描画を要求し、時刻と描画が止まることを検査します。
- `bash Saver/live` で起動中のホストへ同じ時点の給餌と解体、異なる沿岸地形、都市、解除を順番に反映します。場面を切り替える条件試験です。
- 上の Viewer の末尾に `1 --long` を追加すると別サイズの2つのビューを同時に描画し、主画面のみ約231秒間を等速録画します。`python3 Saver/measure.py /path/to/saver.mp4` で320×180、4Hzでの輝度差を集計できます。ffmpeg と NumPy が必要です。信号値は物理輝度を示しません。
