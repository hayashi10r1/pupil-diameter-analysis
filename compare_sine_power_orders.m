function outputDirectory = compare_sine_power_orders(resultFiles)
% 振動実験の1 Hz帯パワーについて、昇順と降順の平均を表示します。
% compare_sine_1hz_power の *_power_results.mat を1件以上選択します。
% 各順序のセッション平均を求めた後、2つの平均を等しい重みで平均します。
%
% compare_sine_power_orders
% compare_sine_power_orders({'C:\path\to\ascending_power_results.mat', ...
%                            'C:\path\to\descending_power_results.mat'})

if nargin < 1 || isempty(resultFiles)
    [names, folder] = uigetfile('*_power_results.mat', ...
        '1 Hzパワー解析のMATファイルを選択', pwd, 'MultiSelect', 'on');
    if isequal(names, 0)
        outputDirectory = '';
        return;
    end
    if ischar(names), names = {names}; end
    resultFiles = cellfun(@(name) fullfile(folder, name), names, 'UniformOutput', false);
end
if ischar(resultFiles)
    resultFiles = {resultFiles};
elseif isstring(resultFiles)
    resultFiles = cellstr(resultFiles(:));
end
assert(iscell(resultFiles) && ~isempty(resultFiles) && ...
    all(cellfun(@(p) ischar(p) || (isstring(p) && isscalar(p)), resultFiles)), ...
    '1 Hzパワー解析のMATファイルを1件以上指定してください。');
resultFiles = cellfun(@char, resultFiles(:), 'UniformOutput', false);
assert(all(cellfun(@isfile, resultFiles)), '指定された解析ファイルが見つかりません。');

tables = cell(numel(resultFiles), 1);
allSourceFiles = {};
settings = [];
for k = 1:numel(resultFiles)
    data = load(resultFiles{k}, 'trialTable', 'settings', 'waveletResultsFile');
    assert(isfield(data, 'trialTable') && istable(data.trialTable) && ...
        all(ismember({'Order', 'Color', 'Level', 'RedDigit', 'GreenDigit', ...
        'BlueDigit', 'ReferenceLuminance_cd_m2', 'MeanPower'}, ...
        data.trialTable.Properties.VariableNames)) && ...
        isfield(data, 'settings') && isfield(data.settings, 'timeWindowSeconds') && ...
        isfield(data.settings, 'frequencyBandHz') && isfield(data, 'waveletResultsFile'), ...
        '対応する1 Hzパワー解析の結果ではありません: %s', resultFiles{k});
    if isempty(settings)
        settings = data.settings;
    else
        assert(isequal(settings.timeWindowSeconds, data.settings.timeWindowSeconds) && ...
            isequal(settings.frequencyBandHz, data.settings.frequencyBandHz), ...
            '解析時間または周波数範囲が異なります。同じ設定で再解析してください。');
    end
    assert(isfile(data.waveletResultsFile), ...
        '元のウェーブレット結果が見つかりません: %s', data.waveletResultsFile);
    wavelet = load(data.waveletResultsFile, 'waveletResults');
    assert(isfield(wavelet, 'waveletResults') && ...
        isfield(wavelet.waveletResults, 'sessionFiles'), ...
        '元の実験ファイル一覧が見つかりません。');
    sources = wavelet.waveletResults.sessionFiles;
    if ischar(sources), sources = {sources}; end
    if isstring(sources), sources = cellstr(sources(:)); end
    assert(iscell(sources) && ~isempty(sources), '元の実験ファイル一覧が空です。');
    sources = cellfun(@char, sources(:), 'UniformOutput', false);
    allSourceFiles = [allSourceFiles; sources]; %#ok<AGROW>
    data.trialTable.Order = lower(string(data.trialTable.Order));
    data.trialTable.Color = lower(string(data.trialTable.Color));
    data.trialTable.InputResult = repmat(string(resultFiles{k}), height(data.trialTable), 1);
    tables{k} = data.trialTable;
end
% 同じセッションが複数の結果に含まれると、平均に二重計上されます。
normalizedSources = lower(string(allSourceFiles));
assert(numel(unique(normalizedSources)) == numel(normalizedSources), ...
    '同じ元データが複数の結果に含まれています。重複のない結果を選択してください。');
trialTable = vertcat(tables{:});
assert(all(ismember(trialTable.Order, ["ascending", "descending"])) && ...
    all(isfinite(trialTable.MeanPower)) && ...
    all(isfinite(trialTable.ReferenceLuminance_cd_m2) & trialTable.ReferenceLuminance_cd_m2 > 0), ...
    '提示順、パワー、基準輝度に無効な値があります。');
assert(any(trialTable.Order == "ascending") && any(trialTable.Order == "descending"), ...
    '昇順と降順の両方の解析結果を選択してください。');

