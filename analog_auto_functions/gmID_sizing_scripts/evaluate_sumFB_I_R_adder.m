function [possible, sizing_chart] = evaluate_sumFB_I_R_adder(Rweight, PDK)   
    % This function takes the specifications for a resistive adder for
    % currents Iin1 and Iin2. This sizing function is used for adders that
    % will be eventually used to close a feedback loop.

    % Inputs:
    %   Rweight1 [num]: resistance between Iin1/Iin2 and Iout ports
    %   PDK [str]: name of PDK used to size this system

    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart of the adder with added/modified fields:
    %       topology [str]: sum cell hardware topology
    %       Ai1 [num]: current gain Iout/Iin1
    %       Ai2 [num]: current gain Iout/Iin2
    %       R1 [num]: resistor between Iin1 & Iout
    %       R2 [num]: resistor between Iin2 & Iout
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation
    
    % GET PDK INFO:
    [valid_PDK, PDK_info] = get_PDK_info(PDK);
    if valid_PDK
        Rmin = PDK_info.Rmin;
        Rmax = PDK_info.Rmax;
    else
        fprintf(2, "ERROR: Invalid PDK specified! %s is not supported!\n", PDK);
        return
    end

    %% sizing the resistive adder
    possible = 0; sizing_chart = struct();
    if (Rweight < Rmin) || (Rweight > Rmax)
        % sizing not possible within resistor limits
        return
    end

    R1 = Rweight; R2 = Rweight;

    % calculate Av1 & Av2
    Ai1 = 1; Ai2 = 1;

    possible = 1;
    sizing_chart = struct('topology', "resisitive adder", 'Ai1', Ai1, 'Ai2', Ai2, 'R1', R1, 'R2', R2, 'VOH', Inf, 'VOL', -Inf); 
    
end