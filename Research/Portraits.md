# 住民の顔を同じ視点で比べる

実機の専用ディレクトリで Satoyama.app/Contents/MacOS/Satoyama --report portraits を実行。seed 81 の tick 12090 で子16と親4・2を同じ光で撮り、さらに両端の形質を与えて正面と斜めを点検する。検査用の配置はプレイの保存先から独立。会話は seed 13 の tick 2543 の記録から turns で再生。

第4段階では、眼球を一枚の曲面とし、屈折した視線で虹彩を引く。光源と環境による反射、眼瞼下の減光、顔の位置に応じた粗さと間接光、髪の方向と生え際の密度を変更した。参考は [Epic の目と肌](https://dev.epicgames.com/documentation/en-us/unreal-engine/digital-humans?application_version=4.27)、[ETH の眼の測定](https://cgl.ethz.ch/publications/papers/paperPas14a.php)、[Separable SSS](https://www.iryoku.com/separable-sss/)。計測データや実装の移植はせず、肌は二つの幅の拡散項で近似しており画面空間の散乱処理はない。

M4 Max 3840×2160 の --benchmark --talk で実推論 2.945 秒、859 フレーム完了、59.79 fps、完了間隔 p50/95/99 は 16.70/19.81/24.36 ms、GPU 10.72/15.31/44.96 ms、RSS 332 MB。表示時刻を取得できず完了時刻ベース。前回の 60.03 fps と比べ外れ値が増えており、推論を伴う単発試行で描画単独の差を分離できない。まぶたと口元が柔らかすぎ、毛束と顎に硬さが残る。