% 色と輝度・ディジットが一致する条件を集め、昇順・降順を別々に平均します。
[g, groupColor, groupLevel, groupRed, groupGreen, groupBlue, groupLuminance] = ...
    findgroups(trialTable.Color, trialTable.Level, ...
    trialTable.RedDigit, trialTable.GreenDigit, trialTable.BlueDigit, ...
    trialTable.ReferenceLuminance_cd_m2);
countAscending = splitapply(@(order) sum(order == "ascending"), trialTable.Order, g);
countDescending = splitapply(@(order) sum(order == "descending"), trialTable.Order, g);
meanAscending = splitapply(@(power, order) orderMean(power, order, "ascending"), ...
    trialTable.MeanPower, trialTable.Order, g);
meanDescending = splitapply(@(power, order) orderMean(power, order, "descending"), ...
    trialTable.MeanPower, trialTable.Order, g);
% いずれか一方がない条件の統合平均はNaNのままにします。
powerMean = (meanAscending + meanDescending) / 2;
summaryTable = table(groupColor, groupLevel, groupRed, groupGreen, ...
    groupBlue, groupLuminance, countAscending, countDescending, meanAscending, ...
    meanDescending, powerMean, 'VariableNames', ...
    {'Color', 'Level', 'RedDigit', 'GreenDigit', 'BlueDigit', ...
    'ReferenceLuminance_cd_m2', 'NAscending', 'NDescending', ...
    'MeanAscending', 'MeanDescending', 'MeanPower'});
summaryTable = sortrows(summaryTable, {'Color', 'ReferenceLuminance_cd_m2'});
colors = unique(summaryTable.Color, 'stable');
for k = 1:numel(colors)
    rows = summaryTable.Color == colors(k);
    if any(summaryTable.NAscending(rows) == 0 | summaryTable.NDescending(rows) == 0)
        warning('SinePowerOrders:MissingOrder', ...
            '%s に昇順または降順が不足する条件があります。その条件の平均はNaNです。', colors(k));
    end
end

outputDirectory = make_subject_analysis_folder(allSourceFiles, 'sine_1hz_power_orders', true);
stem = unique_analysis_stem(outputDirectory, ...
    ['sine_1hz_power_orders_' datestr(now, 'yyyymmdd_HHMMSS')]);
write_analysis_sources(outputDirectory, stem, allSourceFiles);
writetable(trialTable, fullfile(outputDirectory, [stem '_by_trial.csv']));
writetable(summaryTable, fullfile(outputDirectory, [stem '_by_condition.csv']));
save(fullfile(outputDirectory, [stem '_results.mat']), ...
    'settings', 'trialTable', 'summaryTable', 'resultFiles', 'allSourceFiles');
for k = 1:numel(colors)
    selected = summaryTable(summaryTable.Color == colors(k), :);
    plotOrders(selected, colors(k), settings, outputDirectory, stem);
end
fprintf('保存先: %s\n', outputDirectory);
end

function value = orderMean(power, order, target)
values = power(order == target);
if isempty(values)
    value = NaN;
else
    value = mean(values);
end
end

function plotOrders(summary, color, settings, outputDirectory, stem)
fig = figure('Color', 'w', 'Position', [100 100 1500 700]);
hold on;
series = sortrows(summary, 'ReferenceLuminance_cd_m2');
plot(series.ReferenceLuminance_cd_m2, series.MeanAscending, '--o', ...
    'Color', [0.70 0.70 0.70], 'LineWidth', 1.0, 'MarkerSize', 5, ...
    'DisplayName', 'Ascending mean');
plot(series.ReferenceLuminance_cd_m2, series.MeanDescending, ':s', ...
    'Color', [0.70 0.70 0.70], 'LineWidth', 1.0, 'MarkerSize', 5, ...
    'DisplayName', 'Descending mean');
plot(series.ReferenceLuminance_cd_m2, series.MeanPower, '-o', ...
    'Color', [0 0 0], 'MarkerFaceColor', [0 0 0], 'LineWidth', 1.5, 'MarkerSize', 6, ...
    'DisplayName', 'Mean of both orders');
set(gca, 'XScale', 'log');
xlim([1e-2 1e3]);
grid on;
xlabel('Reference luminance (cd/m^2, log_{10} scale)');
ylabel(sprintf('Mean CWT power (%.2g–%.2g Hz, %.2g–%.2g s)', ...
    settings.frequencyBandHz(1), settings.frequencyBandHz(2), ...
    settings.timeWindowSeconds(1), settings.timeWindowSeconds(2)));
title(sprintf('Sine stimulus pupil power (mean of orders): %s', char(color)));
legend('Location', 'best');
fileStem = fullfile(outputDirectory, [stem '_' char(color)]);
exportgraphics(fig, [fileStem '.png'], 'Resolution', 200);
savefig(fig, [fileStem '.fig']);
end
