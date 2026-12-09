function outputDirectory = pupil_cleaning_dips_core(dataFile, overrides)
% 左右眼ごとに瞳孔径の急激な変化を検出し、異常候補をNaNにします。
% remove_pupil_short_dips から呼び出される共通処理です。

settings.maxInterpolationGapSeconds = 0.5; % 補間の両端となる実測値間の最大時間差
settings.method = 'local_dip';
settings.dipWindowSeconds = 1.0; % 前後それぞれの局所中央値の対象時間（秒）
settings.dipThresholdMM = 0.5;   % 周囲の中央値からの下向き差（mm）
settings.dipMinimumNeighbors = 20; % 中央値の計算に必要な有効点数
settings.dipMaxDurationSeconds = 0.5; % 除去候補として扱う連続区間の最大長
if nargin >= 2 && ~isempty(overrides)
    assert(isstruct(overrides) && isscalar(overrides), '設定はスカラー構造体で指定してください。');
    names = fieldnames(overrides);
    for iSetting = 1:numel(names)
        assert(isfield(settings, names{iSetting}), '不明な設定: %s', names{iSetting});
        settings.(names{iSetting}) = overrides.(names{iSetting});
    end
end
assert(strcmp(settings.method, 'local_dip'), '不明な検出方式です。');
assert(isscalar(settings.dipWindowSeconds) && isfinite(settings.dipWindowSeconds) && settings.dipWindowSeconds > 0 && ...
    isscalar(settings.dipThresholdMM) && isfinite(settings.dipThresholdMM) && settings.dipThresholdMM > 0 && ...
    isscalar(settings.dipMinimumNeighbors) && isfinite(settings.dipMinimumNeighbors) && ...
    settings.dipMinimumNeighbors >= 2 && mod(settings.dipMinimumNeighbors, 1) == 0 && ...
    isscalar(settings.dipMaxDurationSeconds) && isfinite(settings.dipMaxDurationSeconds) && settings.dipMaxDurationSeconds > 0, ...
    '落ち込み検出の設定を確認してください。');

if nargin < 1 || isempty(dataFile)
    [name, folder] = uigetfile('*.mat', '実験データMATファイルを選択', ...
        'MultiSelect', 'on');
    if isequal(name, 0)
        outputDirectory = '';
        return;
    end
    if ischar(name), name = {name}; end
    dataFile = cellfun(@(item) fullfile(folder, item), name, 'UniformOutput', false);
end
if ischar(dataFile)
    dataFiles = {dataFile};
elseif isstring(dataFile)
    dataFiles = cellstr(dataFile(:));
else
    dataFiles = dataFile;
end
assert(iscell(dataFiles) && ~isempty(dataFiles) && ...
    all(cellfun(@(item) ischar(item) || (isstring(item) && isscalar(item)), dataFiles)), ...
    'ファイルパスを1つ以上指定してください。');
dataFiles = cellfun(@char, dataFiles(:), 'UniformOutput', false);
assert(all(cellfun(@isfile, dataFiles)), '指定されたファイルが見つかりません。');

% ファイル名の先頭が同じ被験者の結果を同じフォルダにまとめます。
groupCodes = {};
groupFolders = {};
outputDirectories = cell(size(dataFiles));
for k = 1:numel(dataFiles)
    [folder, name] = fileparts(dataFiles{k});
    if isempty(folder), folder = pwd; end
    parts = strsplit(name, '_');
    code = parts{1};
    assert(~isempty(code), 'ファイル名先頭に被験者コードがありません。');
    index = find(strcmp(groupCodes, code), 1);
    if isempty(index)
        groupCodes{end + 1} = code; %#ok<AGROW>
        suffix = '_pupil_cleaning_dips';
        groupFolders{end + 1} = fullfile(folder, [code suffix]); %#ok<AGROW>
        index = numel(groupCodes);
    end
    outputDirectories{k} = processOneFile(dataFiles{k}, groupFolders{index}, settings);
end
if numel(outputDirectories) == 1
    outputDirectory = outputDirectories{1};
