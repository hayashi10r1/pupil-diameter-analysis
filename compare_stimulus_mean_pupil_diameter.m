function outputDirectory = compare_stimulus_mean_pupil_diameter(sessionFiles)
% 刺激ごとの平均瞳孔径を比較します。
% 各刺激提示後5〜40秒の瞳孔径を平均し、輝度の昇順で棒グラフにします。
%
% 使用方法:
%   compare_stimulus_mean_pupil_diameter
%   compare_stimulus_mean_pupil_diameter('C:\path\to\session1.mat')
%   compare_stimulus_mean_pupil_diameter({'C:\path\to\session1.mat', ...
%       'C:\path\to\session2.mat'})

settings.timeWindowSeconds = [5 40];
settings.showFigure = true;
luminanceLUT = loadLuminanceLUT();

if nargin < 1 || isempty(sessionFiles)
    sessionFiles = selectSessionFiles();
    if isempty(sessionFiles)
        outputDirectory = '';
        return;
    end
end
sessionFiles = normalizeFileList(sessionFiles);
assert(~isempty(sessionFiles) && all(cellfun(@isfile, sessionFiles)), ...
    '生データMATファイルを1件以上指定してください。');

outputDirectory = make_subject_analysis_folder(sessionFiles, 'mean_pupil_diameter');

sessionTables = cell(numel(sessionFiles), 1);
for iSession = 1:numel(sessionFiles)
    sessionTables{iSession} = extractSessionPupilDiameter( ...
        sessionFiles{iSession}, iSession, settings, luminanceLUT);
end
trialTable = vertcat(sessionTables{:});
assert(~isempty(trialTable), '有効な刺激時間窓が見つかりません。');

summaryTable = summarizeByColor(trialTable);
[~, sourceName] = fileparts(sessionFiles{1});
outputStem = [sourceName '_mean_pupil_diameter'];
write_analysis_sources(outputDirectory, outputStem, sessionFiles);
writetable(trialTable, fullfile(outputDirectory, ...
    [outputStem '_by_trial.csv']));
writetable(summaryTable, fullfile(outputDirectory, ...
    [outputStem '_by_color.csv']));
saveComparisonFigure(trialTable, summaryTable, settings, outputDirectory, outputStem);
save(fullfile(outputDirectory, [outputStem '_results.mat']), ...
    'settings', 'trialTable', 'summaryTable', 'sessionFiles');
disp(summaryTable);
fprintf('平均瞳孔径の比較結果を保存しました:\n%s\n', outputDirectory);
end

function trialTable = extractSessionPupilDiameter(sessionFile, sessionNumber, settings, luminanceLUT)
data = load(sessionFile, 'gazeData', 'trialLog', 'metadata');
assert(isfield(data, 'gazeData') && isfield(data, 'trialLog') && ...
    ~isempty(data.trialLog), '瞳孔データまたは試行ログがありません: %s', sessionFile);
assert(~isfield(data.trialLog, 'luminanceLevel'), ...
    'この5〜40秒の解析は無振動実験用です。振動実験には使用できません。');
[timestampsUS, pupilMM] = bilateralPupilSeries(data.gazeData);
firstTimestampUS = timestampsUS(find(isfinite(timestampsUS), 1, 'first'));
assert(~isempty(firstTimestampUS), '有効な時刻情報がありません: %s', sessionFile);
sampleTimeSeconds = (timestampsUS - firstTimestampUS) ./ 1e6;

nTrials = numel(data.trialLog);
trialNumber = zeros(nTrials, 1);
rgb = zeros(nTrials, 3);
meanPupilDiameterMM = nan(nTrials, 1);
usedPupilSamples = zeros(nTrials, 1);
luminanceCdM2 = nan(nTrials, 1);
for iTrial = 1:nTrials
    trial = data.trialLog(iTrial);
    rgb(iTrial, :) = getTrialColorRGB(trial);
    onsetSeconds = stimulusOnsetSeconds(trial, data.metadata, firstTimestampUS);
    relativeTime = sampleTimeSeconds - onsetSeconds;
    pupilWindow = pupilMM(relativeTime >= settings.timeWindowSeconds(1) & ...
        relativeTime <= settings.timeWindowSeconds(2));
    assert(~isempty(pupilWindow), '指定時間窓の瞳孔データがありません。');
    meanPupilDiameterMM(iTrial) = mean(pupilWindow, 'omitnan');
    usedPupilSamples(iTrial) = nnz(isfinite(pupilWindow));
    trialNumber(iTrial) = getTrialNumber(trial, iTrial);
    luminanceCdM2(iTrial) = lookupLuminance(rgb(iTrial, :), luminanceLUT);
end

trialTable = table(repmat(sessionNumber, nTrials, 1), trialNumber, ...
    rgb(:, 1), rgb(:, 2), rgb(:, 3), luminanceCdM2, meanPupilDiameterMM, ...
    usedPupilSamples, 'VariableNames', {'Session', 'Trial', 'RedDigit', ...
    'GreenDigit', 'BlueDigit', 'Luminance_cd_m2', ...
    'MeanPupilDiameterMM_5to40s', 'UsedPupilSamples'});
