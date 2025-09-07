function [waveform, t] = post_plot_tran_response(textfile, plot_flag)
    % Extract transient waveform and time vector from simulation data
    % produced via OCEAN script. The signal array is returned, alongside
    % its MATLAB graph w.r.t. time. 

    % Inputs:
    %   textfile [str]: path to .txt file storing waveform information
    %   plot_flag [bool]: if true, then also produce MATLAB plot for the
    %       transient response waveform

    % Outputs:
    %   waveform [num array]: signal waveform array (V)
    %   t [num array]: time array (s)

    % open textfile and extract strings
    fid = fopen(textfile);
    C = textscan(fid, '%s %s', 'headerlines', 3);
    % C: time (s)     waveform (V)
    fclose(fid);

    %% extract data from textfile
    time_cell = C{1};
    waveform_cell = C{2};

    num_matrix = size(time_cell);
    num = num_matrix(1);
    t = zeros(num, 1);
    waveform = zeros(num, 1);

    for i = 1:1:num
        % convert cell array of spectre strings  to numerical array
        t(i) = spectre2num(time_cell{i});
        waveform(i) = spectre2num(waveform_cell{i});
    end

    %% plot transient waveform
    if plot_flag
        % plot waveform vs. time array
        figure()
        title("Simulated Netlist Time-Domain Waveform")
        hold on
        plot(t, waveform);
        ylabel("Waveform (V)");
        xlabel("Time (s)");
        hold off
    end
end