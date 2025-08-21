function gain_DC = post_extract_DC_gain(textfile_mag)
    % Extract DC voltage gain magnitude from simulation data produced via 
    % OCEAN script. 

    % Inputs:
    %   textfile_gain [str]: path to .txt file storing magnitude information

    % Outputs:
    %   gain_DC [num]: DC gain in linear scale

    % open textfile and extract strings
    fid_mag = fopen(textfile_mag);
    Cmag = textscan(fid_mag, '%s %s', 'headerlines', 3);
    % C: frequency (Hz)     magnitude (dB)
    fclose(fid_mag);

    %% extract data from textfile
    % convert single result to number
    dB_gain = spectre2num(Cmag{2}{1});
    gain_DC = 10^(dB_gain/20);
end