# 里山のスクリーンセーバー

macOS 27、Apple Silicon 用の [ScreenSaverView](https://developer.apple.com/documentation/screensaver/screensaverview) モジュールです。アプリを終了していても動作します。Xcode の SDK と swiftc で次のように作れます。

```sh
bash Saver/build
bash Saver/install
```

インストールは任意です。現在のユーザーの `~/Library/Screen Savers/Satoyama.saver` に同名の項目がなければ配置します。アドホック署名で、公証や配布用の署名はありません。[Apple の設定手順](https://support.apple.com/ja-jp/guide/mac-help/mchl4b68853d/27/mac/27) に従い、システム設定の壁紙からスクリーンセーバーを開き、Satoyama または里山を選んでプレビューします。設定側で未対応または許可されない場合はセキュリティ設定を緩めず、下記のテストホストで確認できます。使用をやめる場合は別のスクリーンセーバーに切り替え、Finder の「フォルダへ移動」から `~/Library/Screen Savers` を開いて Satoyama.saver だけをゴミ箱へ移動してください。画面ロックや解除手順は変更しません。

通常は内蔵の山里で始まります。本編の操作メニューで「この景色をスクリーンセーバーに渡す」を選ぶと、専用の設定領域に時刻、種、時代、天候、区画、地形区分、住民の位置だけを記録します。名前、相談、履歴、自由入力、世界IDや保存先は含みません。本編の同メニューで初期の景色に戻せます。システムのホストから設定領域が見えない場合は内蔵の景色を使用します。地球儀の任意地形は代表海岸に近似し、家族や動物の個体は再生成します。本人が暮らしている保存データを再開する機能ではありません。

表示中は手元のコピーのみで時間を進め、方策モデルを使わず簡略行動に切り替えます。通信・音・通知・ゲームの保存処理・操作用ソケットは組み込みません。描画は通常最大1920×1080で20Hz、プレビューは最大640×360で10Hz。表示面ごとにMetal資源を持ち、停止時は最後の描画を待って解放します。

## 専用ホスト

```sh
bash Saver/host
mkdir -p Captures/saver-test
cd Captures/saver-test
../../.build/Viewer.app/Contents/MacOS/Viewer "$PWD/../../Satoyama.saver"
```

空の試験用ディレクトリで実行します。本編とは独立したプロセスがモジュールの principalClass を読み、通常表示とプレビューを同時に開始し、停止と再開を確認します。テスト中は内蔵の山里を使用します。ScreenCaptureKit はこのホスト自身の通常表示ウインドウだけを録画します。システム設定のサムネイル表示、待機時間からの起動、複数の物理モニター、ロック後の解除、実消費電力は未検証です。

### 受け渡しと停止の試験

本体とセーバーの両方で [ScreenSaverDefaults](https://developer.apple.com/documentation/screensaver/screensaverdefaults) のモジュール run.kan.satoyama.scenery、キー view.v1 を使います。解除は右上の操作メニュー「スクリーンセーバーを初期の景色に戻す」です。

本体とモジュールをビルドし `bash Saver/host && bash Saver/test` を実行。毎回固有の試験モジュール名で、本体が書き込み、別プロセスが実際の .saver を起動して表示し、消去後にさらに別のプロセスで内蔵景色を確認します。本番の設定は変更しません。実機で時代2・17人匹から時代0・9人匹へ変わりました。停止ごとに animateOneFrame をさらに30回呼び、時刻が進まず描画資源が再作成されないことを検証。同じビューで再始動を5回繰り返し、各停止直後のホストRSSは出力側307/307/307/307/307 MiB、解除側302/303/303/303/303 MiB。短期の試験で、長時間やシステムホストの挙動は未確認です。