end

function onsetSeconds = stimulusOnsetSeconds(trial, metadata, firstTimestampUS)
% Tobii時刻を優先し、古いデータではPsychtoolbox時刻を使います。
if isfield(trial, 'tobiiSystemOnsetUS') && isfinite(trial.tobiiSystemOnsetUS)
    onsetSeconds = (double(trial.tobiiSystemOnsetUS) - firstTimestampUS) ./ 1e6;
else
    assert(isfield(trial, 'stimulusOnsetPTB') && isfield(metadata, 'recordingStartPTB') && ...
        isfinite(metadata.recordingStartPTB), '刺激オンセット時刻がありません。');
    onsetSeconds = double(trial.stimulusOnsetPTB) - double(metadata.recordingStartPTB);
end
end

function [timestampsUS, pupilMM] = bilateralPupilSeries(gazeData)
required = {'systemTimeStampUS', 'leftPupilDiameterMM', 'rightPupilDiameterMM'};
assert(isstruct(gazeData) && all(isfield(gazeData, required)), ...
    'gazeData に数値の瞳孔時系列がありません。本番モードのデータを使用してください。');
timestampsUS = double(gazeData.systemTimeStampUS(:));
leftPupilMM = double(gazeData.leftPupilDiameterMM(:));
rightPupilMM = double(gazeData.rightPupilDiameterMM(:));
assert(numel(timestampsUS) == numel(leftPupilMM) && ...
    numel(timestampsUS) == numel(rightPupilMM), '瞳孔径と時刻情報の配列長が一致しません。');

% 両眼が有効なら平均値、片眼のみ有効ならその片眼の値を使います。
pupilMM = leftPupilMM;
bothValid = isfinite(leftPupilMM) & isfinite(rightPupilMM);
rightOnly = ~isfinite(leftPupilMM) & isfinite(rightPupilMM);
pupilMM(bothValid) = mean([leftPupilMM(bothValid), rightPupilMM(bothValid)], 2);
pupilMM(rightOnly) = rightPupilMM(rightOnly);
end

function summaryTable = summarizeByColor(trialTable)
rgbLabel = compose('RGB [%d %d %d]', trialTable.RedDigit, ...
    trialTable.GreenDigit, trialTable.BlueDigit);
[uniqueLabels, ~, groupIndex] = unique(rgbLabel, 'stable');
nColors = numel(uniqueLabels);
redDigit = zeros(nColors, 1);
greenDigit = zeros(nColors, 1);
blueDigit = zeros(nColors, 1);
nObservations = zeros(nColors, 1);
meanPupilDiameterMM = nan(nColors, 1);
standardDeviation = nan(nColors, 1);
standardError = nan(nColors, 1);
luminanceCdM2 = nan(nColors, 1);
for iColor = 1:nColors
    rows = groupIndex == iColor;
    values = trialTable.MeanPupilDiameterMM_5to40s(rows);
    values = values(isfinite(values));
    redDigit(iColor) = trialTable.RedDigit(find(rows, 1, 'first'));
    greenDigit(iColor) = trialTable.GreenDigit(find(rows, 1, 'first'));
    blueDigit(iColor) = trialTable.BlueDigit(find(rows, 1, 'first'));
    luminanceCdM2(iColor) = mean(trialTable.Luminance_cd_m2(rows), 'omitnan');
    nObservations(iColor) = numel(values);
    meanPupilDiameterMM(iColor) = mean(values, 'omitnan');
    standardDeviation(iColor) = std(values, 'omitnan');
    standardError(iColor) = standardDeviation(iColor) ./ sqrt(nObservations(iColor));
end
summaryTable = table(redDigit, greenDigit, blueDigit, luminanceCdM2, nObservations, ...
    meanPupilDiameterMM, standardDeviation, standardError, ...
    'VariableNames', {'RedDigit', 'GreenDigit', 'BlueDigit', ...
    'Luminance_cd_m2', 'N', 'MeanPupilDiameterMM_5to40s', 'SD', 'SEM'});
summaryTable = sortByLuminance(summaryTable);
end

function sortedTable = sortByLuminance(summaryTable)
% 輝度の昇順に並べ、LUTにない刺激は最後に配置します。
rgb = [summaryTable.RedDigit, summaryTable.GreenDigit, summaryTable.BlueDigit];
luminanceForSort = summaryTable.Luminance_cd_m2;
luminanceForSort(~isfinite(luminanceForSort)) = Inf;
[~, order] = sortrows([luminanceForSort, rgb], [1 2 3 4]);
sortedTable = summaryTable(order, :);
end

function saveComparisonFigure(trialTable, summaryTable, settings, outputDirectory, outputStem)
visibility = 'off';
if settings.showFigure
    visibility = 'on';
end
figureHandle = figure('Color', 'w', 'Visible', visibility, ...
    'Position', [100 100 1800 750]);
