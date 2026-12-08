function outputDirectory = compare_sine_1hz_power(waveletResultsFile)
% sin波実験の各輝度条件について、瞳孔径のCWTパワーを比較します。
% 先に analyze_pupil_wavelets で作成した wavelet_results.mat を指定します。
% 各条件の開始後5秒以上30秒未満、0.8〜2.0 Hzを平均します。
% 複数セッションは同じ輝度条件・同じ提示順の場合のみまとめます。

settings.timeWindowSeconds = [3 30];
settings.frequencyBandHz = [0.8 2.0];
if nargin < 1 || isempty(waveletResultsFile)
    [name, folder] = uigetfile('*.mat', 'wavelet_results.mat を選択');
    if isequal(name, 0)
        outputDirectory = '';
        return;
    end
    waveletResultsFile = fullfile(folder, name);
end
loaded = load(waveletResultsFile, 'waveletResults');
assert(isfield(loaded, 'waveletResults'), 'waveletResults が見つかりません。');
results = loaded.waveletResults;
assert(isfield(results, 'sessionResults') && isfield(results, 'sessionFiles') && ...
    numel(results.sessionResults) == numel(results.sessionFiles), ...
    '全セッションCWTの結果と元データの対応を確認してください。');

tables = cell(numel(results.sessionResults), 1);
for iSession = 1:numel(tables)
    session = results.sessionResults{iSession};
    data = load(results.sessionFiles{iSession}, 'trialLog', 'cfg');
    assert(isfield(data, 'trialLog') && isfield(data, 'cfg') && ...
        isfield(data.cfg, 'conditionOrder') && ...
        all(isfield(data.trialLog, {'trial', 'luminanceLevel', 'colorRGB', ...
        'referenceLuminanceCdM2', 'stimulusOnsetPTB', 'stimulusOffsetPTB'})), ...
        'sin波実験の試行情報が見つかりません: %s', results.sessionFiles{iSession});
    assert(all(isfield(session, {'timeSeconds', 'frequencyHz', 'power', ...
        'stimulusOnsetMinutes'})) && ...
        numel(data.trialLog) == numel(session.stimulusOnsetMinutes), ...
        'CWT結果と試行数が一致しません。ウェーブレット解析を再実行してください。');
    times = double(session.timeSeconds(:));
    frequencies = double(session.frequencyHz(:));
    power = double(session.power);
    assert(isequal(size(power), [numel(frequencies), numel(times)]), ...
        'CWTパワーの配列サイズが一致しません。');
    frequencyMask = frequencies >= settings.frequencyBandHz(1) & ...
        frequencies <= settings.frequencyBandHz(2);
    assert(any(frequencyMask), '指定周波数帯のCWTデータがありません。');
    n = numel(data.trialLog);
    sessionNumber = repmat(iSession, n, 1);
    trialNumber = zeros(n, 1);
    level = zeros(n, 1);
    redDigit = zeros(n, 1);
    greenDigit = zeros(n, 1);
    blueDigit = zeros(n, 1);
    color = strings(n, 1);
    luminance = zeros(n, 1);
    meanPower = nan(n, 1);
    usedSamples = zeros(n, 1);
    order = repmat(string(lower(char(data.cfg.conditionOrder))), n, 1);
    for k = 1:n
        trial = data.trialLog(k);
        duration = double(trial.stimulusOffsetPTB - trial.stimulusOnsetPTB);
        assert(isfinite(duration) && duration >= settings.timeWindowSeconds(2) - 0.05, ...
            'セッション%d、試行%dは30秒未満です。', iSession, k);
        onset = double(session.stimulusOnsetMinutes(k)) * 60;
        relative = times - onset;
        mask = relative >= settings.timeWindowSeconds(1) & ...
            relative < settings.timeWindowSeconds(2);
        if k < n
            mask = mask & times < double(session.stimulusOnsetMinutes(k + 1)) * 60;
        end
        assert(any(mask), 'セッション%d、試行%dに解析対象の時刻がありません。', iSession, k);
        window = power(frequencyMask, mask);
        usedSamples(k) = nnz(isfinite(window));
        assert(usedSamples(k) > 0, 'セッション%d、試行%dのパワーが欠損しています。', iSession, k);
        meanPower(k) = mean(window, 'all', 'omitnan');
        trialNumber(k) = double(trial.trial);
        level(k) = double(trial.luminanceLevel);
        rgb = double(trial.colorRGB);
        assert(numel(rgb) == 3, 'RGB値が不正です。');
        if rgb(1) > 0 && rgb(2) == 0 && rgb(3) == 0
            color(k) = "red";
        elseif rgb(2) > 0 && rgb(1) == 0 && rgb(3) == 0
            color(k) = "green";
        elseif rgb(3) > 0 && rgb(1) == 0 && rgb(2) == 0
            color(k) = "blue";
        elseif rgb(1) > 0 && rgb(1) == rgb(2) && rgb(2) == rgb(3)
            color(k) = "white";
        else
            error('未対応の刺激RGB値です: [%g %g %g]', rgb);
        end
        redDigit(k) = rgb(1);
        greenDigit(k) = rgb(2);
        blueDigit(k) = rgb(3);
        luminance(k) = double(trial.referenceLuminanceCdM2);
    end
    tables{iSession} = table(sessionNumber, trialNumber, order, color, level, redDigit, greenDigit, blueDigit, ...
        luminance, meanPower, usedSamples, 'VariableNames', ...
        {'Session', 'Trial', 'Order', 'Color', 'Level', 'RedDigit', 'GreenDigit', 'BlueDigit', ...
        'ReferenceLuminance_cd_m2', 'MeanPower', 'UsedPowerSamples'});
