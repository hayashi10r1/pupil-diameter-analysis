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
interpolatedData = data;
interpolatedData.gazeData.leftPupilDiameterMM = reshape(leftInterpolated, size(data.gazeData.leftPupilDiameterMM));
interpolatedData.gazeData.rightPupilDiameterMM = reshape(rightInterpolated, size(data.gazeData.rightPupilDiameterMM));
interpolatedData.pupilSpeedCleaning.leftInterpolated = leftFilled;
interpolatedData.pupilSpeedCleaning.rightInterpolated = rightFilled;
interpolatedData.pupilSpeedCleaning.interpolationMethod = 'linear, bounded gaps only';
interpolatedData.pupilSpeedCleaning.processingStage = 'short_gaps_interpolated';
save(fullfile(outputDirectory, [stem '_interpolated.mat']), '-struct', 'interpolatedData', '-v7.3');
diagnostics = table(timeSeconds, left, right, leftClean, rightClean, ...
    leftInterpolated, rightInterpolated, leftRejected, rightRejected, leftFilled, rightFilled, 'VariableNames', ...
    {'TimeSeconds', 'LeftOriginalMM', 'RightOriginalMM', 'LeftCleanMM', ...
    'RightCleanMM', 'LeftInterpolatedMM', 'RightInterpolatedMM', ...
    'LeftRejected', 'RightRejected', 'LeftInterpolated', 'RightInterpolated'});
writetable(diagnostics, fullfile(outputDirectory, [stem '_cleaning_details.csv']));

figureHandle = figure('Color', 'w', 'Name', ['Pupil outliers: ' settings.method], ...
    'Position', [100 100 1600 800]);
drawEye(2, 1, timeSeconds, left, leftInterpolated, leftRejected, leftFilled, 'Left pupil', settings.maxInterpolationGapSeconds);
drawEye(2, 2, timeSeconds, right, rightInterpolated, rightRejected, rightFilled, 'Right pupil', settings.maxInterpolationGapSeconds);
exportgraphics(figureHandle, fullfile(outputDirectory, [stem '_cleaning_check.png']), ...
    'Resolution', 200);
savefig(figureHandle, fullfile(outputDirectory, [stem '_cleaning_check.fig']));
% 元波形や除外マーカーを重ねず、補間後の左右眼だけを別図に表示します。
interpolatedFigure = figure('Color', 'w', 'Name', ['Interpolated pupils: ' name], ...
    'Position', [100 100 1600 800]);
drawInterpolatedEye(2, 1, timeSeconds, leftInterpolated, 'Left pupil', settings.maxInterpolationGapSeconds);
drawInterpolatedEye(2, 2, timeSeconds, rightInterpolated, 'Right pupil', settings.maxInterpolationGapSeconds);
exportgraphics(interpolatedFigure, fullfile(outputDirectory, [stem '_interpolated_pupil.png']), ...
    'Resolution', 200);
savefig(interpolatedFigure, fullfile(outputDirectory, [stem '_interpolated_pupil.fig']));
fprintf('左眼: %d点、右眼: %d点を急変候補として除去しました。\n', ...
    nnz(leftRejected), nnz(rightRejected));
fprintf('補間点数: 左眼 %d点、右眼 %d点。両眼とも欠損する点: %d点。\n', ...
    nnz(leftFilled), nnz(rightFilled), nnz(~isfinite(leftInterpolated) & ~isfinite(rightInterpolated)));
if any(~isfinite(leftInterpolated) & ~isfinite(rightInterpolated)) || ...
        any(diff(timeSeconds) > settings.maxInterpolationGapSeconds)
    warning('PupilCleaning:IncompleteForWavelets', ...
        ['両眼欠損または長い記録間隔が残っています。ウェーブレット解析では確認用として' ...
         '補完されるため、確認図とCSVでデータを確認してください。']);
end
fprintf('保存先: %s\n', outputDirectory);
end

function drawInterpolatedEye(rows, index, timeSeconds, pupil, label, maxGapSeconds)
% 記録サンプル自体がない長い時間間隔では線をつなぎません。
gapAfter = [diff(timeSeconds) > maxGapSeconds; false];
positions = (1:numel(timeSeconds))' + [0; cumsum(gapAfter(1:end-1))];
plotTime = nan(numel(timeSeconds) + nnz(gapAfter), 1);
plotPupil = nan(size(plotTime));
plotTime(positions) = timeSeconds / 60;
plotPupil(positions) = pupil;
subplot(rows, 1, index);
plot(plotTime, plotPupil, 'b-', 'LineWidth', 1);
grid on;
xlabel('Time (min)');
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

function drawEye(rows, index, timeSeconds, raw, clean, rejected, filled, label, maxGapSeconds)
subplot(rows, 1, index);
plot(timeSeconds / 60, raw, '-', 'Color', [0.7 0.7 0.7]);
hold on;
plot(timeSeconds / 60, clean, 'b-');
plot(timeSeconds(rejected) / 60, raw(rejected), 'r.', 'MarkerSize', 7);
plot(timeSeconds(filled) / 60, clean(filled), '.', 'Color', [0.90 0.50 0.00], 'MarkerSize', 7);
% 補間後も欠損する区間と、サンプル自体の時間間隔が長い区間を示します。
% セッション全体を表示しても見えるよう、範囲だけでなく中央にも線を引きます。
missing = ~isfinite(clean);
edges = diff([false; missing; false]);
starts = find(edges == 1);
ends = find(edges == -1) - 1;
gapStarts = timeSeconds(starts);
gapEnds = timeSeconds(ends);
longTimeGaps = find(diff(timeSeconds) > maxGapSeconds);
gapStarts = [gapStarts; timeSeconds(longTimeGaps)];
gapEnds = [gapEnds; timeSeconds(longTimeGaps + 1)];
for k = 1:numel(gapStarts)
    if gapEnds(k) > gapStarts(k)
        xregion(gapStarts(k) / 60, gapEnds(k) / 60, ...
            'FaceColor', [0.8 0 0.7], 'FaceAlpha', 0.15, ...
            'HandleVisibility', 'off');
    end
    xline((gapStarts(k) + gapEnds(k)) / 120, '-', ...
        'Color', [0.8 0 0.7], 'LineWidth', 1.2, 'HandleVisibility', 'off');
end
plot(NaN, NaN, '-', 'Color', [0.8 0 0.7], 'LineWidth', 1.2);
grid on;
xlabel('Time (min)');
ylabel('Pupil diameter (mm)');
title(label);
legend({'Original', 'After interpolation', 'Rejected', 'Interpolated samples', ...
    'Unfilled gap / missing timestamps'}, ...
    'Location', 'best');
end
