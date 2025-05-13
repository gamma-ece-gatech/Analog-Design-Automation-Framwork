function [possible, sizing_chart] = evaluate_Av_C_divider(Av, Coptimal, CL)   
    % This function takes the specifications for a capacitive divider. 
    % The capacitance (and thus gain) range used is fixed.

    % Note: We size with CL in account, i.e., C2 effective is C2 + CL. Thus
    % the DC gain produced may seem inaccurate until CL is loaded. 

    % Inputs:
    %   Av: DC voltage gain
    %   Coptimal: optimal capacitor value for C1
    %   CL: expected load

    % Outputs:
    %   possible: boolean value that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart: sizing chart of the OTA with added/modified fields:
    %       topology: voltage gain cell hardware topology
    %       Av: voltage gain
    %       C1: capacitor between Vin & Vout
    %       C2: capacitor between Vout & AC gnd
    %       Rin: input resistance of the stage
    %       Rout: output resistance of the stage
    %       Cin: input capacitance of the stage
    %       Cout: output capacitance of the stage
    %       VOH: maximum output voltage before we exit saturation
    %       VOL: minimum output voltage before we exit saturation
    
    % FIXED SPECIFICATIONS:
    Cmin = 100e-15; Cmax = 10e-12;
    % Coptimal = 1e-12; % ideal value for C1

    %% specify design limits
    Av_min = Cmin/(Cmin + Cmax);
    Av_max = Cmax/(Cmin + Cmax);

    % sizing the capacitor divider
    possible = 0; sizing_chart = struct();

    % check against design limits
    if (Av > Av_max) || (Av < Av_min)
        return;
    end
    
    % Av = C1/(C1 + C2)
    C1 = Coptimal;
    C2 = C1*(1 - Av)/Av - CL;
    if C2 > Cmax
        C2 = Cmax;
        C1 = (C2 + CL)*Av/(1 - Av);
    elseif C2 < Cmin
        C1 = Cmax;
        C2 = C1*(1 - Av)/Av - CL;
    end

    % calculate Av
    cap_gain = C1/(C1 + C2);

    % calculate Cin & Cout
    Cin = 1/(1/C1 + 1/C2);
    Cout = C1 + C2;

    possible = 1;
    sizing_chart = struct('topology', "capacitive divider", 'Av', cap_gain, 'C1', C1, 'C2', C2, 'Rin', Inf, 'Rout', Inf, 'Cin', Cin, 'Cout', Cout, 'VOH', Inf, 'VOL', -Inf); 
    
end