else
    outputDirectory = outputDirectories;
end
end

function outputDirectory = processOneFile(dataFile, outputDirectory, settings)
assert(isfile(dataFile), 'ファイルが見つかりません: %s', dataFile);
data = load(dataFile);
required = {'systemTimeStampUS', 'leftPupilDiameterMM', 'rightPupilDiameterMM'};
assert(isfield(data, 'gazeData') && isstruct(data.gazeData) && ...
    isscalar(data.gazeData) && all(isfield(data.gazeData, required)), ...
    '数値の時刻と左右眼の瞳孔径を含む本番実験MATファイルを選択してください。');
t = double(data.gazeData.systemTimeStampUS(:));
left = double(data.gazeData.leftPupilDiameterMM(:));
right = double(data.gazeData.rightPupilDiameterMM(:));
assert(numel(t) == numel(left) && numel(t) == numel(right) && numel(t) >= 3, ...
    '時刻・左右瞳孔径の配列長が一致しないか、サンプル数が不足しています。');
assert(all(isfinite(t)) && all(diff(t) > 0), ...
    '時刻に欠損・重複・逆転があります。元データを確認してください。');
timeSeconds = (t - t(1)) / 1e6;
[leftClean, leftRejected, leftInfo] = cleanLocalDips(timeSeconds, left, settings);
[rightClean, rightRejected, rightInfo] = cleanLocalDips(timeSeconds, right, settings);

% 元のMATファイルの刺激時刻や設定は維持し、瞳孔径のみ変更して別名で保存します。
data.gazeData.leftPupilDiameterMM = reshape(leftClean, size(data.gazeData.leftPupilDiameterMM));
data.gazeData.rightPupilDiameterMM = reshape(rightClean, size(data.gazeData.rightPupilDiameterMM));
methodDescription = sprintf(['local median - pupil >= %g mm; ' ...
    'window +/- %g s; max candidate run %g s'], settings.dipThresholdMM, ...
    settings.dipWindowSeconds, settings.dipMaxDurationSeconds);
data.pupilSpeedCleaning = struct('settings', settings, 'sourceFile', char(dataFile), ...
    'leftRejected', leftRejected, 'rightRejected', rightRejected, ...
    'leftInfo', leftInfo, 'rightInfo', rightInfo, ...
    'method', methodDescription);

[~, name] = fileparts(dataFile);
assert(~isfile(outputDirectory), '出力フォルダと同じ名前のファイルがあります。');
if ~isfolder(outputDirectory), mkdir(outputDirectory); end
stem = unique_analysis_stem(outputDirectory, name);
save(fullfile(outputDirectory, [stem '_cleaned.mat']), '-struct', 'data', '-v7.3');
[leftInterpolated, leftFilled] = interpolateShortGaps(timeSeconds, leftClean, settings.maxInterpolationGapSeconds);
[rightInterpolated, rightFilled] = interpolateShortGaps(timeSeconds, rightClean, settings.maxInterpolationGapSeconds);
% 補間後に両眼を統合します。片眼だけ有効なら、その眼の値を使います。
bilateralInterpolated = nan(size(leftInterpolated));
bothValid = isfinite(leftInterpolated) & isfinite(rightInterpolated);
leftOnly = isfinite(leftInterpolated) & ~isfinite(rightInterpolated);
rightOnly = ~isfinite(leftInterpolated) & isfinite(rightInterpolated);
bilateralInterpolated(bothValid) = (leftInterpolated(bothValid) + rightInterpolated(bothValid)) / 2;
bilateralInterpolated(leftOnly) = leftInterpolated(leftOnly);
bilateralInterpolated(rightOnly) = rightInterpolated(rightOnly);
% 記録された全サンプル数を分母として、処理の各段階の欠損率を記録します。
missingSummary = makeMissingSummary(left, right, leftClean, rightClean, ...
    leftInterpolated, rightInterpolated, leftFilled, rightFilled);
