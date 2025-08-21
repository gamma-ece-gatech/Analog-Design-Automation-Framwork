function [gain_mag, gain_phase, s] = post_plot_gain_mag_phase(textfile_mag, textfile_phase, plot)
    % Extract voltage gain magnitude and phase from simulation data
    % produced via OCEAN script. The magnitude & phase arrays are returned,
    % alongside their MATLAB graphs w.r.t. log frequency.

    % Inputs:
    %   textfile_gain [str]: path to .txt file storing magnitude information
    %   textfile_phase [str]: path to. txt file storing phase information
    %   plot [bool]: if true, then also produce MATLAB plot for the
    %       transient response waveform

    % Outputs:
    %   gain_mag [num array]: gain magnitude array (dB)
    %   gain_phase [num array]: gain phase array (deg)
    %   s [num array]: frequency array (Hz)

    % open textfile and extract strings
    fid_mag = fopen(textfile_mag);
    Cmag = textscan(fid_mag, '%s %s', 'headerlines', 3);
    % C: frequency (Hz)     magnitude (dB)
    fclose(fid_mag);

    fid_phase = fopen(textfile_phase);
    Cphase = textscan(fid_phase, '%s %s', 'headerlines', 3);
    % C: frequency (Hz)     phase (deg)
    fclose(fid_phase);

    %% extract data from textfile
    freq_cell = Cmag{1}; % phase & magnitude arrays should have the same frequency x-axis
    mag_cell = Cmag{2};
    phase_cell = Cphase{2};

    num_matrix = size(freq_cell);
    num = num_matrix(1);
    s = zeros(num, 1);
    gain_mag = zeros(num, 1);
    gain_phase = zeros(num, 1);

    for i = 1:1:num
        % convert cell array of spectre strings  to numerical array
        s(i) = spectre2num(freq_cell{i});
        gain_mag(i) = spectre2num(mag_cell{i});
        gain_phase(i) = spectre2num(phase_cell{i});
    end
    
    %% plot gain phase & magnitude
    if plot
        % plot gain mag vs. log frequency
        s_log = log10(s);
    
        figure()
        title("Simulated Netlist Bode Response")
        hold on
        yyaxis left
        plot(s_log, gain_mag);
        ylabel("Magnitude (dB)");
        yyaxis right
        plot(s_log, gain_phase);
        ylabel("Phase (deg)");
        xlabel("Log Frequency (Hz)");
        hold off
    end
end