function run_luminance_modulation_pupil_experiment(overrides)
% RUN_LUMINANCE_MODULATION_PUPIL_EXPERIMENT
% Specbosの測定LUTを使い、指定色の基準輝度から暗くなる1 Hzの正弦波を提示します。
%
% 赤色基準の8段階に合わせ、提示可能な輝度条件を30秒ずつ提示します。
% 条件間に暗順応・黒画面は挟みません。

cfg = defaultConfig();
if nargin >= 1 && ~isempty(overrides)
    assert(isstruct(overrides) && isscalar(overrides), '設定はスカラー構造体で指定してください。');
    names = fieldnames(overrides);
    for k = 1:numel(names)
        assert(isfield(cfg, names{k}), '不明な設定項目です: %s', names{k});
        cfg.(names{k}) = overrides.(names{k});
    end
end
validateConfig(cfg);
calibration = loadCalibration(cfg.calibrationFile);
stimulusPlan = makeStimulusPlan(cfg, calibration);

AssertOpenGL;
KbName('UnifyKeyNames');
RestrictKeysForKbCheck([]);
oldVerbosity = Screen('Preference', 'Verbosity', 2);
oldSkipSyncTests = Screen('Preference', 'SkipSyncTests', double(cfg.skipSyncTests));
oldTextEncodingLocale = Screen('Preference', 'TextEncodingLocale', 'UTF-8');
cleanupObj = onCleanup(@() cleanupExperiment( ...
    oldVerbosity, oldSkipSyncTests, oldTextEncodingLocale)); %#ok<NASGU>
if cfg.skipSyncTests
    warning('LuminanceModulation:UnsyncedPresentation', ...
        ['Psychtoolbox synchronization tests are skipped. Display timing ', ...
         'is not guaranteed to be precise.']);
end

