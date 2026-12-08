function outputDirectory = make_subject_analysis_folder(sessionFiles, analysisName, flat)
% 実験ファイル名先頭の被験者コードごとに解析結果を整理します。
% 統合集計で異なる被験者が混ざらないように検証し、各実行は別に保存します。
if ischar(sessionFiles)
    sessionFiles = {sessionFiles};
elseif isstring(sessionFiles)
    sessionFiles = cellstr(sessionFiles(:));
end
assert(iscell(sessionFiles) && ~isempty(sessionFiles), '実験ファイルがありません。');
codes = cell(size(sessionFiles));
for k = 1:numel(sessionFiles)
    [~, name] = fileparts(char(sessionFiles{k}));
    parts = strsplit(name, '_');
    codes{k} = parts{1};
    assert(~isempty(codes{k}), 'ファイル名に被験者コードがありません。');
end
assert(numel(unique(codes)) == 1, ...
    '異なる被験者コードのデータが含まれています。被験者ごとに解析してください。');
[dataFolder, firstName] = fileparts(char(sessionFiles{1}));
if isempty(dataFolder), dataFolder = pwd; end
subjectFolder = fullfile(dataFolder, [codes{1} '_' analysisName]);
assert(~isfile(subjectFolder), '出力先と同じ名前のファイルがあります: %s', subjectFolder);
if ~isfolder(subjectFolder), mkdir(subjectFolder); end
if nargin >= 3 && flat
    outputDirectory = subjectFolder;
    return;
end
% 実行ごとに別フォルダを作り、固定名のMATやCSVを上書きしません。
outputDirectory = fullfile(subjectFolder, firstName);
suffix = 2;
while isfolder(outputDirectory) || isfile(outputDirectory)
    outputDirectory = fullfile(subjectFolder, sprintf('%s_%02d', firstName, suffix));
    suffix = suffix + 1;
end
mkdir(outputDirectory);
end
