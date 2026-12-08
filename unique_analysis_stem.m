function stem = unique_analysis_stem(outputDirectory, baseStem)
% 同一の接頭辞を持つ出力が残っている場合は、実行番号を付けます。
stem = baseStem;
version = 2;
while ~isempty(dir(fullfile(outputDirectory, [stem '_*']))) || ...
        isfile(fullfile(outputDirectory, [stem '.mat']))
    stem = sprintf('%s_%02d', baseStem, version);
    version = version + 1;
end
end