try
    screens = Screen('Screens');
    assert(ismember(cfg.screenNumber, screens), ...
        'Requested screen %d is unavailable. Available screens: [%s].', ...
        cfg.screenNumber, num2str(screens));
    fprintf('Psychtoolbox screens: [%s]. Stimulus screen: %d.\n', ...
        num2str(screens), cfg.screenNumber);
    printStimulusPlan(stimulusPlan);

    PsychDefaultSetup(1);
    [window, windowRect] = Screen('OpenWindow', cfg.screenNumber, cfg.backgroundRGB);
    Screen('TextSize', window, cfg.textSize);
    Screen('TextFont', window, cfg.textFont);
    HideCursor(window);
    Priority(MaxPriority(window));

    eyeTracker = [];
    tobiiOperations = [];
    if strcmp(cfg.mode, 'production')
        [eyeTracker, tobiiOperations] = connectProductionTracker(cfg);
        trackerCleanup = onCleanup(@() stopGazeDataSafely(eyeTracker)); %#ok<NASGU>
        startMessage = 'SPACE またはマウス左クリックで開始します。\nESC で中止します。';
    else
        startMessage = ['テストモード: Tobiiは記録しません。\n' ...
            'SPACE またはマウス左クリックで表示を確認します。\nESC で中止します。'];
    end
    drawCenteredText(window, startMessage, cfg.textRGB);
    Screen('Flip', window);
    wait_for_experiment_start(window);

    % 条件順を先に決め、記録開始後に最初の条件の基準色を固定表示します。
    trialOrder = makeConditionOrder(cfg, numel(stimulusPlan));
    recordingStartPTB = NaN;
    if strcmp(cfg.mode, 'production')
        recordingStartPTB = GetSecs;
        eyeTracker.get_gaze_data();
    end
    firstColor = stimulusPlan(trialOrder(1)).referenceRGB;
    Screen('FillRect', window, firstColor, windowRect);
    drawFixationCross(window, windowRect, cfg, firstColor);
    recordingLeadInOnsetPTB = Screen('Flip', window);
    waitUntilOrAbort(recordingLeadInOnsetPTB + cfg.recordingBufferSeconds);

    % 輝度条件は設定した昇順または降順で提示します。ランダム化しません。
    trialLog = repmat(emptyTrialLog(), 1, numel(trialOrder));
    for iTrial = 1:numel(trialOrder)
        trialPlan = stimulusPlan(trialOrder(iTrial));
        [onset, offset, tobiiSystemOnsetUS, tobiiSystemOffsetUS] = ...
            presentModulatedStimulus(window, windowRect, cfg, trialPlan, tobiiOperations);
        trialLog(iTrial) = makeTrialLog(iTrial, trialPlan, onset, offset, ...
            tobiiSystemOnsetUS, tobiiSystemOffsetUS, cfg.modulationHz);
    end

    % 最終条件の基準色を固定表示し、記録終了前の余白を設けます。
    lastColor = stimulusPlan(trialOrder(end)).referenceRGB;
    Screen('FillRect', window, lastColor, windowRect);
    drawFixationCross(window, windowRect, cfg, lastColor);
    recordingLeadOutOnsetPTB = Screen('Flip', window);
    waitUntilOrAbort(recordingLeadOutOnsetPTB + cfg.recordingBufferSeconds);

    if strcmp(cfg.mode, 'production')
        rawGazeData = eyeTracker.get_gaze_data();
        eyeTracker.stop_gaze_data();
        gazeData = makeSaveableGazeData(rawGazeData);
    else
        gazeData = [];
    end

    metadata = struct( ...
        'participantId', cfg.participantId, ...
        'sessionStarted', datetime('now'), ...
        'mode', cfg.mode, ...
        'syncTestsSkipped', logical(cfg.skipSyncTests), ...
        'recordingStartPTB', recordingStartPTB, ...
        'recordingLeadInOnsetPTB', recordingLeadInOnsetPTB, ...
        'recordingLeadOutOnsetPTB', recordingLeadOutOnsetPTB, ...
        'eventTimestampSource', 'Tobii Pro SDK system clock (microseconds)', ...
        'trackerModel', cfg.trackerModel, ...
        'samplingFrequencyHz', cfg.samplingFrequencyHz, ...
        'software', 'Psychtoolbox + Tobii Pro SDK MATLAB Binding');
    if ~exist(cfg.outputDirectory, 'dir')
        mkdir(cfg.outputDirectory);
    end
    % 刺激色と提示順を保存ファイル名に含めます。
    fileStem = sprintf('%s_luminance_modulation_%s_%s_%s', cfg.participantId, ...
        lower(char(cfg.stimulusColor)), lower(char(cfg.conditionOrder)), datestr(now, 'yyyymmdd_HHMMSS'));
    outputFile = fullfile(cfg.outputDirectory, [fileStem '.mat']);
    save(outputFile, 'cfg', 'metadata', 'stimulusPlan', 'trialLog', 'gazeData', '-v7.3');

    drawCenteredText(window, sprintf(['終了しました (%s)。\n保存先:\n%s\n\n' ...
        'SPACE またはマウス左クリックで閉じます。'], upper(cfg.mode), outputFile), cfg.textRGB);
    Screen('Flip', window);
    wait_for_experiment_start(window);
catch exception
    rethrow(exception);
end
end

function cfg = defaultConfig()
% 実験前に主にここを編集します。
cfg.participantId = 'M001';
cfg.mode = 'production';                             % 'test' または 'production'
cfg.screenNumber = 0;                          % Psychtoolboxの表示画面番号
cfg.skipSyncTests = true;                      % 同期確認後は false を推奨
cfg.sdkRoot = '';                              % Tobii SDKフォルダ（必要な場合のみ）
cfg.trackerModel = 'Tobii Pro Nano';
cfg.samplingFrequencyHz = 60;
cfg.stimulusColor = 'red';                     % red / green / blue / white

% SpecbosのLUT。空欄なら、このファイルと同じフォルダのSpecbosData-*.matを使います。
cfg.calibrationFile = '';
cfg.referenceRedLuminanceCdM2 = 230.0;         % EIZOマスターモニターの赤色最大輝度
cfg.numberOfLuminanceLevels = 8;               % 輝度条件数
cfg.luminanceReductionFactor = 1 / 3;          % 次条件の輝度は前条件の1/3
cfg.conditionOrder = 'descending';             % 'ascending' または 'descending'
cfg.maximumDimmingFraction = 0.10;             % 基準輝度から最大10%低下
cfg.modulationHz = 1.0;                        % 正弦波変調の周波数

