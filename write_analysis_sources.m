function write_analysis_sources(outputDirectory, outputStem, sessionFiles)
% 複数の入力をまとめた結果でも、すべての元ファイルを確認できます。
if ischar(sessionFiles), sessionFiles = {sessionFiles}; end
if isstring(sessionFiles), sessionFiles = cellstr(sessionFiles(:)); end
sessionFiles = cellfun(@char, sessionFiles(:), 'UniformOutput', false);
names = cell(size(sessionFiles));
for k = 1:numel(sessionFiles)
    [~, name, extension] = fileparts(sessionFiles{k});
    names{k} = [name extension];
end
sourceTable = table((1:numel(sessionFiles))', string(names), string(sessionFiles), ...
    'VariableNames', {'Session', 'SourceFileName', 'SourceFilePath'});
writetable(sourceTable, fullfile(outputDirectory, [outputStem '_sources.csv']));
end
