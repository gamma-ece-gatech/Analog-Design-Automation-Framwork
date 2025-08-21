function oppoint = post_extract_oppoint(textfile)
    % Extract oppoint from simulation data produced via OCEAN script.

    % Inputs:
    %   textfile [str]: path to .txt file storing operating point data

    % Outputs:
    %   oppoint [num]: whatever operating point was simulated for previously

    % open textfile and extract strings (should be singular string)
    fid = fopen(textfile);
    C = textscan(fid, '%s', 'headerlines', 2);
    % C: frequency (Hz)     output impedance (dB Ohms)
    fclose(fid);

    % convert single result to number
    oppoint_spectre = C{1}{1};
    oppoint = spectre2num(oppoint_spectre);
end