clear all;

% expects both mat structs and csv files to be in the same directory
dataDir = fullfile(pwd, 'Data/BMCdata');

outputDir = fullfile(pwd, 'accommodation_analysis');
trialPlotDir = fullfile(outputDir, 'trial_plots');

saveTrialPlots = true; % plots accommodation vs time and fft for every trial
saveSummaryPlots = true; % plots average accommodation vs frequency per condition/block
showSummaryPlots = true; 
plotConditionsTogether = true;

if ~isfolder(outputDir)
    mkdir(outputDir); 
end

if saveTrialPlots && ~isfolder(trialPlotDir)
    mkdir(trialPlotDir);
end

%% Load and sort data 
matFiles = dir(fullfile(dataDir, '*_gaborblock*.mat'));
csvFiles = dir(fullfile(dataDir, '*_proc.csv'));
assert(~isempty(matFiles) && ~isempty(csvFiles), ...
    'MAT or processed CSV files were not found in %s', dataDir);

csvSubject = strings(numel(csvFiles), 1);
csvBlock = nan(numel(csvFiles), 1);
csvTrial = nan(numel(csvFiles), 1);
csvDate = strings(numel(csvFiles), 1);
csvPath = strings(numel(csvFiles), 1);

% Create data struct template for trials
trials(1:numel(csvFiles)) = struct( ...
    'Subject', "", ...
    'Session', NaN, ...
    'Block', NaN, ...
    'Trial', NaN, ...
    'Condition', NaN, ...
    'LContrast', NaN, ...
    'MContrast', NaN, ...
    'SContrast', NaN, ...
    'StimulusFreqHz', NaN, ...
    'AmplitudeDefocusD', NaN, ...
    'MAT', "", ...
    'CSV', "" ...
    );

for i = 1:numel(csvFiles)
    name = string(csvFiles(i).name);

    % parse (1) subject, (2) OS, (3) Block_#, (4) Trial_#, (5) 4_YYMMDD_HHMMSS_proc, (6) .csv
    parts = split(name, '-');

    % parse parts(5) -> (1) 4(??? idk why they all say 4 now this used to be the condition number), (2) YYMMDD, (3) HHMMSS, (4) proc
    dateTimePart = split(parts(5), '_'); 

    blockNumber = str2double(extractAfter(parts(3), "Block_"));
    trialNumber = str2double(extractAfter(parts(4), "Trial_"));

    csvSubject(i) = parts(1);
    csvBlock(i) = blockNumber;
    csvTrial(i) = trialNumber;
    csvDate(i) = dateTimePart(2);
    csvPath(i) = string(fullfile(csvFiles(i).folder, csvFiles(i).name));
end



% Read subject, block, and date from each mat filename
% block number inside the struct is wrong, use filename
rowIndex = 0;
for i = 1:numel(matFiles)
    % MAT example: BMC01_pre_gaborblock2_20260923.mat
    % parse (1) subject, (2) pre/post, (3) gaborblock#, (4) YYYYMMDD[recording time], (5) .mat
    parts = split(string(matFiles(i).name), '_');
    
    subject = parts(1);
    blockNumber = str2double(extractAfter(parts(3), "gaborblock"));
    dateTime = parts(4);
    date8 = extractBefore(dateTime, 9); % YYYYMMDD
    date6 = extractAfter(date8, 2);     % YYMMDD -> match CSV names
    
    blockFile = fullfile(matFiles(i).folder, matFiles(i).name);
    loaded = load(blockFile, 'block');
    block = loaded.block;

    % Match each mat block trial to its processed CSV
    for j = 1:numel(block.trials)
        tr = block.trials{j};
        rowIndex = rowIndex + 1;
        trialNumber = double(tr.trial_num);
        
        matches = find( ...
            csvSubject == subject & ...
            csvBlock == blockNumber & ...
            csvTrial == trialNumber & ...
            csvDate == date6);

        contrast = double(block.coneContrastList(double(tr.cond_idx), :));

        trials(rowIndex).Subject = subject;
        trials(rowIndex).Session = double(block.sessionNum);
        trials(rowIndex).Block = blockNumber;
        trials(rowIndex).Trial = trialNumber;
        trials(rowIndex).Condition = double(tr.cond_idx);
        trials(rowIndex).LContrast = contrast(1);
        trials(rowIndex).MContrast = contrast(2);
        trials(rowIndex).SContrast = contrast(3);
        trials(rowIndex).StimulusFreqHz = double(tr.freq_hz);
        trials(rowIndex).MAT = string(blockFile);

        if numel(matches) == 1
            trials(rowIndex).CSV = csvPath(matches);

            [trials(rowIndex).AmplitudeDefocusD, spectrum] = ...
                analyzeOneTrial( ...
                    trials(rowIndex).CSV, ...
                    trials(rowIndex).StimulusFreqHz, ...
                    30); % interpolation fps, based on csv timestamps which are roughly ~30 fps
            
            if saveTrialPlots
                plotOneTrial(spectrum, trials(rowIndex), trialPlotDir);
            end  
        end
    end
end
trials = trials(1:rowIndex);

