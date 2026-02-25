function [possible, sizing_chart] = evaluate_integCo(BW, Rout, Resr, PDK)
    % This function takes the specifications for an output capacitor with
    % some finite ESR. The capacitive load value is calculated based on
    % Rout and BW. 

    % Inputs:
    %   BW [num]: desired pole value associated with output capacitor
    %   Rout [num]: expected node resistance at the output
    %   Resr [num]: expected ESR value for this capacitor
    %   PDK [str]: name of PDK used to size this system

    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart for the output capacitor:
    %       topology [str]: topology name
    %       Co [num]: Vout/Vin1
    %       Resr [num]: Vout/Vin2
    %       zco [num]: capacitor between Vin1 & Vout
    %       VOH [num]: maximum output voltage
    %       VOL [num]: minimum output voltage
    
    % GET PDK INFO:
    [valid_PDK, PDK_info] = get_PDK_info(PDK);
    if valid_PDK
        Cmin = PDK_info.Cmin;
        Cmax = PDK_info.Cmax;
    else
        fprintf(2, "ERROR: Invalid PDK specified! %s is not supported!\n", PDK);
        return
    end

    %% sizing the output capacitor
    possible = 0; sizing_chart = struct();

    % calculate Co
    Co = 1/2/pi/BW/Rout;

    % check Co value against limits
    if (Co <= Cmax) && (Co >= Cmin)
        possible = 1;

        % calculate ESR zero
        zco = 1/2/pi/Resr/Co;

        sizing_chart = struct('topology', "output capacitor", 'Co', Co, 'Resr', Resr, 'zco', zco, 'VOH', Inf, 'VOL', -Inf);      
    end    
end