cfg.stimulusSeconds = 30.0;                    % 各輝度条件の提示時間
cfg.recordingBufferSeconds = 1.0;              % 記録開始後・終了前の固定表示（秒）
cfg.backgroundRGB = [0 0 0];
cfg.fixationCrossRGB = [30 30 30];
cfg.fixationCrossDigitOffset = 30;              % 赤刺激のディジットに±30
cfg.fixationCrossHalfLengthPixels = 12;
cfg.fixationCrossLineWidthPixels = 3;
cfg.textFont = 'Yu Gothic UI';
cfg.textRGB = [255 255 255];
cfg.textSize = 28;
cfg.outputDirectory = fullfile(pwd, 'data');
end

function calibration = loadCalibration(calibrationFile)
if isempty(calibrationFile)
    thisFileFolder = fileparts(mfilename('fullpath'));
    calibrationFiles = dir(fullfile(thisFileFolder, 'SpecbosData-*.mat'));
    assert(~isempty(calibrationFiles), ...
        'SpecbosData-*.mat was not found in: %s', thisFileFolder);
    assert(numel(calibrationFiles) == 1, ...
        'Multiple SpecbosData-*.mat files were found. Set cfg.calibrationFile.');
    calibrationFile = fullfile(calibrationFiles.folder, calibrationFiles.name);
end
assert(isfile(calibrationFile), 'Calibration file not found: %s', calibrationFile);
loaded = load(calibrationFile, 'iRGB', 'Luminance');
assert(isfield(loaded, 'iRGB') && isfield(loaded, 'Luminance'), ...
    'The calibration file must contain iRGB and Luminance.');
calibration.rgb = double(loaded.iRGB);
calibration.luminanceCdM2 = double(loaded.Luminance(:));
assert(size(calibration.rgb, 2) == 3 && ...
    size(calibration.rgb, 1) == numel(calibration.luminanceCdM2), ...
    'iRGB must be N-by-3 and Luminance must have N values.');
calibration.file = calibrationFile;
end

function stimulusPlan = makeStimulusPlan(cfg, calibration)
% 赤の8段階の実測輝度に、指定色のLUTから最も近い値を合わせます。
isRedSeries = calibration.rgb(:, 2) == 0 & calibration.rgb(:, 3) == 0 & ...
    calibration.rgb(:, 1) > 0 & isfinite(calibration.luminanceCdM2);
redLuminance = calibration.luminanceCdM2(isRedSeries);
assert(~isempty(redLuminance), '赤色の測定値がありません。');
[redLuminance, ~] = sort(redLuminance);
rgb = calibration.rgb;
switch lower(char(cfg.stimulusColor))
    case 'red'
        isSeries = isRedSeries;
    case 'green'
        isSeries = rgb(:,1) == 0 & rgb(:,2) > 0 & rgb(:,3) == 0;
    case 'blue'
        isSeries = rgb(:,1) == 0 & rgb(:,2) == 0 & rgb(:,3) > 0;
    case 'white'
        isSeries = rgb(:,1) > 0 & rgb(:,1) == rgb(:,2) & rgb(:,2) == rgb(:,3);
end
isSeries = isSeries & isfinite(calibration.luminanceCdM2);
seriesRGB = calibration.rgb(isSeries, :);
seriesLuminance = calibration.luminanceCdM2(isSeries);
assert(~isempty(seriesLuminance), '指定色の測定値がありません。');
[seriesLuminance, seriesOrder] = sort(seriesLuminance);
seriesRGB = seriesRGB(seriesOrder, :);

targetLuminance = cfg.referenceRedLuminanceCdM2 * ...
    cfg.luminanceReductionFactor .^ (0:cfg.numberOfLuminanceLevels - 1);
