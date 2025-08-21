function [Cin, Cout, Cs] = post_extract_caps(textfile)
    % Extract Cin, Cout, and Cs (if it exists) from simulation data 
    % produced via OCEAN script.

    % Inputs:
    %   textfile [str]: path to .txt file storing capacitance data

    % Outputs:
    %   Cin [num]: input capacitance
    %   Cout [num]: output capacitance
    %   Cs [num]: compensation capacitance (0 if it doesn't exist)

    % open textfile and extract strings
    fid = fopen(textfile);
    C = textscan(fid, '%s %s %s', 'headerlines', 2);
    % C: Cin (F)    Cout (F)    Cs (F)
    fclose(fid);

    % extract Cin
    Cin_spectre = C{1}{1};
    Cin = spectre2num(Cin_spectre);

    % extract Cout
    Cout_spectre = C{2}{1};
    Cout = spectre2num(Cout_spectre);

    % extract Cs, if it exists
    Cs_spectre = C{3}{1};
    if isempty(Cs_spectre)
        Cs = 0;
    else
        Cs = spectre2num(Cs_spectre);
    end
   
end