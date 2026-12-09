# Tobii Pro Nano 色刺激・瞳孔記録実験

`run_color_pupil_experiment.m` は、Psychtoolboxで全画面の色刺激を提示し、Tobii Pro Nanoで得た左右眼の瞳孔径を記録するMATLABプログラムです。

## 実験の流れ

1. 開始画面でSpaceを押すかマウスを左クリックする（Escで中止）。
2. 本番モードではTobiiの記録を開始する。
3. 初期暗順応として黒画面を30秒提示する。
4. 色をランダム順で提示する。1セットは次のとおりです。
   - 色刺激：40秒
   - 黒画面：30秒
5. 記録したデータと提示時刻をMATファイルに保存する。

提示時間は`run_color_pupil_experiment.m`の`defaultConfig`で設定します。

```matlab
cfg.stimulusSeconds = 40.0;       % 色刺激の秒数
cfg.interTrialSeconds = 30.0;     % 黒画面の秒数
cfg.preRunFixationSeconds = 30.0; % 最初の暗順応時間
```

## モードの切り替え

`defaultConfig` の `cfg.mode` を変更します。

```matlab
cfg.mode = 'test';         % Tobiiなし。描画・提示時間の確認用
% cfg.mode = 'production'; % Tobii Pro Nanoを使う本番記録用
```

`test`モードはTobiiに接続しません。刺激提示と試行ログは確認できますが、瞳孔データの`gazeData`は空です。

`production`モードでは、Tobii Pro SDK MATLAB Bindingを読み込め、かつTobii Pro Nanoが1台検出できる場合にだけ実験を開始します。

## 本番モードの準備

