function p = post_extract_gain_vid_curve(n, textfile, plot)
    % Extract the DC gain vs. vid curve from simulation data produced via
    % OCEAN script, using the form 1/(x^n). Plots the simulated and fitted
    % gain curves, and returns the polyfit coefficients.

    % NOTE: The polyfit coefficents p are for the fit of 1/gain. To
    % reconstruct the fitted curve, use 1./(polyval(p, vid)).

    % Inputs:
    %   n [int]: the order of the polynomial curve fit
    %   textfile [str]: path to .txt file storing waveform information
    %   plot [bool]: if true, then also produce MATLAB plot for the
    %       transient response waveform

    % Outputs:
    %   p [num array]: coefficients of the polynomial fit for the curve 1/gain

    % reading OCEAN data file:
    % open textfile and extract strings
    fid = fopen(textfile);
    C = textscan(fid, '%s %s', 'headerlines', 3);
    % C: time (s)     waveform (V)
    fclose(fid);
    
    % extract data from textfile
    vid_cell = C{1};
    gain_cell = C{2};
    
    num_matrix = size(vid_cell);
    num = num_matrix(1);
    vid = zeros(num, 1);
    gain = zeros(num, 1);
    
    for i = 1:1:num
        % convert cell array of spectre strings to numerical array
        vid(i) = spectre2num(vid_cell{i});
        gain(i) = spectre2num(gain_cell{i});
    end
    
    % remove all NaN rows from arrays and vid = 0
    index1 = isnan(gain); index2 = ~vid;
    gain(or(index1, index2)) = []; vid(or(index1, index2)) = [];
    
    % fitting gain curve into 1/(x^n) form
    p = polyfit(vid, (1./gain), n);
    gain_fit = 1./(polyval(p, vid));
    % gain_fit(1) = gain(1);

    % p = polyfit([vid(1) vid(end)], [gain(1) gain(end)], 1);
    % gain_fit = p(1).*vid + p(2);
    
    if plot
        % plot gain vs. vid curve
        figure()
        title("DC Gain vs. vid Curve")
        hold on
        plot(vid, gain);
        plot(vid, gain_fit);
        legend('Simulation', sprintf('Order %d Polyfit', n));
        ylabel("DC Gain");
        xlabel("Differential Input Voltage (V)");
        hold off
    end
end