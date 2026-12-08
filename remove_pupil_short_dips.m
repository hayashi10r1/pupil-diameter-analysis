function outputDirectory = remove_pupil_short_dips(dataFile)
% 周囲と比べて短時間だけ下がる瞳孔径を異常候補として除去します。
% 赤い波形に現れる下向きの鋭い突出を確認するための設定例です。
% 瞬きの確定判定ではありません。確認図で判定を確認してください。
%
% remove_pupil_short_dips
% remove_pupil_short_dips('C:\path\to\experiment.mat')
% remove_pupil_short_dips({'session1.mat', 'session2.mat'})

cfg.method = 'local_dip';
cfg.dipWindowSeconds = 1.0;       % 前後それぞれ1秒の有効値の中央値
cfg.dipThresholdMM = 0.5;        % 中央値より0.5 mm以上低い点を候補にする
cfg.dipMinimumNeighbors = 20;    % 中央値の計算に必要な最低サンプル数
cfg.dipMaxDurationSeconds = 0.5; % この長さ以下の連続候補だけを除去
if nargin < 1
    dataFile = [];
end
outputDirectory = pupil_cleaning_dips_core(dataFile, cfg);
end