stimulusPlan = repmat(emptyStimulusPlan(), 1, 0);
for iLevel = 1:cfg.numberOfLuminanceLevels
    [~, redIndex] = min(abs(redLuminance - targetLuminance(iLevel)));
    if strcmpi(cfg.stimulusColor, 'red')
        matchingTarget = targetLuminance(iLevel);
    else
        matchingTarget = redLuminance(redIndex);
    end
    if matchingTarget > max(seriesLuminance)
        fprintf('Level %d omitted: %.4f cd/m^2 exceeds %s maximum %.4f cd/m^2.\n', ...
            iLevel, matchingTarget, cfg.stimulusColor, max(seriesLuminance));
        continue;
    end
    [~, selected] = min(abs(seriesLuminance - matchingTarget));
    referenceLuminance = seriesLuminance(selected);
    referenceRGB = seriesRGB(selected, :);

    % 波形で基準輝度より明るくならないよう、候補を上限以下に限定します。
    allowed = seriesLuminance <= referenceLuminance;
    assert(any(allowed), 'No usable LUT entries were found for the selected color.');
    stimulusPlan(end + 1) = struct( ...
        'level', iLevel, ...
        'targetReferenceLuminanceCdM2', matchingTarget, ...
        'referenceRGB', referenceRGB, ...
        'referenceLuminanceCdM2', referenceLuminance, ...
        'minimumTargetLuminanceCdM2', referenceLuminance * (1 - cfg.maximumDimmingFraction), ...
        'seriesRGB', seriesRGB(allowed, :), ...
        'seriesLuminanceCdM2', seriesLuminance(allowed));
end
assert(~isempty(stimulusPlan), '指定色で提示可能な輝度条件がありません。');
end

function entry = emptyStimulusPlan()
entry = struct('level', [], 'targetReferenceLuminanceCdM2', [], ...
    'referenceRGB', [], 'referenceLuminanceCdM2', [], ...
    'minimumTargetLuminanceCdM2', [], 'seriesRGB', [], ...
    'seriesLuminanceCdM2', []);
end

function trialOrder = makeConditionOrder(cfg, numberOfLevels)
switch lower(char(cfg.conditionOrder))
    case 'descending'
        % level 1 が最大輝度なので、そのまま最大から最小へ提示します。
        trialOrder = 1:numberOfLevels;
    case 'ascending'
        trialOrder = numberOfLevels:-1:1;
    otherwise
        error('LuminanceModulation:InvalidConditionOrder', ...
            "conditionOrder must be 'ascending' or 'descending'.");
end
end

function [onset, offset, tobiiOnsetUS, tobiiOffsetUS] = ...
        presentModulatedStimulus(window, windowRect, cfg, trialPlan, tobiiOperations)
% 基準輝度を上限、設定した割合だけ暗い輝度を下限とする正弦波を提示します。
Screen('FillRect', window, trialPlan.referenceRGB, windowRect);
drawFixationCross(window, windowRect, cfg, trialPlan.referenceRGB);
onset = Screen('Flip', window);
tobiiOnsetUS = NaN;
if ~isempty(tobiiOperations)
    % 色刺激の開始直後にTobiiの時刻を記録します。
    tobiiOnsetUS = double(tobiiOperations.get_system_time_stamp());
end
frameInterval = Screen('GetFlipInterval', window);
if ~isfinite(frameInterval) || frameInterval <= 0
    frameInterval = 1 / 60;
end
stimulusEnd = onset + cfg.stimulusSeconds;
frameNumber = 1;
while true
    nextFrameTime = onset + frameNumber * frameInterval;
    if nextFrameTime >= stimulusEnd
        break;
    end
    % 次の垂直帰線に合わせ、予定時刻より半フレーム早くFlipを予約します。
    waitUntilOrAbort(nextFrameTime - frameInterval / 2);
    elapsedSeconds = nextFrameTime - onset;
    desiredLuminance = negativeSineLuminance(elapsedSeconds, cfg, trialPlan);
    color = nearestLUTColor(trialPlan, desiredLuminance);
    Screen('FillRect', window, color, windowRect);
    % 固視点は条件の基準色から決め、変調中は一定に保ちます。
    drawFixationCross(window, windowRect, cfg, trialPlan.referenceRGB);
    Screen('Flip', window, nextFrameTime - frameInterval / 2);
    frameNumber = frameNumber + 1;
