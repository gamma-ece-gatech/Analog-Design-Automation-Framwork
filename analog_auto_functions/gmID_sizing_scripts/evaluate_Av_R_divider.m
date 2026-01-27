function [possible, sizing_chart] = evaluate_Av_R_divider(Av, vocm, iQ, RL, PDK)   
    % This function takes the specifications for a resistive divider. 
    % The resistive (and thus gain) range used is fixed.

    % Note: We size with RL in account, i.e., R2 effective is R2 || RL. Thus
    % the DC gain produced may seem inaccurate until RL is loaded. 

    % Inputs:
    %   Av [num]: DC voltage gain
    %   vocm [num]: expected/desired output voltage DC level
    %   iQ [num]: expected/desired quiescent current draw
    %   RL [num]: expected load resistance
    %   PDK [str]: name of PDK used to size this system

    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart of the resistive divider
    %       topology [str]: voltage gain cell hardware topology
    %       Av [num]: voltage gain
    %       R1 [num]: resistor between Vin & Vout
    %       R2 [num]: resistor between Vout & AC gnd
    %       Rin [num]: input resistance of the stage
    %       Rout [num]: output resistance of the stage
    %       Cin [num]: input capacitance of the stage
    %       Cout [num]: output capacitance of the stage
    %       iQ [num]: expected/desired quiescent current draw
    %       VICM [num]: expected input common-mode voltage level
    %       VOCM [num]: expected output common-mode voltage level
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

    %% specify design limits
    Av_min = Rmin/(Rmin + Rmax);
    Av_max = Rmax/(Rmin + Rmax);

    % sizing the resistive divider
    possible = 0; sizing_chart = struct();

    % check against design limits
    if (Av > Av_max) || (Av < Av_min)
        return;
    end
    
    % Av = R2/(R1 + R2)
    if isfinite(RL)
        % calculate R2 s.t. we satisfy vocm & iQ
        R2eff = vocm/iQ;
        R1 = R2eff*(1 - Av)/Av;    
        R2 = R2eff*RL/(RL - Reff);
           
        if R2 > Rmax
            R2 = Rmax;
            R2eff = RL*R2/(RL + R2);
            R1 = (1 - Av)*R2eff/Av;
        elseif R2 < Cmin
            R1 = Rmax;
            R2eff = Av*R1/(1 - Av);
            R2 = R2eff*RL/(RL - Reff);
        end
    
        % calculate Av
        res_gain = R2eff/(R1 + R2eff);
    
        % calculate Rin & Rout
        Rin = R1 + R2eff;
        Rout = R1*R2eff/(R1 + R2eff);
    else
        % calculate R2 s.t. we satisfy vocm & iQ
        R2 = vocm/iQ;
        R1 = R2*(1 - Av)/Av;  
    
        if R2 > Rmax
            R2 = Rmax;
            R1 = (1 - Av)*R2/Av;
        elseif R2 < Rmin
            R1 = Rmax;
            R2 = Av*R1/(1 - Av);
        end
    
        % calculate Av
        res_gain = R2/(R1 + R2);
    
        % calculate Rin & Rout
        Rin = R1 + R2;
        Rout = R1*R2/(R1 + R2);
    end

    % calculate VICM/VOCM
    VICM = (R1 + R2)*iQ;
    VOCM = R2*iQ;

    possible = 1;
    sizing_chart = struct('topology', "resistive divider", 'Av', res_gain, 'R1', R1, 'R2', R2, 'iQ', iQ, ...
        'Rin', Rin, 'Rout', Rout, 'Cin', 0, 'Cout', 0, 'VICM', VICM, 'VOCM', VOCM, 'VOH', Inf, 'VOL', -Inf); 
    
end