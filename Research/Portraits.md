# 住民の顔を同じ視点で比べる

実機の専用ディレクトリで Satoyama.app/Contents/MacOS/Satoyama --report portraits を実行。seed 81 の tick 12090 で子16と親4・2を同じ光で撮り、さらに両端の形質を与えて正面と斜めを点検する。検査用の配置はプレイの保存先から独立。会話は seed 13 の tick 2543 の記録から turns で再生。

第4段階では、眼球を一枚の曲面とし、屈折した視線で虹彩を引く。光源と環境による反射、眼瞼下の減光、顔の位置に応じた粗さと間接光、髪の方向と生え際の密度を変更した。参考は [Epic の目と肌](https://dev.epicgames.com/documentation/en-us/unreal-engine/digital-humans?application_version=4.27)、[ETH の眼の測定](https://cgl.ethz.ch/publications/papers/paperPas14a.php)、[Separable SSS](https://www.iryoku.com/separable-sss/)。計測データや実装の移植はせず、肌は二つの幅の拡散項で近似しており画面空間の散乱処理はない。

M4 Max 3840×2160 の --benchmark --talk で実推論 2.945 秒、859 フレーム完了、59.79 fps、完了間隔 p50/95/99 は 16.70/19.81/24.36 ms、GPU 10.72/15.31/44.96 ms、RSS 332 MB。表示時刻を取得できず完了時刻ベース。前回の 60.03 fps と比べ外れ値が増えており、推論を伴う単発試行で描画単独の差を分離できない。まぶたと口元が柔らかすぎ、毛束と顎に硬さが残る。

## 変形と頂点色

Art/human.py の引数のフォルダに、従来の base.obj と asian-*-young.target.gz、skins01.zip、skins02.zip（各 CC0 版）を置き、faceunits01、visemes02、eyebrows01、eyelashes01 の各サブフォルダに同名の公式 zip を展開。NumPy、SciPy、Pillow、trimesh、fast-simplification を使う。Art/expression.py が中立形と同じ細分・平滑化で位置と法線の差分を焼き、眉は 1/3、まつ毛は 1/4 の毛束を残す。公式 Visemes 01 も対象番号を確認し、今回は母音を少ないチャンネルで扱える 02 の aa、O、I を採用。既存の遺伝による変形と年齢による補正は表情の後に掛ける。

口の開きは文中の間、かなに近い口形は文字位置からの推定。音声の同期や漢字の読み推定は未実装。口腔の奥は頂点の減光で近似し、歯列や舌の個別運動はない。表情は近景のみ。毛の太さは会話の距離では画素を下回るため、毛根の密度で眉の地肌を減光する。

第7段階後、4K の口元に背景色が細く抜ける箇所があり、口の奥に下顎と連動する暗い面、上顎に簡易の歯列を追加した。眼に入る空の反射の向き、日陰の回り込み、生え際の短い毛も調整。`--report light` は同じ親子の同一姿勢に朝8時と夕方16時の光源方向だけを与える検査。周囲のビルによって顔の多くが両方とも日陰に入り、照明差は小さい。表情の確認用で、実際の生活時間の変化は通常録画を参照。

## 年齢による輪郭の変化

子どもの丸い頬や、歳を重ねたときの顎の線を立体で表します。目の位置を基準に子どもと高齢者の顔を成人の顔に重ね、輪郭の差を取り出しました。頬と顎の動きは、里山の住民に合わせて手で加減しました。個人の成長を予測するモデルではありません。

5 mm 間隔の格子に変位を記録し、皮膚やまつ毛、歯を一緒に動かします。まばたきや水を飲む動作に合わせて、目の中心や湯飲みに触れる口元では変位がゼロになるようにしました。近景と遠景は同じ格子を使います。

### 顔のデータを作り直す手順

[MPFB2 のデータ](https://github.com/makehumancommunity/mpfb2/tree/0bf1118c5918b60c6f86c7ad7f05fa3cf1012613/src/mpfb/data)から `3dobjs/base.obj` と `targets/macrodetails/asian-{male,female}-{child,young,old}.target.gz` の計7ファイルを一つのフォルダに置きます。環境変数 `MPFB_INPUT` にそのフォルダの絶対パスを指定し、リポジトリのルートで次のコマンドを実行します。確認時は NumPy 2.5.5 と SciPy 1.18.1 を使いました。

```bash
shasums="$PWD/Research/Growth.sha256"
(cd "$MPFB_INPUT" && shasum -a 256 -c "$shasums") &&
    python3 Art/growth.py "$MPFB_INPUT" Assets/growth.bin
```

`growth.bin` は484,848バイトです。作り直したファイルの SHA-256 は `3d66975c68abc9fb7c9bc2d1cef4311657a7f12cbe81b87a71f7afa15771bb7b` でした。

`bash Saver/build detail` で検査用のプログラムを作り、`.build/detail/detail --growth-fit` で年齢による変形だけを検査できます。左右の対称性、変形前後の面の向き、目と口の位置を調べます。表情や遺伝の影響はこの検査には含めません。