end
waitUntilOrAbort(stimulusEnd);
% 黒画面には切り替えず、次の条件の開始時に直接切り替えます。
offset = stimulusEnd;
tobiiOffsetUS = NaN;
if ~isempty(tobiiOperations)
    % 各30秒条件の終了時刻に対応するTobiiのシステム時刻です。
    tobiiOffsetUS = double(tobiiOperations.get_system_time_stamp());
end

function luminance = negativeSineLuminance(elapsedSeconds, cfg, trialPlan)
% 各周期の開始・終了は基準輝度、周期中央は基準輝度の10%減です。
phase = 2 * pi * cfg.modulationHz * elapsedSeconds;
fraction = cfg.maximumDimmingFraction * (1 - cos(phase)) / 2;
luminance = trialPlan.referenceLuminanceCdM2 * (1 - fraction);
end

function color = nearestLUTColor(trialPlan, desiredLuminance)
% 同じ色系列内で、要求した輝度に最も近い実測LUTのディジットを選択します。
[~, closest] = min(abs(trialPlan.seriesLuminanceCdM2 - desiredLuminance));
color = trialPlan.seriesRGB(closest, :);
end
end

function entry = emptyTrialLog()
entry = struct('trial', [], 'luminanceLevel', [], 'colorRGB', [], ...
    'targetReferenceLuminanceCdM2', [], 'referenceLuminanceCdM2', [], ...
    'minimumTargetLuminanceCdM2', [], 'maximumDimmingFraction', [], ...
    'modulationHz', [], 'stimulusOnsetPTB', [], 'stimulusOffsetPTB', [], ...
    'tobiiSystemOnsetUS', [], 'tobiiSystemOffsetUS', []);
end

function entry = makeTrialLog(trial, trialPlan, onset, offset, tobiiOnset, tobiiOffset, modulationHz)
entry = emptyTrialLog();
entry.trial = trial;
entry.luminanceLevel = trialPlan.level;
entry.colorRGB = trialPlan.referenceRGB;
entry.targetReferenceLuminanceCdM2 = trialPlan.targetReferenceLuminanceCdM2;
entry.referenceLuminanceCdM2 = trialPlan.referenceLuminanceCdM2;
entry.minimumTargetLuminanceCdM2 = trialPlan.minimumTargetLuminanceCdM2;
entry.maximumDimmingFraction = ...
    1 - trialPlan.minimumTargetLuminanceCdM2 / trialPlan.referenceLuminanceCdM2;
entry.modulationHz = modulationHz;
entry.stimulusOnsetPTB = onset;
entry.stimulusOffsetPTB = offset;
entry.tobiiSystemOnsetUS = tobiiOnset;
entry.tobiiSystemOffsetUS = tobiiOffset;
end

function printStimulusPlan(stimulusPlan)
for iLevel = 1:numel(stimulusPlan)
    item = stimulusPlan(iLevel);
    fprintf(['Level %d: target %.4f cd/m^2 -> RGB [%d %d %d], ' ...
        'reference %.4f cd/m^2, minimum %.4f cd/m^2\n'], ...
        item.level, item.targetReferenceLuminanceCdM2, item.referenceRGB, ...
        item.referenceLuminanceCdM2, item.minimumTargetLuminanceCdM2);
end
end

function [eyeTracker, operations] = connectProductionTracker(cfg)
% 公式Tobii Pro SDK MATLAB BindingでNanoを検出します。
if ~isempty(cfg.sdkRoot)
    assert(isfolder(cfg.sdkRoot), 'Tobii Pro SDK folder not found: %s', cfg.sdkRoot);
    addpath(genpath(char(cfg.sdkRoot)));
end
if exist('EyeTrackingOperations', 'class') ~= 8
    error('LuminanceModulation:SDKUnavailable', ...
        ['Production mode requires the Tobii Pro SDK MATLAB Binding. ', ...
         'Add its folder to the MATLAB path before running this experiment.']);
end
try
    operations = EyeTrackingOperations();
    trackers = operations.find_all_eyetrackers();
catch exception
    error('LuminanceModulation:SDKConnectionFailed', ...
        'Could not search for Tobii eye trackers.\n\n%s', exception.message);