interpolatedData = data;
interpolatedData.gazeData.leftPupilDiameterMM = reshape(leftInterpolated, size(data.gazeData.leftPupilDiameterMM));
interpolatedData.gazeData.rightPupilDiameterMM = reshape(rightInterpolated, size(data.gazeData.rightPupilDiameterMM));
interpolatedData.pupilSpeedCleaning.leftInterpolated = leftFilled;
interpolatedData.pupilSpeedCleaning.rightInterpolated = rightFilled;
interpolatedData.pupilSpeedCleaning.interpolationMethod = 'linear, bounded gaps only';
interpolatedData.pupilSpeedCleaning.processingStage = 'short_gaps_interpolated';
interpolatedData.pupilSpeedCleaning.missingSummary = missingSummary;
save(fullfile(outputDirectory, [stem '_interpolated.mat']), '-struct', 'interpolatedData', '-v7.3');
writetable(missingSummary, fullfile(outputDirectory, [stem '_missing_summary.csv']));
writematrix(bilateralInterpolated, ...
    fullfile(outputDirectory, [stem '_bilateral_interpolated_pupil.csv']));
diagnostics = table(timeSeconds, left, right, leftClean, rightClean, ...
    leftInterpolated, rightInterpolated, bilateralInterpolated, leftRejected, rightRejected, leftFilled, rightFilled, 'VariableNames', ...
    {'TimeSeconds', 'LeftOriginalMM', 'RightOriginalMM', 'LeftCleanMM', ...
    'RightCleanMM', 'LeftInterpolatedMM', 'RightInterpolatedMM', 'BilateralInterpolatedMM', ...
    'LeftRejected', 'RightRejected', 'LeftInterpolated', 'RightInterpolated'});
writetable(diagnostics, fullfile(outputDirectory, [stem '_cleaning_details.csv']));

% 振動実験のグラフは秒、無振動実験は従来どおり分で表示します。
isOscillationExperiment = (isfield(data, 'trialLog') && ~isempty(data.trialLog) && ...
    isfield(data.trialLog, 'luminanceLevel')) || ...
    (isfield(data, 'cfg') && isstruct(data.cfg) && isfield(data.cfg, 'modulationHz'));
if isOscillationExperiment
    timeDivisor = 1;
    timeLabel = 'Time (s)';
else
    timeDivisor = 60;
    timeLabel = 'Time (min)';
end
figureHandle = figure('Color', 'w', 'Name', ['Pupil outliers: ' settings.method], ...
    'Position', [100 100 1600 800]);
drawEye(2, 1, timeSeconds, left, leftInterpolated, leftRejected, leftFilled, 'Left pupil', timeDivisor, timeLabel);
drawEye(2, 2, timeSeconds, right, rightInterpolated, rightRejected, rightFilled, 'Right pupil', timeDivisor, timeLabel);
exportgraphics(figureHandle, fullfile(outputDirectory, [stem '_cleaning_check.png']), ...
    'Resolution', 200);
savefig(figureHandle, fullfile(outputDirectory, [stem '_cleaning_check.fig']));
% 元波形や除外マーカーを重ねず、補間後の左右眼だけを別図に表示します。
interpolatedFigure = figure('Color', 'w', 'Name', ['Interpolated pupils: ' name], ...
    'Position', [100 100 1600 800]);
drawInterpolatedEye(2, 1, timeSeconds, leftInterpolated, 'Left pupil', settings.maxInterpolationGapSeconds, timeDivisor, timeLabel);
drawInterpolatedEye(2, 2, timeSeconds, rightInterpolated, 'Right pupil', settings.maxInterpolationGapSeconds, timeDivisor, timeLabel);
exportgraphics(interpolatedFigure, fullfile(outputDirectory, [stem '_interpolated_pupil.png']), ...
    'Resolution', 200);
savefig(interpolatedFigure, fullfile(outputDirectory, [stem '_interpolated_pupil.fig']));
% 補間後に左右眼を統合した波形も、別の図として表示・保存します。
bilateralFigure = figure('Color', 'w', 'Name', ['Interpolated bilateral pupil: ' name], ...
    'Position', [100 100 1600 700]);
