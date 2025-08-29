function [possible, sizing_chart] = evaluate_integCo(BW, Rout, Resr)
    % This function takes the specifications for an output capacitor with
    % some finite ESR. The capacitive load value is calculated based on
    % Rout and BW. 

    % Inputs:
    %   BW [num]: desired pole value associated with output capacitor
    %   Rout [num]: expected node resistance at the output
    %   Resr [num]: expected ESR value for this capacitor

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
    
    % FIXED SPECIFICATIONS:
    % VDD = 5; VSS = 0; % V
    Cmin = 100e-15; Cmax = 1e-3;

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