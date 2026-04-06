function [possible, sizing_chart] = evaluate_sum_I_R_adder(R1, R2, PDK)   
    % This function takes the specifications for a resistive adder for
    % currents Iin1 and Iin2.

    % Inputs:
    %   R1 [num]: resistor between Iin1 & Iout
    %   R2 [num]: resistor between Iin2 & Iout
    %   PDK [str]: name of PDK used to size this system

    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart of the current summer
    %       topology [str]: sum cell hardware topology
    %       Ai1 [num]: current gain Iout/Iin1
    %       Ai2 [num]: current gain Iout/Iin2
    %       R1 [num]: resistor between Iin1 & Iout
    %       R2 [num]: resistor between Iin2 & Iout
    %       Cout [num]: output capacitance of the stage
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation

    % GET PDK INFO:
    [valid_PDK, PDK_info] = get_PDK_info(PDK);
    if valid_PDK
        % Rmin = PDK_info.Rmin;
        Rmin = 0; % can skip the resistor if necessary
        Rmax = PDK_info.Rmax;
    else
        error("ERROR: Invalid PDK specified! %s is not supported!", PDK);
    end

    %% sizing the current adder
    % check against design limits
    if (R1 < Rmin) || (R1 > Rmax)
        error("R1 exceeds resistance limits!")
    end
    if (R2 < Rmin) || (R2 > Rmax)
        error("R2 exceeds resistance limits!")
    end

    % calculate Av1 & Av2
    Ai1 = 1; Ai2 = 1;

    possible = 1;
    sizing_chart = struct('topology', "resisitive adder", 'Ai1', Ai1, 'Ai2', Ai2, 'R1', R1, 'R2', R2, 'VOH', Inf, 'VOL', -Inf); 
    
end