end
assert(~isempty(tables), 'セッションがありません。');
trialTable = vertcat(tables{:});
% 提示順の影響を混同しないよう、昇順と降順は別々に集計します。
[groups, groupOrder, groupColor, groupLevel, groupRed, groupGreen, groupBlue, groupLuminance] = findgroups( ...
    trialTable.Order, trialTable.Color, trialTable.Level, trialTable.RedDigit, trialTable.GreenDigit, trialTable.BlueDigit, ...
    trialTable.ReferenceLuminance_cd_m2);
counts = splitapply(@numel, trialTable.MeanPower, groups);
means = splitapply(@mean, trialTable.MeanPower, groups);
variances = splitapply(@sampleVariance, trialTable.MeanPower, groups);
summaryTable = table(groupOrder, groupColor, groupLevel, groupRed, groupGreen, groupBlue, groupLuminance, ...
    counts, means, variances, 'VariableNames', {'Order', 'Color', 'Level', 'RedDigit', 'GreenDigit', 'BlueDigit', ...
    'ReferenceLuminance_cd_m2', 'N', 'MeanPower', 'Variance'});
summaryTable = sortrows(summaryTable, {'Order', 'Color', 'ReferenceLuminance_cd_m2'});

outputDirectory = make_subject_analysis_folder(results.sessionFiles, 'sine_1hz_power', true);
outputStem = unique_analysis_stem(outputDirectory, ...
    ['sine_1hz_power_' datestr(now, 'yyyymmdd_HHMMSS')]);
write_analysis_sources(outputDirectory, outputStem, results.sessionFiles);
writetable(trialTable, fullfile(outputDirectory, [outputStem '_by_trial.csv']));
writetable(summaryTable, fullfile(outputDirectory, [outputStem '_by_condition.csv']));
save(fullfile(outputDirectory, [outputStem '_power_results.mat']), ...
    'settings', 'trialTable', 'summaryTable', 'waveletResultsFile');
orders = unique(summaryTable.Order, 'stable');
for k = 1:numel(orders)
    colors = unique(summaryTable.Color(summaryTable.Order == orders(k)), 'stable');
    for j = 1:numel(colors)
        selected = summaryTable(summaryTable.Order == orders(k) & summaryTable.Color == colors(j), :);
        drawComparison(selected, trialTable, orders(k), colors(j), outputDirectory, outputStem);
    end
end
disp(summaryTable);
fprintf('保存先: %s\n', outputDirectory);
end

function value = sampleVariance(values)
% 1点だけの場合は分散を求められないため欠損値とします。
if numel(values) < 2
    value = NaN;
else
    value = var(values, 0);
end
end

function drawComparison(summary, trials, order, color, outputDirectory, outputStem)
figureHandle = figure('Color', 'w', 'Position', [100 100 1500 700]);
% 横軸は実測基準輝度そのものを底10の対数目盛りで表示します。
x = summary.ReferenceLuminance_cd_m2;
assert(all(isfinite(x) & x > 0), '対数軸には正の基準輝度が必要です。');
hold on;
for k = 1:height(summary)
    rows = trials.Order == order & trials.Color == color & trials.Level == summary.Level(k) & ...
        trials.RedDigit == summary.RedDigit(k) & ...
        trials.GreenDigit == summary.GreenDigit(k) & trials.BlueDigit == summary.BlueDigit(k) & ...
        trials.ReferenceLuminance_cd_m2 == summary.ReferenceLuminance_cd_m2(k);
    values = trials.MeanPower(rows);
    scatter(repmat(x(k), size(values)), values, 32, [0.55 0.55 0.55], 'filled');
end
plot(x, summary.MeanPower, '-o', 'Color', [0 0 0], ...
    'MarkerFaceColor', [0 0 0], 'LineWidth', 1.5, 'MarkerSize', 6);
grid on;
set(gca, 'XScale', 'log');
xlim([1e-2 1e3]);
xlabel('Reference luminance (cd/m^2, log_{10} scale)');
ylabel('Mean CWT power (0.8-2.0 Hz, 5-30 s)');
title(sprintf('Sine stimulus pupil power (%s, %s)', char(color), char(order)));
stem = fullfile(outputDirectory, [outputStem '_' char(color) '_' char(order)]);
exportgraphics(figureHandle, [stem '.png'], 'Resolution', 200);
savefig(figureHandle, [stem '.fig']);
end
