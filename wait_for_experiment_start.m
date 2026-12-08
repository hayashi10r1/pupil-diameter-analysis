function wait_for_experiment_start(window)
% SPACEまたはマウス左クリックで開始し、ESCで中止します。
spaceKey = KbName('space');
escapeKey = KbName('ESCAPE');
keyList = zeros(1, 256);
keyList([spaceKey escapeKey]) = 1;
KbQueueCreate([], keyList);
KbQueueStart;
queueCleanup = onCleanup(@releaseQueue); %#ok<NASGU>

% 開始画面が開いたときに押しっぱなしのクリックは受け付けません。
[~, ~, buttons] = GetMouse(window);
mouseArmed = isempty(buttons) || ~buttons(1);
while true
    [pressed, firstPress] = KbQueueCheck;
    if pressed && firstPress(escapeKey) > 0
        error('PupilExperiment:Aborted', 'Experiment aborted by user.');
    end
    if pressed && firstPress(spaceKey) > 0
        return;
    end
    [~, ~, buttons] = GetMouse(window);
    leftDown = ~isempty(buttons) && buttons(1);
    if mouseArmed && leftDown
        return;
    end
    if ~leftDown
        mouseArmed = true;
    end
    WaitSecs(0.005);
end
end

function releaseQueue()
try
    KbQueueStop;
    KbQueueRelease;
catch
end
end
