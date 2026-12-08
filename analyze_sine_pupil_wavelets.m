function outputDirectory = analyze_sine_pupil_wavelets(sessionFiles)
% 振動実験の全記録をウェーブレット解析し、輝度条件の開始位置を表示します。
% 入力・CWT・保存形式は無振動実験の analyze_pupil_wavelets と共通です。
%
%   analyze_sine_pupil_wavelets
%   analyze_sine_pupil_wavelets('C:\path\to\session.mat')
%   analyze_sine_pupil_wavelets({'session1.mat', 'session2.mat'})

if nargin < 1
    sessionFiles = [];
end
outputDirectory = analyze_pupil_wavelets(sessionFiles, 'sine');
end