nColors = height(summaryTable);
x = 1:nColors;
bar(x, summaryTable.MeanPupilDiameterMM_5to40s, ...
    'FaceColor', [0.72 0.72 0.72], 'EdgeColor', [0.1 0.1 0.1], ...
    'LineWidth', 1.2);
hold on;
for iColor = 1:nColors
    rows = trialTable.RedDigit == summaryTable.RedDigit(iColor) & ...
        trialTable.GreenDigit == summaryTable.GreenDigit(iColor) & ...
        trialTable.BlueDigit == summaryTable.BlueDigit(iColor);
    values = trialTable.MeanPupilDiameterMM_5to40s(rows);
    values = values(isfinite(values));
    if numel(values) <= 1
        offsets = 0;
    else
        offsets = linspace(-0.14, 0.14, numel(values));
    end
    scatter(iColor + offsets, values, 32, 'k', 'filled', 'MarkerFaceAlpha', 0.65);
end
grid on;
xlim([0.4 nColors + 0.6]);
xticks(x);
xticklabels(compose('%.1f cd/m^2', summaryTable.Luminance_cd_m2));
xtickangle(45);
xlabel('Stimulus luminance (cd/m^2)');
ylabel('Mean pupil diameter (mm, 5-40 s)');
title('Comparison of mean pupil diameter by stimulus');
exportgraphics(figureHandle, fullfile(outputDirectory, ...
    [outputStem '_comparison.png']), 'Resolution', 200);
savefig(figureHandle, fullfile(outputDirectory, ...
    [outputStem '_comparison.fig']));
if ~settings.showFigure
    close(figureHandle);
end
end

function colorRGB = getTrialColorRGB(trial)
if isfield(trial, 'colorRGB')
    colorRGB = double(trial.colorRGB);
elseif isfield(trial, 'colourRGB')
    % colorRGBへの名称変更前に保存したデータとの互換処理です。
    colorRGB = double(trial.colourRGB);
else
    error('CompareStimulusMeanPupilDiameter:ColorNotFound', ...
        'trialLog に colorRGB がありません。');
end
end

function trialNumber = getTrialNumber(trial, fallbackNumber)
if isfield(trial, 'trial') && isfinite(trial.trial)
    trialNumber = double(trial.trial);
else
    trialNumber = fallbackNumber;
end
end

function luminanceLUT = loadLuminanceLUT()
% プロジェクト内のSpecbos RGB-輝度対応表を読み込みます。
projectFolder = fileparts(mfilename('fullpath'));
calibrationFiles = dir(fullfile(projectFolder, 'SpecbosData-*.mat'));
assert(numel(calibrationFiles) == 1, ...
    ['compare_stimulus_mean_pupil_diameter.m と同じフォルダに ', ...
     'SpecbosData-*.mat を1つだけ置いてください。']);
calibrationFile = fullfile(calibrationFiles.folder, calibrationFiles.name);
calibrationData = load(calibrationFile, 'iRGB', 'Luminance');
assert(isfield(calibrationData, 'iRGB') && isfield(calibrationData, 'Luminance'), ...
    'Specbosの校正ファイルには iRGB と Luminance が必要です。');
luminanceLUT = struct('RGB', double(calibrationData.iRGB), ...
    'LuminanceCdM2', double(calibrationData.Luminance(:)));
assert(size(luminanceLUT.RGB, 2) == 3 && ...
    size(luminanceLUT.RGB, 1) == numel(luminanceLUT.LuminanceCdM2), ...
    'Specbos校正ファイル内の iRGB または Luminance の次元が不正です。');
end

function luminanceCdM2 = lookupLuminance(colorRGB, luminanceLUT)
matches = all(luminanceLUT.RGB == colorRGB, 2);
if any(matches)
    luminanceCdM2 = mean(luminanceLUT.LuminanceCdM2(matches), 'omitnan');
else
    luminanceCdM2 = NaN;
    warning('CompareStimulusMeanPupilDiameter:RGBNotInLUT', ...
        'Specbos LUT に RGB [%d %d %d] がありません。', colorRGB);
end
end

function sessionFiles = selectSessionFiles()
% 解析対象の実験MATファイルを1件以上選択します。
[fileNames, folderName] = uigetfile({'*.mat', 'MATLABデータ (*.mat)'}, ...
    '平均瞳孔径を比較する実験MATファイルを選択（1件以上）', pwd, ...
    'MultiSelect', 'on');
if isequal(fileNames, 0)
    sessionFiles = {};
    return;
end
if ischar(fileNames)
    fileNames = {fileNames};
end
sessionFiles = cellfun(@(name) fullfile(folderName, name), fileNames, ...
    'UniformOutput', false);
end

function sessionFiles = normalizeFileList(sessionFiles)
if ischar(sessionFiles)
    sessionFiles = {sessionFiles};
elseif isstring(sessionFiles)
    sessionFiles = cellstr(sessionFiles);
end
assert(iscell(sessionFiles), ...
    'sessionFiles はMATファイルのパスを格納したセル配列にしてください。');
sessionFiles = cellfun(@char, sessionFiles, 'UniformOutput', false);
sessionFiles = reshape(sessionFiles, 1, []);
end