1. [Psychtoolbox-3](https://psychtoolbox.org/) と [Tobii Pro SDK MATLAB Binding](https://developer.tobiipro.com/matlab/matlab-getting-started.html) をMATLABに導入します。
2. Tobii Pro Eye Tracker ManagerでNanoが認識され、キャリブレーション済みであることを確認します。
3. SDKがMATLABパスにない場合は、SDKフォルダを指定します。

   ```matlab
   cfg.sdkRoot = 'C:\tools\TobiiProSDK'; % 実際の保存先に変更
   ```

4. 実験モニタは、`Screen('Screens')` で確認したPsychtoolboxの画面番号を指定します。

   ```matlab
   cfg.screenNumber = 1;
   ```

Windowsのディスプレイ番号とPsychtoolboxの画面番号は一致しないことがあります。外部モニタを使う場合は、Windowsで「拡張」表示に設定したうえで`Screen('Screens')`の結果を確認してください。

## 色刺激の編集

`cfg.stimuliRGB`の各行が1色です。値は`[R G B]`、範囲は各0〜255です。

```matlab
cfg.stimuliRGB = [
    255   0   0;
      0 255   0;
      0   0 255;
];
```

## 単一色・階調実験

`run_single_color_pupil_experiment` は、既存の実験と同じ提示時間・固視点・記録形式で、1つの色チャンネルを7段階のディジットで提示します。単色実験には途中休憩を入れません。

```matlab
run_single_color_pupil_experiment
```

`run_single_color_pupil_experiment.m` の `cfg.singleColorChannel` を `'red'`、`'green'`、`'blue'`、`'gray'` のいずれかに変更して色を選びます。提示ディジットは `cfg.stimulusDigits = [0 25 51 102 153 204 255]` です。各ディジットは1回ずつランダム順に提示されます。暗順応・黒画面・ゼロ階調刺激の固視点は`[30 30 30]`です。その他の刺激提示中の固視点は、同じ色チャンネルで刺激ディジットより30大きい値になります。加算後に255を超える場合は、代わりに30小さい値になります。

## 実行

このフォルダをMATLABのカレントフォルダにして実行します。

```matlab
run_color_pupil_experiment
```

同期テストが失敗してウィンドウを開けない環境では、必要な場合のみ次を設定できます。

```matlab
cfg.skipSyncTests = true;
```

この設定では実験を続行できますが、`Screen('Flip')`の提示時刻精度は保証されません。本番測定では、可能なら`false`のまま同期テストを通してください。

## 保存されるデータ

結果は`data/`フォルダにMATファイルとして保存されます。

| 変数 | 内容 |
| --- | --- |
| `gazeData.systemTimeStampUS` | 各瞳孔サンプルのTobiiシステム時刻（µs） |
| `gazeData.deviceTimeStampUS` | 各瞳孔サンプルのTobiiデバイス時刻（µs） |
| `gazeData.leftPupilDiameterMM` | 左眼瞳孔径（mm） |
| `gazeData.rightPupilDiameterMM` | 右眼瞳孔径（mm） |
| `trialLog` | 試行番号、色RGB、刺激・黒画面への切替時刻 |
| `cfg` / `metadata` | 実験設定とセッション情報 |

各試行の`trialLog`には、次の時刻が保存されます。

| フィールド | 内容 |
| --- | --- |
| `stimulusOnsetPTB` | 色刺激を画面に提示したPsychtoolbox時刻 |
| `tobiiSystemOnsetUS` | 色刺激提示直後に取得したTobiiシステム時刻 |
| `stimulusOffsetPTB` | 黒画面へ切り替えたPsychtoolbox時刻 |
| `tobiiSystemOffsetUS` | 黒画面への切替直後に取得したTobiiシステム時刻 |

`tobiiSystemOnsetUS`と`gazeData.systemTimeStampUS`は同じTobiiの時刻系です。解析時には、これらを使って各瞳孔サンプルを刺激開始からの時間へ変換できます。

## 解析用プログラム

### 全体の時系列グラフ

`plot_pupil_timeseries` は両眼の瞳孔径を時系列として表示し、左右眼の瞳孔径データとグラフをまとめて保存します。横軸は振動実験では秒（30秒ごとの目盛り）、無振動実験では分です。両眼が有効なときは平均、片眼のみ有効なときはその値を表示します。横1600×縦700の横長ウィンドウで表示します。

```matlab
plot_pupil_timeseries
```

選択画面で複数のMATファイルを選ぶと、ファイル名の先頭から最初の `_` までの被験者コードごとにまとめて出力します。異なるコードが含まれる場合は、処理を続けるか確認します。引数でも `plot_pupil_timeseries({'session1.mat', 'session2.mat'})` のように複数指定できます。

被験者コードごとに最初の実験データと同じ場所へ `被験者コード_pupildiameter` のフォルダを作成します。各記録の元ファイル名を先頭に付けて、左右眼の瞳孔径CSV、両眼データCSV、グラフのPNG・FIGを保存します。同名の出力がある場合は番号を付けて上書きを避けます。CSVには時刻は含まれません。被験者コードはファイル名先頭から最初の `_` より前の文字を使います。

### 色ごとの瞳孔径グラフ

`plot_pupil_windows_by_color` は、各色について刺激開始の前30秒と後40秒を切り出し、両眼の有効な瞳孔径の平均を0.5秒移動平均でPNG出力します。時刻の対応には、`tobiiSystemOnsetUS`を優先して使います。

```matlab
plot_pupil_windows_by_color
```

この解析ファイル内の`darkAdaptationSeconds`と`stimulusSeconds`は、実験側の黒画面・色刺激の秒数と一致させてください。

### 瞳孔径CSVの書き出し

`plot_pupil_timeseries` でグラフと左右眼CSVをまとめて出力できます。CSVには時刻や試行情報が含まれないため、刺激別解析や周波数解析には元のMATファイルを使用してください。

```matlab
plot_pupil_timeseries
```

### 刺激RGBと輝度の書き出し

`export_stimulus_luminance` は、実験MATファイルの実際の提示順と、SpecbosのLUTに保存された`iRGB`・`Luminance`を完全一致で照合します。試行番号、RGBデジット値、輝度（cd/m²）を`*_stimulus_luminance.csv`として保存します。

```matlab
export_stimulus_luminance
```

最初に実験データMATファイルを選びます。プロジェクト直下にSpecbosの`SpecbosData-*.mat`が1つだけある場合は、それを自動で使用します。

### ウェーブレット解析

`analyze_pupil_wavelets` は、1回以上の実験MATファイルを選び、各セッションの**全記録区間**に対して瞳孔径の時間周波数解析を行います。Wavelet Toolboxの`cwt`を使用します。

```matlab
analyze_pupil_wavelets
```

選択画面で、解析したいMATファイルを1つ以上選択してください。刺激ごとには切り出さず、記録開始から終了までを連続した時系列としてCWTにかけます。左右眼が有効な時点では平均瞳孔径を使い、片眼だけ有効な時点ではその値を使います。瞳孔径はZ得点化せず、mmの値のまま解析します。図中の白い実線は色刺激の開始、白い破線は終了時刻を表し、解析区間を分けるものではありません。

出力フォルダには、以下が保存されます。

- 各セッション全体のウェーブレットパワー図（PNGおよび再編集可能なMATLAB FIGファイル）
- `元ファイル名_wavelet_results_番号.mat`：時刻、周波数、パワー、欠損率を含む解析結果

解析後は、各セッションのFIGもMATLAB画面に表示されます。表示を省略したい場合は、`defaultAnalysisConfig`の`analysis.showFigures`を`false`に変更してください。

初期設定では、0.1〜10 Hzを解析対象にします。全体時系列の欠損は補間し、その割合が20%を超える場合は警告を表示します。設定は`analyze_pupil_wavelets.m`内の`defaultAnalysisConfig`で変更できます。

### 刺激ごとの1 Hz帯パワー比較

`compare_stimulus_1hz_power` は、全セッションCWTの結果MATファイルから、各刺激の提示後5〜40秒・0.8〜2.0 Hzにあるパワーの平均を求めます。RGB刺激ごとの平均、分散、SD、SEMと、セッション別の値を比較できます。

```matlab
compare_stimulus_1hz_power
```

出力フォルダには、試行ごとの値、RGBごとの集計表、平均パワー図と分散図のPNGおよびFIG、MAT形式の結果が保存されます。SpecbosのLUTを用いて、各RGB刺激に対応する輝度（cd/m²）も集計表とグラフの横軸に表示します。

### 刺激ごとの平均瞳孔径比較

`compare_stimulus_mean_pupil_diameter` は、実験で記録した生データMATファイルを直接入力として、各刺激の提示後5〜40秒にある平均瞳孔径を比較します。1件でも複数セッションでも選択できます。両眼が有効な時点では両眼の平均を、片眼のみ有効な時点ではその片眼の値を使います。

```matlab
compare_stimulus_mean_pupil_diameter
```

出力フォルダには、試行ごとの平均瞳孔径、刺激ごとの集計表、輝度の昇順で並んだグレーの棒グラフ（PNG・FIG）、MAT形式の結果が保存されます。

### 振動実験の解析

赤色に輝度を合わせた緑・青・白の振動実験は `run_color_matched_luminance_experiment` を実行します。ファイル上部の `cfg.stimulusColor` を `green`、`blue`、`white` から選び、`cfg.mode`、被験者コード、提示順、画面番号を設定してください。最初は `test` モードです。赤の8段階の実測輝度に各色のLUTで最も近い値を選び、最大輝度を超える段階は省きます。青色では赤の最大輝度の段階を除いた7段階です。

振動実験では、Tobii記録開始後に最初の条件の基準色と固視点を1秒間固定表示し、全条件の終了後には最後の条件の基準色と固視点を1秒間固定表示してから記録を停止します。これは計測の余白であり、光順応の完了を意味するものではありません。各刺激の開始時刻と30秒間の振動刺激は別に記録されます。余白は `cfg.recordingBufferSeconds` で設定します。

振動実験のウェーブレット解析には `analyze_sine_pupil_wavelets` を使います。CWTの処理は無振動実験と共通ですが、図の白い実線は各輝度条件の開始位置を示します。条件間の刺激オフはありません。

```matlab
analyze_sine_pupil_wavelets
compare_sine_1hz_power
```

先に実験MATファイルをウェーブレット解析し、次に生成された `元ファイル名_wavelet_results_番号.mat` をパワー比較で選択します。各条件の設定時間・周波数範囲の平均パワーを基準輝度ごとに表示し、昇順・降順セッションは分けて集計します。時間・周波数範囲は `compare_sine_1hz_power` 冒頭の設定で確認してください。瞳孔径の全体表示とデータ書き出しを行う `plot_pupil_timeseries` は両方の実験で共通です。

`compare_sine_power_orders` は、`compare_sine_1hz_power` が生成した `*_power_results.mat` を1件以上選び、同じ色・輝度条件について、昇順内の平均と降順内の平均を等しい重みで平均して黒線で表示します。各順序の平均は薄い線で重ねます。片方の順序がない条件は統合平均がNaNになります。異なる解析時間・周波数範囲や、同じ元データが重複する結果は統合できません。元のウェーブレット結果MATファイルも参照できる状態にしてください。図はPNG・FIG、集計値はCSV・MATで保存します。

`plot_pupil_stimulus_locked_cycles` は、`remove_pupil_short_dips` が生成した補間後の `*_interpolated.mat` を読み込み、各条件の開始後0〜30秒を1秒周期に揃えて表示します。左右眼を補間後に両眼平均し、片眼だけ有効ならその眼の値を使います。灰色線は各周期の瞳孔径、黒線はその平均です。赤線は設定から再構成した目標輝度で、右側の軸に対応します。CSV・MATにも目標輝度を保存しますが、実際のフレーム時刻や光センサーによる実測値ではありません。刺激開始時刻には画面切り替え直後のTobiiマーカーを使用します。各周期の値と平均、有効な周期数を含むCSV、およびPNG・FIG・MATを出力します。周期の時刻合わせでは隣接する有効値を線形補間しますが、欠損や0.1秒を超える記録間隔はまたぎません。さらに各条件の30秒間を、1秒ごとの目盛りとグリッドで時間順に表示した `_30s_timeseries` 図も出力します。この図は入力データの記録時刻・瞳孔径を使います。

`plot_stimulus_cycles_combined` は、上記のサイクル解析が生成した `*_results.mat` を選択し、各輝度条件の平均波形を1つのグラフに重ねてPNG・FIGで保存します。凡例にレベルと基準輝度を示します。1秒の波形を繰り返し、横軸を−0.5〜1.5秒で表示します。負の時刻は刺激開始前の実測値ではありません。下段の橙線は基準輝度に対する目標輝度の比で、実測輝度ではありません。上下のグラフの高さは8:2で、下段の縦軸は90〜100%です。

無振動実験用の `plot_pupil_windows_by_color`、`compare_stimulus_mean_pupil_diameter`、`compare_stimulus_1hz_power` は、振動実験には使用しません。振動実験用の条件別瞳孔径ウィンドウと平均瞳孔径比較は現時点では用意されていません。

### 瞳孔径の急変候補の除去

`remove_pupil_short_dips` は左右眼を別々に、前後各1秒の有効サンプルの中央値より0.5 mm以上低い点を候補とし、連続した候補区間が0.5秒以下の場合に除去します。局所中央値には最低20点を必要とし、これらの値はファイル内で変更できます。候補区間は隣接記録の時刻も含めて長さを判定します。これはデータ確認用の設定例で、瞬きの確定判定ではありません。

```matlab
remove_pupil_short_dips
```

選択画面では複数ファイルを選べます。各記録を個別に処理し、ファイル名先頭の被験者コードが同じデータは `被験者コード_pupil_cleaning_dips` に保存します。除去後のMAT、短い欠損を線形補間したMAT、判定結果CSV、確認図（PNG・FIG）を出力し、元データや同名の結果は上書きしません。両端の有効サンプル間が0.5秒以内の欠損のみ補間し、記録端と長い欠損はNaNのままです。

左右眼をそれぞれ補間してから、両眼の平均を `_bilateral_interpolated_pupil.csv` に1列で保存します。同名のPNG・FIGにはその波形を表示します。両眼が有効な時点は平均、片眼のみ有効な時点はその眼の値、両眼とも欠損ならNaNです。時刻付きの判定結果CSVにも `BilateralInterpolatedMM` 列を保存します。

`_missing_summary.csv` とMAT内の `pupilSpeedCleaning.missingSummary` に、左眼・右眼・両眼統合それぞれについて、元データ・除去後・補間後の欠損数と欠損率、除去により増えた欠損数、補間によって欠損でなくなった数、補間値を使用したサンプル数と割合を保存します。実行時にも表示します。分母は記録されたサンプル数で、記録時刻の間にサンプル自体がない区間は数に含まれません。両眼統合は両眼とも無効な場合に欠損とし、片眼の補間値を平均に使用した場合も「補間値を使用」に数えます。

処理前後の確認図に加え、補間後の左右眼だけを表示した `_interpolated_pupil.png` と `_interpolated_pupil.fig` も出力します。両図の横軸は振動実験では秒、無振動実験では分です。振動実験では記録開始時刻を0秒として横軸の目盛りを30秒ごとに表示します。これは実際の刺激切り替え時刻とは限りません。補間後のみの図では、欠損が残る部分や、0.5秒を超えて記録時刻が空いている部分で線を切って表示します。

急変以外の瞬き前後の異常、孤立点、左右差や長い欠損は、この処理だけでは解決しません。検出の適否を確認図とCSVで確認してください。確認図の青線は補間後の波形、オレンジ色の点は補間したサンプルを示します。前処理後のMATで両眼欠損や大きな記録時間の間隔が残る場合も、確認用として補完してウェーブレット解析を実行します。この補完は実測ではなく、パワーの解釈には使えません。補間値は周波数パワーに影響し得ます。片眼だけ有効なときは従来どおりその眼の値を使うため、左右差による段差にも注意が必要です。前処理を通していない元データは、従来どおり欠損を補間します。

## 解析時の注意

- フォルダを作る解析は、元データのファイル名先頭の被験者コードを使い、`M001_static_wavelets`、`M001_sine_wavelets`、`M001_sine_1hz_power`、`M001_stimulus_1hz_power`、`M001_mean_pupil_diameter`、`M001_pupil_windows` のように保存します。ウェーブレット解析と1 Hzパワー比較は結果をそのフォルダに直接保存し、その他の解析は実行ごとのサブフォルダに保存します。再実行時も上書きしません。
- 複数セッションを統合する解析では、異なる被験者コードを混ぜないよう、被験者ごとに実行してください。パワー比較の保存先も元の実験ファイルと同じ場所です。
- 解析結果のファイル名には元データ名が含まれます。複数セッションをまとめる1 Hzパワー比較のファイル名には生成日時を使います。ウェーブレット解析・比較の入力一覧は、同じ接頭辞の `_sources.csv` で確認できます。

- `test`モードのデータには瞳孔サンプルがないため、瞳孔解析には使えません。
- 欠損した瞳孔値は`NaN`として扱われます。刺激ごとの欠損率を確認してください。
- 周波数解析では、公称60 Hzではなく`gazeData.systemTimeStampUS`から実際のサンプル時刻を確認して処理してください。
- 事前に、実際のモニタ・距離・室内照明で短いパイロット測定を行い、欠損率と色ごとの輝度差を確認してください。
