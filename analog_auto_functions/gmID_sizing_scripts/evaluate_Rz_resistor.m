function [possible, sizing_chart] = evaluate_Rz_resistor(desired_Rz, RL)   
    % This function takes the specifications for a resistor.
    % This gives the intentional Rz needed given an expected shunt load.

    % Note: We size with RL in account, i.e., Rz effective is Rz || RL. Thus
    % the DC gain produced may seem inaccurate until RL is loaded. 

    % Inputs:
    %   Av: DC voltage gain
    %   desired_Rz: desired node impedance
    %   RL: expected load

    % Outputs:
    %   possible: boolean value that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart: sizing chart of the OTA with added/modified fields:
    %       topology: voltage gain cell hardware topology
    %       Rz: intentional Rz
    %       Rin: input resistance of the stage
    %       Rout: output resistance of the stage
    %       Cin: input capacitance of the stage
    %       Cout: output capacitance of the stage
    %       VOH: maximum output voltage before we exit saturation
    %       VOL: minimum output voltage before we exit saturation
   

    %% picking intentional Rz:
    possible = 0; sizing_chart = struct();

    % calculate Rz so that it's finite
    if (desired_Rz <= 0) || (RL <= 0) || (desired_Rz == Inf) || (RL < desired_Rz)
        return
    end

    % sizing algorithm
    if (RL == Inf)
        Rz = desired_Rz;
    else
        Rz = desired_Rz*RL/(RL - desired_Rz);
    end

    possible = 1;
    sizing_chart = struct('topology', "resistor", 'Rz', Rz, 'Rin', Rz, 'Rout', Rz, 'Cin', 0, 'Cout', 0, 'VOH', Inf, 'VOL', -Inf); 
    
end