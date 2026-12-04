function plotAverages(trials, summary, outputDir, bySession, ...
        showSummaryPlots, plotConditionsTogether)

    % Default to the original tiled plots if the option is omitted.
    if nargin < 6
        plotConditionsTogether = false;
    end

    columns = {'Subject'};
    if bySession
        columns = {'Subject','Session'};
    end
    sessions = unique(summary(:, columns), 'rows');

    for s = 1:height(sessions)
        inSession = summary.Subject == sessions.Subject(s);
        inTrials = trials.Subject == sessions.Subject(s) & ...
            isfinite(trials.AmplitudeDefocusD);

        label = 'all sessions';
        name = sprintf('%s_all_sessions_condition_summary.png', ...
            char(sessions.Subject(s)));

        if bySession
            inSession = inSession & ...
                summary.Session == sessions.Session(s);
            inTrials = inTrials & ...
                trials.Session == sessions.Session(s);

            label = sprintf('session %d', sessions.Session(s));
            name = sprintf('%s_s%d_condition_summary.png', ...
                char(sessions.Subject(s)), sessions.Session(s));
        end

        S = summary(inSession, :);
        T = trials(inTrials, :);
        coneIndices = unique(S.Condition);

        if isempty(coneIndices)
            continue;
        end

        fig = figure('Visible', 'off', 'Color', 'w', ...
            'Position', [100 100 1050 800]);

        if plotConditionsTogether
            ax = axes('Parent', fig);
            hold(ax, 'on');
            % Representative colors for active cone combinations.
            % L -> red, M -> green, S -> blue.
            % These are plotting labels, not the perceived stimulus colors.
            colors = zeros(numel(coneIndices), 3);
            
            for q = 1:numel(coneIndices)
                C = S(S.Condition == coneIndices(q), :);
            
                activeCones = abs([C.LContrast(1), ...
                                   C.MContrast(1), ...
                                   C.SContrast(1)]) > 1e-8;
            
                if all(activeCones)
                    colors(q, :) = [0.20 0.20 0.20]; % L+M+S: dark gray
                elseif isequal(activeCones, [true true false])
                    colors(q, :) = [0.80 0.60 0.00]; % L+M: gold
                elseif isequal(activeCones, [true false true])
                    colors(q, :) = [0.75 0.15 0.75]; % L+S: magenta
                elseif isequal(activeCones, [false true true])
                    colors(q, :) = [0.00 0.60 0.70]; % M+S: cyan
                elseif isequal(activeCones, [true false false])
                    colors(q, :) = [0.85 0.15 0.15]; % L only: red
                elseif isequal(activeCones, [false true false])
                    colors(q, :) = [0.15 0.65 0.20]; % M only: green
                elseif isequal(activeCones, [false false true])
                    colors(q, :) = [0.15 0.30 0.85]; % S only: blue
                else
                    colors(q, :) = [0.60 0.60 0.60]; % no active cones
                end
            end

            % Use a different filename so tiled plots are not overwritten.
            name = strrep(name, '.png', '_combined.png');
        else
            nColumns = ceil(sqrt(numel(coneIndices)));
            nRows = ceil(numel(coneIndices) / nColumns);
            layout = tiledlayout(fig, nRows, nColumns, ...
                'Padding', 'compact');
        end

        for q = 1:numel(coneIndices)
            cone = coneIndices(q);
            C = sortrows(S(S.Condition == cone, :), ...
                'StimulusFreqHz');
            R = T(T.Condition == cone, :);

            conditionLabel = sprintf( ...
                'Condition %d: L=%.2f, M=%.2f, S=%.2f', ...
                cone, C.LContrast(1), C.MContrast(1), ...
                C.SContrast(1));

            if plotConditionsTogether
                color = colors(q, :);
            else
                ax = nexttile(layout);
                hold(ax, 'on');
                color = [0 0 1];

                scatter(ax, R.StimulusFreqHz, ...
                    R.AmplitudeDefocusD, 30, ...
                    [0.55 0.55 0.55], 'filled', ...
                    'HandleVisibility', 'off');
            end

            plot(ax, C.StimulusFreqHz, ...
                C.MeanAmplitudeDefocusD, '-o', ...
                'Color', color, ...
                'MarkerFaceColor', color, ...
                'LineWidth', 1.4, ...
                'DisplayName', conditionLabel);

            hasSD = isfinite(C.SDAmplitudeDefocusD);
            if any(hasSD)
                errorbar(ax, C.StimulusFreqHz(hasSD), ...
                    C.MeanAmplitudeDefocusD(hasSD), ...
                    C.SDAmplitudeDefocusD(hasSD), ...
                    'LineStyle', 'none', ...
                    'Color', color, ...
                    'LineWidth', 1.2, ...
                    'HandleVisibility', 'off');
            end

            grid(ax, 'on');
            xlabel(ax, 'Stimulus frequency (Hz)');
            ylabel(ax, '\Delta Defocus amplitude (D)');
            ylim(ax, [0 0.35]);

            if ~plotConditionsTogether
                title(ax, conditionLabel);
            end
        end

        plotTitle = sprintf('%s | %s: mean +/- SD', ...
            char(sessions.Subject(s)), label);

        if plotConditionsTogether
            title(ax, plotTitle);
            legend(ax, 'Location', 'eastoutside');
        else
            title(layout, plotTitle);
        end

        saveas(fig, fullfile(outputDir, name));

        if showSummaryPlots
            fig.Visible = 'on';
        else
            close(fig);
        end
    end
end