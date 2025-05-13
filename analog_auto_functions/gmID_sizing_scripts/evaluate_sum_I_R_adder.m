function [possible, sizing_chart] = evaluate_sum_I_R_adder(Rweight)   
    % This function takes the specifications for a resistive adder for
    % currents Iin1 and Iin2.

    % Inputs:
    %   Rweight: resistance between Iin1/Iin2 and Iout ports

    % Outputs:
    %   possible: boolean value that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart: sizing chart of the adder with added/modified fields:
    %       topology: sum cell hardware topology
    %       Ai1: current gain Iout/Iin1
    %       Ai2: current gain Iout/Iin2
    %       R1: resistor between Iin1 & Iout
    %       R2: resistor between Iin2 & Iout
    %       Cout: output capacitance of the stage
    %       VOH: maximum output voltage before we exit saturation
    %       VOL: minimum output voltage before we exit saturation

    
    % FIXED SPECIFICATIONS:
    % VDD = 5; VSS = 0; % V
    Rmin = 0; Rmax = 500e3;

    %% sizing the current adder
    possible = 0; sizing_chart = struct();

    % check against design limits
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