drawInterpolatedEye(1, 1, timeSeconds, bilateralInterpolated, ...
    'Bilateral pupil', settings.maxInterpolationGapSeconds, timeDivisor, timeLabel);
exportgraphics(bilateralFigure, fullfile(outputDirectory, [stem '_bilateral_interpolated_pupil.png']), ...
    'Resolution', 200);
savefig(bilateralFigure, fullfile(outputDirectory, [stem '_bilateral_interpolated_pupil.fig']));
fprintf('左眼: %d点、右眼: %d点を急変候補として除去しました。\n', ...
    nnz(leftRejected), nnz(rightRejected));
fprintf('補間点数: 左眼 %d点、右眼 %d点。両眼とも欠損する点: %d点。\n', ...
    nnz(leftFilled), nnz(rightFilled), nnz(~isfinite(leftInterpolated) & ~isfinite(rightInterpolated)));
fprintf('欠損率の集計（%%、分母は記録されたサンプル数）:\n');
disp(missingSummary);
fprintf('保存先: %s\n', outputDirectory);
end

function summary = makeMissingSummary(left, right, leftClean, rightClean, leftAfter, rightAfter, leftFilled, rightFilled)
% 両眼統合は、両眼とも無効な場合のみ欠損とします。
n = numel(left);
original = [~isfinite(left), ~isfinite(right), ~isfinite(left) & ~isfinite(right)];
afterRemoval = [~isfinite(leftClean), ~isfinite(rightClean), ...
    ~isfinite(leftClean) & ~isfinite(rightClean)];
afterInterpolation = [~isfinite(leftAfter), ~isfinite(rightAfter), ...
    ~isfinite(leftAfter) & ~isfinite(rightAfter)];
% 両眼統合では片眼だけの補間値を平均に使う場合も補間値を使用したと数えます。
usesInterpolated = [leftFilled, rightFilled, leftFilled | rightFilled];
originalCount = sum(original, 1)';
removedCount = sum(afterRemoval & ~original, 1)';
removalCount = sum(afterRemoval, 1)';
recoveredCount = sum(afterRemoval & ~afterInterpolation, 1)';
interpolationCount = sum(afterInterpolation, 1)';
usedCount = sum(usesInterpolated, 1)';
scope = ["Left"; "Right"; "Bilateral"];
sampleCount = repmat(n, 3, 1);
summary = table(scope, sampleCount, originalCount, originalCount / n * 100, ...
    removedCount, removalCount, removalCount / n * 100, recoveredCount, ...
    interpolationCount, interpolationCount / n * 100, usedCount, usedCount / n * 100, ...
    'VariableNames', {'Eye', 'RecordedSamples', 'OriginalMissingCount', 'OriginalMissingPercent', ...
    'NewMissingFromRemoval', 'MissingAfterRemovalCount', 'MissingAfterRemovalPercent', ...
    'RecoveredByInterpolation', 'MissingAfterInterpolationCount', 'MissingAfterInterpolationPercent', ...
    'SamplesUsingInterpolatedValue', 'SamplesUsingInterpolatedPercent'});
end

function drawInterpolatedEye(rows, index, timeSeconds, pupil, label, maxGapSeconds, timeDivisor, timeLabel)
% 記録サンプル自体がない長い時間間隔では線をつなぎません。
gapAfter = [diff(timeSeconds) > maxGapSeconds; false];
positions = (1:numel(timeSeconds))' + [0; cumsum(gapAfter(1:end-1))];
plotTime = nan(numel(timeSeconds) + nnz(gapAfter), 1);
plotPupil = nan(size(plotTime));
plotTime(positions) = timeSeconds / timeDivisor;
plotPupil(positions) = pupil;
subplot(rows, 1, index);
plot(plotTime, plotPupil, 'b-', 'LineWidth', 1);
if timeDivisor == 1
    setThirtySecondTicks(timeSeconds);
end
grid on;
xlabel(timeLabel);
ylabel('Pupil diameter (mm)');
title([label ' - after interpolation']);
end

