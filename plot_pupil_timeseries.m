function outputDirectory = plot_pupil_timeseries(dataFile)
% 瞳孔径の時系列図と左右眼の瞳孔径CSVを同じフォルダに出力します。
%
% Usage:
%   plot_pupil_timeseries
%   plot_pupil_timeseries('C:\path\to\recording.mat')
%
% The file must contain the `gazeData` structure saved by
% run_color_pupil_experiment.m.

if nargin < 1 || isempty(dataFile)
    startFolder = fullfile(pwd, 'data');
    if ~isfolder(startFolder)
        startFolder = pwd;
    end
    [fileName, folderName] = uigetfile({'*.mat', 'MATLAB data files (*.mat)'}, ...
        'Select an experiment data file', startFolder);
    if isequal(fileName, 0)
        outputDirectory = '';
        return;
    end
    dataFile = fullfile(folderName, fileName);
end

assert(isfile(dataFile), 'Data file not found: %s', dataFile);
loadedData = load(dataFile, 'gazeData', 'metadata', 'cfg');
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
timeMinutes = (timestampsUS - timestampsUS(find(validTime, 1, 'first'))) ./ (60 * 1e6);

% 他の解析と同じく、両眼が有効なら平均し、片眼だけ有効ならその値を使います。
pupilMM = leftPupilMM;
bothValid = isfinite(leftPupilMM) & isfinite(rightPupilMM);
rightOnly = ~isfinite(leftPupilMM) & isfinite(rightPupilMM);
pupilMM(bothValid) = mean([leftPupilMM(bothValid), rightPupilMM(bothValid)], 2);
pupilMM(rightOnly) = rightPupilMM(rightOnly);

[dataFolder, shortName, extension] = fileparts(dataFile);
participantId = getParticipantId(loadedData);
folderStem = sprintf('%s_%s', participantId, datestr(now, 'yyyymmdd_HHMMSS'));
outputDirectory = fullfile(dataFolder, folderStem);
suffix = 2;
while isfolder(outputDirectory) || isfile(outputDirectory)
    outputDirectory = fullfile(dataFolder, sprintf('%s_%02d', folderStem, suffix));
    suffix = suffix + 1;
end
mkdir(outputDirectory);
% 既存の書き出しと同じく、CSVは左眼・右眼の2列です。
writematrix([leftPupilMM, rightPupilMM], ...
    fullfile(outputDirectory, 'pupil_diameter.csv'));
% グラフと同じ両眼データを、各サンプルにつき1行で保存します。
writematrix(pupilMM, fullfile(outputDirectory, 'bilateral_pupil_diameter.csv'));
figureHandle = figure('Color', 'w', 'Name', ['Pupil time series: ' shortName], ...
    'Position', [100 100 1600 700]);
plot(timeMinutes, pupilMM, '-', 'Color', [0.85 0.25 0.15], 'LineWidth', 1);
grid on;
xlabel('Time (min)');
ylabel('Pupil diameter (mm)');
title(['Bilateral pupil diameter time series: ' shortName extension], 'Interpreter', 'none');
legend({'Bilateral pupil diameter'}, 'Location', 'best');
exportgraphics(figureHandle, fullfile(outputDirectory, 'pupil_timeseries.png'), ...
    'Resolution', 200);
savefig(figureHandle, fullfile(outputDirectory, 'pupil_timeseries.fig'));
fprintf('瞳孔径データとグラフの保存先: %s\n', outputDirectory);
end

function participantId = getParticipantId(loadedData)
% 記録時に保存した被験者コードを優先します。
participantId = '';
if isfield(loadedData, 'metadata') && isstruct(loadedData.metadata) && ...
        isfield(loadedData.metadata, 'participantId')
    participantId = loadedData.metadata.participantId;
elseif isfield(loadedData, 'cfg') && isstruct(loadedData.cfg) && ...
        isfield(loadedData.cfg, 'participantId')
    participantId = loadedData.cfg.participantId;
end
assert((ischar(participantId) || (isstring(participantId) && isscalar(participantId))) ...
    && ~isempty(strtrim(char(participantId))), ...
    '被験者コードが見つかりません。metadata.participantId または cfg.participantId を確認してください。');
participantId = strtrim(char(participantId));
assert(isempty(regexp(participantId, '[<>:"/\\|?*\x00-\x1F]', 'once')) && ...
    ~ismember(participantId, {'.', '..'}) && participantId(end) ~= '.', ...
    '被験者コードにフォルダ名として使用できない文字があります。');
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
