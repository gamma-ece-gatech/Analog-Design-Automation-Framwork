function [possible, sizing_chart] = evaluate_Av_C_divider(Av, Coptimal, CL, PDK)   
    % This function takes the specifications for a capacitive divider. 
    % The capacitance (and thus gain) range used is fixed.

    % Note: We size with CL in account, i.e., C2 effective is C2 + CL. Thus
    % the DC gain produced may seem inaccurate until CL is loaded. 

    % Inputs:
    %   Av [num]: DC voltage gain
    %   Coptimal [num]: optimal capacitor value for C1
    %   CL [num]: expected load capacitance
    %   PDK [str]: name of PDK used to size this system

    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart of capacitive divider
    %       topology [str]: voltage gain cell hardware topology
    %       Av [num]: voltage gain
    %       C1 [num]: capacitor between Vin & Vout
    %       C2 [num]: capacitor between Vout & AC gnd
    %       Rin [num]: input resistance of the stage
    %       Rout [num]: output resistance of the stage
    %       Cin [num] input capacitance of the stage
    %       Cout [num]: output capacitance of the stage
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation
    
    % GET PDK INFO:
    [valid_PDK, PDK_info] = get_PDK_info(PDK);
    if valid_PDK
        Cmin = PDK_info.Cmin;
        Cmax = PDK_info.Cmax;
    else
        fprintf(2, "ERROR: Invalid PDK specified! %s is not supported!\n", PDK);
        return
    end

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