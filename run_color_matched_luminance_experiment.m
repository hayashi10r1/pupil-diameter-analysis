function run_color_matched_luminance_experiment
% 赤の振動実験の輝度に合わせ、緑・青・白のいずれかを提示します。
% 1行目の色を変更して、色ごとに別々の実験として実行します。
% 提示順、時間、記録形式は赤の実験と共通です。

cfg.stimulusColor = 'green';       % 'green'、'blue'、'white' から選択
cfg.participantId = 'test';        % 被験者コード
cfg.mode = 'test';                 % 'test' または 'production'
cfg.conditionOrder = 'descending'; % 'ascending' または 'descending'
cfg.screenNumber = 0;              % Psychtoolboxの画面番号
cfg.skipSyncTests = true;          % trueの場合、正確な提示時刻は保証されません

run_luminance_modulation_pupil_experiment(cfg);
end
