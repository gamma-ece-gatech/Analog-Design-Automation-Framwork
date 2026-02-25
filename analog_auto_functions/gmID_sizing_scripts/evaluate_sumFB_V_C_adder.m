function [possible, sizing_chart] = evaluate_sumFB_V_C_adder(weight1, weight2, Coptimal, PDK)   
    % This function takes the specifications for a capacitive adder for
    % voltages Vin1 and Vin2. This sizing function is used for adders that
    % will be eventually used to close a feedback loop.

    % Inputs:
    %   weight1 [num]: relative weight of Vin1 w.r.t. Vin2
    %   weight2 [num]: relative weight of Vin2 w.r.t. Vin1
    %   Coptimal [num]: optimal value for C1
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart of the adder with added/modified fields:
    %       topology [str]: sum cell hardware topology
    %       Av1 [num]: Vout/Vin1
    %       Av2 [num]: Vout/Vin2
    %       C1 [num]: capacitor between Vin1 & Vout
    %       C2 [num]: capacitor between Vin2 & Vout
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

    %% sizing the capacitor adder
    possible = 0; sizing_chart = struct();
    if ((weight1/weight2) > (Cmax/Cmin)) || ((weight1/weight2) < (Cmin/Cmax))
        % sizing not possible within capacitor limits
        return
    end

    if (weight1 == weight2)
        C1 = Coptimal; C2 = Coptimal;
    else
        C1 = Coptimal;
        C2 = C1*weight2/weight1;

        if (C2 > Cmax)
            C2 = Cmax;
            C1 = C2*weight1/weight2;
        elseif (C2 < Cmin)
            C2 = Cmin;
            C1 = C2*weight1/weight2;
        end
    end

    % calculate Av1 & Av2
    Av1 = C1/(C1 + C2);
    Av2 = C2/(C1 + C2);

    possible = 1;
    sizing_chart = struct('topology', "capacitive adder", 'Av1', Av1, 'Av2', Av2, 'C1', C1, 'C2', C2, 'VOH', Inf, 'VOL', -Inf); 
    
end