end
assert(~isempty(trackers), ...
    'Production mode stopped: no Tobii eye tracker was found.');
models = arrayfun(@(tracker) string(tracker.Model), trackers);
matching = find(strcmpi(models, cfg.trackerModel));
assert(numel(matching) == 1, ...
    'Expected exactly one %s, but found: %s.', cfg.trackerModel, strjoin(models, ', '));
eyeTracker = trackers(matching);
fprintf('Connected tracker: %s (serial: %s)\n', ...
    eyeTracker.Model, eyeTracker.SerialNumber);
end

function stopGazeDataSafely(eyeTracker)
% エラーやESCで終了した場合にも、Tobiiの記録停止を試みます。
try
    eyeTracker.stop_gaze_data();
catch
end
end

function gazeData = makeSaveableGazeData(rawGazeData)
% SDKオブジェクトを、再読み込みできる通常の数値配列に変換して保存します。
nSamples = numel(rawGazeData);
gazeData = struct( ...
    'systemTimeStampUS', nan(nSamples, 1), ...
    'deviceTimeStampUS', nan(nSamples, 1), ...
    'leftPupilDiameterMM', nan(nSamples, 1), ...
    'rightPupilDiameterMM', nan(nSamples, 1));
for iSample = 1:nSamples
    sample = rawGazeData(iSample);
    gazeData.systemTimeStampUS(iSample) = numericSDKMember(sample, 'SystemTimeStamp');
    gazeData.deviceTimeStampUS(iSample) = numericSDKMember(sample, 'DeviceTimeStamp');
    gazeData.leftPupilDiameterMM(iSample) = numericSDKMember( ...
        sdkMember(sdkMember(sample, 'LeftEye'), 'Pupil'), 'Diameter');
    gazeData.rightPupilDiameterMM(iSample) = numericSDKMember( ...
        sdkMember(sdkMember(sample, 'RightEye'), 'Pupil'), 'Diameter');
end
end

function result = sdkMember(item, name)
if isstruct(item)
    if isfield(item, name)
        result = item.(name);
    else
        result = [];
    end
    return;
end
try
    result = item.(name);
catch
    result = [];
end
end

function value = numericSDKMember(item, name)
value = NaN;
rawValue = sdkMember(item, name);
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

function validateConfig(cfg)
assert(ischar(cfg.participantId) || isstring(cfg.participantId), ...
    'participantId must be text.');
assert(any(strcmp(cfg.mode, {'test', 'production'})), ...
    "cfg.mode must be 'test' or 'production'.");
assert(any(strcmpi(char(cfg.stimulusColor), {'red', 'green', 'blue', 'white'})), ...
    'stimulusColor must be red, green, blue, or white.');
assert(isscalar(cfg.screenNumber) && cfg.screenNumber >= 0 && ...
    mod(cfg.screenNumber, 1) == 0, 'screenNumber must be a non-negative integer.');
assert(isscalar(cfg.skipSyncTests) && any(cfg.skipSyncTests == [0 1]), ...
    'skipSyncTests must be true or false.');
assert(isscalar(cfg.referenceRedLuminanceCdM2) && ...
    isfinite(cfg.referenceRedLuminanceCdM2) && cfg.referenceRedLuminanceCdM2 > 0, ...
    'referenceRedLuminanceCdM2 must be a positive number.');
assert(isscalar(cfg.numberOfLuminanceLevels) && ...
    cfg.numberOfLuminanceLevels >= 1 && mod(cfg.numberOfLuminanceLevels, 1) == 0, ...
    'numberOfLuminanceLevels must be a positive integer.');
assert(isscalar(cfg.luminanceReductionFactor) && ...
    cfg.luminanceReductionFactor > 0 && cfg.luminanceReductionFactor < 1, ...
    'luminanceReductionFactor must be between 0 and 1.');
assert(any(strcmpi(char(cfg.conditionOrder), {'ascending', 'descending'})), ...
    "conditionOrder must be 'ascending' or 'descending'.");
assert(isscalar(cfg.maximumDimmingFraction) && ...
    cfg.maximumDimmingFraction > 0 && cfg.maximumDimmingFraction < 1, ...
    'maximumDimmingFraction must be between 0 and 1.');