trialResults = struct2table(trials);
trialResults = sortrows(trialResults, ...
    {'Subject','Session','Condition','StimulusFreqHz','Block','Trial'});

%% Average results
conditionSummary = averageTrials(trialResults, true); % per session/block
allSessionsSummary = averageTrials(trialResults, false); % average across blocks

%% Save results
writetable(trialResults, fullfile(outputDir, 'trial_amplitudes.csv'));
writetable(conditionSummary, fullfile(outputDir, 'condition_amplitudes.csv'));
writetable(allSessionsSummary, fullfile(outputDir, 'all_sessions_condition_amplitudes.csv'));

if saveSummaryPlots
    plotAverages(trialResults, conditionSummary, outputDir, ...
        true, showSummaryPlots, plotConditionsTogether);

    plotAverages(trialResults, allSessionsSummary, outputDir, ...
        false, showSummaryPlots, plotConditionsTogether);
end

disp(conditionSummary);

%% ANALYSIS FUNCTIONS

function [amplitude, spectrum] = analyzeOneTrial(filename, stimulusHz, fps)
    disp("processing " + filename)

    % Extract defocus data from csv and convert timestamps to seconds.
    dataTable = readtable(filename, 'VariableNamingRule', 'preserve');
    defocus = double(dataTable.("Defocus (LCA corrected)"));
    pupil = double(dataTable.("Pupil Dia."));
    stamps = string(dataTable.("TimeStamp"));

    % Eventually need to implement better handling of missing data but
    % right now just throw it away and let matlab interpolation handle it
    stamps(startsWith(stamps, ".")) = extractAfter(stamps(startsWith(stamps, ".")), 1);
    stampsDT = datetime(stamps, "InputFormat",'HH:mm:ss.SSS');
    validTime = ~isnat(stampsDT);
    stampsDT = stampsDT(validTime);
    elapsedDT=(stampsDT-stampsDT(1));
    elapsedDT.Format ="mm:ss.SSS";
    t_seconds = seconds(elapsedDT);

    % find and fill invalid samples before interpolation and FFT analysis.
    defocus = defocus(validTime);
    pupil = pupil(validTime);

    validSample = isfinite(defocus) & isfinite(t_seconds) & pupil > 0;
    defocus(~validSample) = NaN;
    defocus = fillmissing(defocus, 'linear', 'SamplePoints', t_seconds);
    defocus = fillmissing(defocus, 'nearest'); % set missing end points equal to nearest neighbor
    defocus = defocus-mean(defocus); % subtract mean to zero-center the signal

    % interpolate defocus signal at even time intervals
    N = round(t_seconds(end) * fps);
    tGrid = (0:N-1)./fps;
    y = interp1(t_seconds, defocus, tGrid, 'linear');
    
    % fft - single-sided amplitude spectrum based on matlab tutorial 
    Y = fft(y);
    P2 = abs(Y/N);
    P1 = P2(1:floor(N/2)+1);
    if mod(N,2) == 0
        P1(2:end-1) = 2*P1(2:end-1);
    else
        P1(2:end) = 2*P1(2:end);
    end

    f = (fps/N)*(0:floor(N/2));
    
    % Find amplitude at the trial frequency
    amplitude = interp1(f, P1, stimulusHz, 'linear');
    
    % plotting data
    spectrum.timeS = tGrid;
    spectrum.defocus = y;

    spectrum.measuredTimeS = t_seconds;
    spectrum.measuredDefocus = defocus;

    spectrum.frequencyHz = f;
    spectrum.amplitude = P1;
    
    spectrum.stimulusFreqHz = stimulusHz;
    spectrum.tfAmplitude = amplitude;
end

function summary = averageTrials(trialResults, bySession)
    columns = {...
        'Subject', ...
        'Condition', ...
        'LContrast', ...
        'MContrast', ...
        'SContrast', ...
        'StimulusFreqHz'...
        };
    
    if bySession % if we want to look at average results per session
        columns = [{'Subject','Session'}, columns(2:end)];
    end
    
    % find and average across matching conditions
    conditions = unique(trialResults(:, columns), 'rows');
    nConditions = height(conditions);
    meanAmplitude = nan(nConditions, 1);
    sdAmplitude = nan(nConditions, 1);
    
    for c = 1:nConditions
        ix = trialResults.Subject == conditions.Subject(c) & ...
            trialResults.Condition == conditions.Condition(c) & ...
            trialResults.LContrast == conditions.LContrast(c) & ...
            trialResults.MContrast == conditions.MContrast(c) & ...
            trialResults.SContrast == conditions.SContrast(c) & ...
            trialResults.StimulusFreqHz == conditions.StimulusFreqHz(c);
        if bySession
            ix = ix & trialResults.Session == conditions.Session(c);
        end
    
        values = trialResults.AmplitudeDefocusD(ix);
        values = values(isfinite(values));
    
        % average results from like conditions
        meanAmplitude(c) = mean(values); 
        sdAmplitude(c) = std(values);
    end
    
    summary = conditions;
    summary.MeanAmplitudeDefocusD = meanAmplitude;
    summary.SDAmplitudeDefocusD = sdAmplitude;
    summary = sortrows(summary, columns);

end