function [result, filled] = interpolateShortGaps(timeSeconds, pupil, maxGapSeconds)
% 連続する欠損の両端が有効で、その実測値間が指定秒数以下の場合のみ線形補間します。
result = pupil;
filled = false(size(pupil));
missing = ~isfinite(pupil);
edges = diff([false; missing; false]);
starts = find(edges == 1);
ends = find(edges == -1) - 1;
for k = 1:numel(starts)
    a = starts(k) - 1;
    b = ends(k) + 1;
    if a < 1 || b > numel(pupil) || timeSeconds(b) - timeSeconds(a) > maxGapSeconds
        continue;
    end
    indices = starts(k):ends(k);
    result(indices) = interp1(timeSeconds([a b]), pupil([a b]), timeSeconds(indices), 'linear');
    filled(indices) = true;
end
end

function [clean, rejected, info] = cleanLocalDips(timeSeconds, pupil, settings)
% 前後の局所中央値より短時間大きく低下した点を、左右眼で別々に検出します。
% 記録の時刻を用い、判定対象自体・欠損値を中央値から除きます。
n = numel(pupil);
baseline = nan(n, 1);
neighborCount = zeros(n, 1);
candidate = false(n, 1);
left = 1;
right = 0;
for i = 1:n
    while left <= n && timeSeconds(left) < timeSeconds(i) - settings.dipWindowSeconds
        left = left + 1;
    end
    while right < n && timeSeconds(right + 1) <= timeSeconds(i) + settings.dipWindowSeconds
        right = right + 1;
    end
    if ~isfinite(pupil(i)), continue; end
    neighbors = [left:i-1, i+1:right];
    values = pupil(neighbors);
    values = values(isfinite(values));
    neighborCount(i) = numel(values);
    if numel(values) >= settings.dipMinimumNeighbors
        baseline(i) = median(values);
        candidate(i) = baseline(i) - pupil(i) >= settings.dipThresholdMM;
    end
end
rejected = false(n, 1);
edges = diff([false; candidate; false]);
starts = find(edges == 1);
ends = find(edges == -1) - 1;
for k = 1:numel(starts)
    a = starts(k);
    b = ends(k);
    % 隣接する記録時刻も含め、保守的に候補区間の長さを見積もります。
    duration = timeSeconds(min(n, b + 1)) - timeSeconds(max(1, a - 1));
    if duration <= settings.dipMaxDurationSeconds
        rejected(a:b) = true;
    end
end
clean = pupil;
clean(rejected) = NaN;
info = struct('localMedianMM', baseline, 'localNeighborCount', neighborCount, ...
    'candidateMask', candidate, 'longCandidateSamples', nnz(candidate & ~rejected), ...
    'unassessedSamples', nnz(isfinite(pupil) & ~isfinite(baseline)));
end

function drawEye(rows, index, timeSeconds, raw, clean, rejected, filled, label, timeDivisor, timeLabel)
subplot(rows, 1, index);
plot(timeSeconds / timeDivisor, raw, '-', 'Color', [0.7 0.7 0.7]);
hold on;
plot(timeSeconds / timeDivisor, clean, 'b-');
plot(timeSeconds(rejected) / timeDivisor, raw(rejected), 'r.', 'MarkerSize', 7);
plot(timeSeconds(filled) / timeDivisor, clean(filled), '.', 'Color', [0.90 0.50 0.00], 'MarkerSize', 7);
if timeDivisor == 1
    setThirtySecondTicks(timeSeconds);
end
grid on;
xlabel(timeLabel);
ylabel('Pupil diameter (mm)');
title(label);
legend({'Original', 'After interpolation', 'Rejected', 'Interpolated samples'}, ...
    'Location', 'best');
end

function setThirtySecondTicks(timeSeconds)
% 記録開始の0秒を起点に、横軸の目盛りを30秒ごとに設定します。
endSeconds = max(timeSeconds(isfinite(timeSeconds)));
xticks(0:30:ceil(endSeconds / 30) * 30);
end
