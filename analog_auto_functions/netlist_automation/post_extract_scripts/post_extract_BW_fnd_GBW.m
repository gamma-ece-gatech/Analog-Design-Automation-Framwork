function [BW, fnd, GBW] = post_extract_BW_fnd_GBW(textfile)
    % Extract bandwidth, non-dominant pole, and gain-bandwidth product
    % from simulation data produced via OCEAN script.

    % Inputs:
    %   textfile [str]: path to .txt file storing output data

    % Outputs:
    %   BW [num]: system gain bandwidth (Hz)
    %   fnd [num]: system gain non-dominant pole (Hz)
    %   GBW [num]: system gain-bandwidth product (Hz)

    % open textfile and extract strings
    fid = fopen(textfile);
    C = textscan(fid, '%s %s %s', 'headerlines', 2);
    % C: BW (Hz)    fnd (Hz)    GBW (Hz)
    fclose(fid);

    % convert data to numbers
    BW_spectre = C{1}{1};
    BW = spectre2num(BW_spectre);

    fnd_spectre = C{2}{1};
    fnd = spectre2num(fnd_spectre);

    GBW_spectre = C{3}{1};
    GBW = spectre2num(GBW_spectre);

end