assert(isscalar(cfg.modulationHz) && isfinite(cfg.modulationHz) && cfg.modulationHz > 0, ...
    'modulationHz must be a positive number.');
assert(cfg.stimulusSeconds > 0, 'stimulusSeconds must be positive.');
assert(isscalar(cfg.recordingBufferSeconds) && isfinite(cfg.recordingBufferSeconds) && ...
    cfg.recordingBufferSeconds >= 0, 'recordingBufferSeconds must be non-negative.');
assert(isnumeric(cfg.backgroundRGB) && numel(cfg.backgroundRGB) == 3 && ...
    isnumeric(cfg.fixationCrossRGB) && numel(cfg.fixationCrossRGB) == 3, ...
    'backgroundRGB and fixationCrossRGB must be three-element RGB values.');
end

function waitForKey(allowedKeys)
% フルスクリーンでも取りこぼしにくいキュー方式でキー入力を待ちます。
allowedKeyCodes = KbName(allowedKeys);
escapeKeyCode = KbName('ESCAPE');
keyList = zeros(1, 256);
keyList([allowedKeyCodes, escapeKeyCode]) = 1;
KbQueueCreate([], keyList);
KbQueueStart;
queueCleanup = onCleanup(@() releaseKeyboardQueue()); %#ok<NASGU>
while true
    [pressed, firstPress] = KbQueueCheck;
    if ~pressed
        WaitSecs(0.005);
        continue;
    end
    if firstPress(escapeKeyCode) > 0
        error('LuminanceModulation:Aborted', 'Experiment aborted by user.');
    end
    if any(firstPress(allowedKeyCodes) > 0)
        return;
    end
end
end

function waitUntilOrAbort(endTime)
% 指定時刻まで待機しつつ、ESCによる中止を受け付けます。
escapeKeyCode = KbName('ESCAPE');
while GetSecs < endTime
    [keyIsDown, ~, keyCode] = KbCheck(-1);
    if keyIsDown && keyCode(escapeKeyCode)
        error('LuminanceModulation:Aborted', 'Experiment aborted by user.');
    end
    WaitSecs(0.003);
end
end

function releaseKeyboardQueue()
try
    KbQueueStop;
    KbQueueRelease;
catch
end
end

function drawCenteredText(window, message, color)
% Windows上で日本語を正しく表示するため、UTF-8で渡します。
utf8Message = unicode2native(char(message), 'UTF-8');
DrawFormattedText(window, utf8Message, 'center', 'center', color);
end

function drawFixationCross(window, windowRect, cfg, stimulusRGB)
% 画面中央に十字の固視点を描画します。
crossRGB = cfg.fixationCrossRGB;
if nargin >= 4 && any(stimulusRGB ~= 0)
    % 単色実験と同じく、刺激色の有効チャンネルに30を加え、超過時は引きます。
    crossRGB = double(stimulusRGB);
    active = crossRGB > 0;
    increase = active & crossRGB + cfg.fixationCrossDigitOffset <= 255;
    decrease = active & ~increase;
    crossRGB(increase) = crossRGB(increase) + cfg.fixationCrossDigitOffset;
    crossRGB(decrease) = max(crossRGB(decrease) - cfg.fixationCrossDigitOffset, 0);
end
[xCenter, yCenter] = RectCenter(windowRect);
halfLength = cfg.fixationCrossHalfLengthPixels;
coordinates = [xCenter - halfLength, xCenter + halfLength, xCenter, xCenter; ...
               yCenter, yCenter, yCenter - halfLength, yCenter + halfLength];
Screen('DrawLines', window, coordinates, cfg.fixationCrossLineWidthPixels, ...
    crossRGB);
end

function cleanupExperiment(oldVerbosity, oldSkipSyncTests, oldTextEncodingLocale)
Priority(0);
ShowCursor;
sca;
Screen('Preference', 'Verbosity', oldVerbosity);
Screen('Preference', 'SkipSyncTests', oldSkipSyncTests);
Screen('Preference', 'TextEncodingLocale', oldTextEncodingLocale);
end
