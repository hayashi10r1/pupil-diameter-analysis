function outputDirectory = plot_pupil_timeseries(dataFile)
% 瞳孔径の時系列図と左右眼の瞳孔径CSVを同じフォルダに出力します。
%
% Usage:
%   plot_pupil_timeseries
%   plot_pupil_timeseries('C:\path\to\recording.mat')
%   plot_pupil_timeseries({'C:\path\to\session1.mat', 'C:\path\to\session2.mat'})
%
% The file must contain the `gazeData` structure saved by
% run_color_pupil_experiment.m.

if nargin < 1 || isempty(dataFile)
    startFolder = fullfile(pwd, 'data');
    if ~isfolder(startFolder)
        startFolder = pwd;
    end
    [fileName, folderName] = uigetfile({'*.mat', 'MATLAB data files (*.mat)'}, ...
        'Select experiment data files', startFolder, 'MultiSelect', 'on');
    if isequal(fileName, 0)
        outputDirectory = '';
        return;
    end
    if ischar(fileName)
        fileName = {fileName};
    end
    dataFile = cellfun(@(name) fullfile(folderName, name), fileName, ...
        'UniformOutput', false);
end

if ischar(dataFile)
    dataFiles = {dataFile};
elseif isstring(dataFile)
    dataFiles = cellstr(dataFile(:));
else
    dataFiles = dataFile;
end
assert(iscell(dataFiles) && ~isempty(dataFiles) && ...
    all(cellfun(@(path) ischar(path) || (isstring(path) && isscalar(path)), dataFiles)), ...
    'ファイルパスを1つ以上指定してください。');
dataFiles = cellfun(@char, dataFiles(:), 'UniformOutput', false);
assert(all(cellfun(@isfile, dataFiles)), '指定されたファイルが見つかりません。');

% ファイル名先頭（最初のアンダースコアより前）を被験者コードとして照合します。
fileCodes = cell(size(dataFiles));
for iFile = 1:numel(dataFiles)
    [~, name] = fileparts(dataFiles{iFile});
    parts = strsplit(name, '_');
    fileCodes{iFile} = parts{1};
end
if numel(unique(fileCodes)) > 1
    message = sprintf(['選択したファイルの先頭の被験者コードが異なります。\n\n%s\n\n' ...
        'このまま処理を続けますか？'], strjoin(unique(fileCodes, 'stable'), ', '));
    answer = questdlg(message, '被験者コードの確認', '続行', 'キャンセル', 'キャンセル');
    if ~strcmp(answer, '続行')
        outputDirectory = '';
        return;
    end
end
outputDirectories = cell(size(dataFiles));
groupCodes = {};
groupDirectories = {};
for iFile = 1:numel(dataFiles)
    groupIndex = find(strcmp(groupCodes, fileCodes{iFile}), 1);
    if isempty(groupIndex)
        [sourceFolder, ~] = fileparts(dataFiles{iFile});
        if isempty(sourceFolder), sourceFolder = pwd; end
        folderStem = sprintf('%s_pupildiameter', fileCodes{iFile});
        groupDirectory = fullfile(sourceFolder, folderStem);
        assert(~isfile(groupDirectory), '出力先と同じ名前のファイルが存在します: %s', groupDirectory);
        groupCodes{end + 1} = fileCodes{iFile}; %#ok<AGROW>
        groupDirectories{end + 1} = groupDirectory; %#ok<AGROW>
        groupIndex = numel(groupCodes);
    end
    outputDirectories{iFile} = processOneFile(dataFiles{iFile}, groupDirectories{groupIndex});
end
if numel(outputDirectories) == 1
    outputDirectory = outputDirectories{1};
else
    outputDirectory = outputDirectories;
end
end

function outputDirectory = processOneFile(dataFile, outputDirectory)
assert(isfile(dataFile), 'Data file not found: %s', dataFile);
loadedData = load(dataFile, 'gazeData', 'metadata', 'cfg', 'trialLog');
assert(isfield(loadedData, 'gazeData'), ...
    'The selected file does not contain gazeData.');

gazeData = loadedData.gazeData;
[timestampsUS, leftPupilMM, rightPupilMM] = extractPupilData(gazeData);
assert(numel(timestampsUS) == numel(leftPupilMM) && ...
    numel(timestampsUS) == numel(rightPupilMM), ...
    'Timestamp and pupil-diameter arrays must have the same length.');
assert(~isempty(timestampsUS), '瞳孔データが空です。本番モードのデータを選択してください。');

validTime = isfinite(timestampsUS);
assert(any(validTime), 'No valid timestamps were found.');
timeSeconds = (timestampsUS - timestampsUS(find(validTime, 1, 'first'))) ./ 1e6;
% 振動実験は秒、それ以外は従来どおり分で表示します。
isOscillationExperiment = (isfield(loadedData, 'trialLog') && ...
    ~isempty(loadedData.trialLog) && isfield(loadedData.trialLog, 'luminanceLevel')) || ...
    (isfield(loadedData, 'cfg') && isstruct(loadedData.cfg) && ...
    isfield(loadedData.cfg, 'modulationHz'));
