function plotOneTrial(spectrum, trial, plotDir)
    % Plot defocus vs time and fft
    fig = figure('Visible', 'off', 'Color', 'w');
    tiledlayout(fig, 2, 1);
    
    % Delta defocus vs time
    nexttile;
    plot(spectrum.timeS, spectrum.defocus, 'k-', 'LineWidth', 0.9);
    grid on;
    xlabel('Elapsed Time (s)');
    ylabel('Delta Defocous (diopters)');
    title('Defocus time series used for FFT');
    
    % frequency vs amplitude
    nexttile;
    plot(spectrum.frequencyHz, spectrum.amplitude, 'k-', 'LineWidth', 1);
    hold on;
    plot(spectrum.stimulusFreqHz, spectrum.tfAmplitude, ...
        'ro', 'MarkerFaceColor', 'r', 'MarkerSize', 8);
    grid on;
    xlim([0 min(3, spectrum.frequencyHz(end))]);
    xlabel('Frequency (Hz)');
    ylabel('Amplitude');
    legend('Amplitude spectrum', 'Stimulus frequency', 'Location', 'best');
    title(sprintf('Stimulus %.1f Hz: response amplitude %.4g', ...
        spectrum.stimulusFreqHz, spectrum.tfAmplitude));
    
    sgtitle(sprintf('%s | session %d | block %d | trial %d | condition %d', ...
        char(trial.Subject), trial.Session, ...
        trial.Block, trial.Trial, trial.Condition));
    name = sprintf('%s_s%d_b%d_t%03d_cone%d.png', ...
        char(trial.Subject), trial.Session, ...
        trial.Block, trial.Trial, trial.Condition);
    saveas(fig, fullfile(plotDir, name));
    close(fig);
end