if isOscillationExperiment
    plotTime = timeSeconds;
    timeLabel = 'Time (s)';
else
    plotTime = timeSeconds / 60;
    timeLabel = 'Time (min)';
end

% 他の解析と同じく、両眼が有効なら平均し、片眼だけ有効ならその値を使います。
pupilMM = leftPupilMM;
bothValid = isfinite(leftPupilMM) & isfinite(rightPupilMM);
rightOnly = ~isfinite(leftPupilMM) & isfinite(rightPupilMM);
pupilMM(bothValid) = mean([leftPupilMM(bothValid), rightPupilMM(bothValid)], 2);
pupilMM(rightOnly) = rightPupilMM(rightOnly);

[~, shortName, extension] = fileparts(dataFile);
if ~isfolder(outputDirectory)
    mkdir(outputDirectory);
end
% 元データ名を出力名に残し、同名記録があれば番号を付けます。
outputStem = shortName;
suffix = 2;
while isfile(fullfile(outputDirectory, [outputStem '_pupil_diameter.csv'])) || ...
        isfile(fullfile(outputDirectory, [outputStem '_bilateral_pupil_diameter.csv'])) || ...
        isfile(fullfile(outputDirectory, [outputStem '_pupil_timeseries.png'])) || ...
        isfile(fullfile(outputDirectory, [outputStem '_pupil_timeseries.fig']))
    outputStem = sprintf('%s_%02d', shortName, suffix);
    suffix = suffix + 1;
end
% 既存の書き出しと同じく、CSVは左眼・右眼の2列です。
writematrix([leftPupilMM, rightPupilMM], ...
    fullfile(outputDirectory, [outputStem '_pupil_diameter.csv']));
% グラフと同じ両眼データを、各サンプルにつき1行で保存します。
writematrix(pupilMM, fullfile(outputDirectory, [outputStem '_bilateral_pupil_diameter.csv']));
figureHandle = figure('Color', 'w', 'Name', ['Pupil time series: ' shortName], ...
    'Position', [100 100 1600 700]);
plot(plotTime, pupilMM, '-', 'Color', [0.85 0.25 0.15], 'LineWidth', 1);
if isOscillationExperiment
    xticks(0:30:ceil(max(timeSeconds(validTime)) / 30) * 30);
end
grid on;
xlabel(timeLabel);
ylabel('Pupil diameter (mm)');
title(['Bilateral pupil diameter time series: ' shortName extension], 'Interpreter', 'none');
legend({'Bilateral pupil diameter'}, 'Location', 'best');
exportgraphics(figureHandle, fullfile(outputDirectory, [outputStem '_pupil_timeseries.png']), ...
    'Resolution', 200);
savefig(figureHandle, fullfile(outputDirectory, [outputStem '_pupil_timeseries.fig']));
fprintf('瞳孔径データとグラフの保存先: %s\n', outputDirectory);
end

function [timestampsUS, leftPupilMM, rightPupilMM] = extractPupilData(gazeData)
% Support both the numeric format currently saved by the experiment and
% directly loaded Tobii Pro SDK GazeData samples from earlier recordings.
numericFields = {'systemTimeStampUS', 'leftPupilDiameterMM', 'rightPupilDiameterMM'};
if isstruct(gazeData) && all(isfield(gazeData, numericFields))
    timestampsUS = double(gazeData.systemTimeStampUS(:));
    leftPupilMM = double(gazeData.leftPupilDiameterMM(:));
    rightPupilMM = double(gazeData.rightPupilDiameterMM(:));
    return;
end

if isa(gazeData, 'uint32')
    error('PlotPupilTimeSeries:UnreadableData', ...
        ['The saved GazeData objects could not be restored by MATLAB. ', ...
         'This file does not contain usable numeric pupil samples.']);
end

if ~isobject(gazeData)
    if isstruct(gazeData)
        availableFields = strjoin(fieldnames(gazeData), ', ');
    else
        availableFields = class(gazeData);
    end
    error('PlotPupilTimeSeries:UnsupportedData', ...
        'Unsupported gazeData format. Available fields/type: %s', availableFields);
end

nSamples = numel(gazeData);
timestampsUS = nan(nSamples, 1);
leftPupilMM = nan(nSamples, 1);
rightPupilMM = nan(nSamples, 1);
for iSample = 1:nSamples
    sample = gazeData(iSample);
    timestampsUS(iSample) = numericProperty(sample, 'SystemTimeStamp');
    leftPupilMM(iSample) = numericProperty( ...
        objectProperty(objectProperty(sample, 'LeftEye'), 'Pupil'), 'Diameter');
    rightPupilMM(iSample) = numericProperty( ...
        objectProperty(objectProperty(sample, 'RightEye'), 'Pupil'), 'Diameter');
end
end

function value = objectProperty(object, propertyName)
if isempty(object)
    value = [];
    return;
end
try
    value = object.(propertyName);
catch
    value = [];
end
end

function value = numericProperty(object, propertyName)
value = NaN;
rawValue = objectProperty(object, propertyName);
if isempty(rawValue)
    return;
end
try
    value = double(rawValue);
    if ~isscalar(value)
        value = NaN;
    end
catch
end
end
