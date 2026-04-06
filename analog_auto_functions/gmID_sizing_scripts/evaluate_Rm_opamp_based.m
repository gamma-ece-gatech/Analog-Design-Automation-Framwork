function [possible, sizing_chart] = evaluate_Rm_opamp_based(Rm, Av, BW, Cs, CL, PDK)   
    % This function takes the specifications for a transimpedance amplifier
    % consisting of an appropriate op-amp + feedback resistor and
    % sizes it using the gm/ID methodology.

    % The goal is to meet the minimum specs while minimizing power.

    % Inputs:
    %   Rm [num]: DC transimpedance gain target
    %   Av [num]: minimum op-amp DC gain
    %   BW [num]: minimum open-loop gain
    %   Cs [num]: internal stabilization capacitor value
    %   CL [num]: expected output load
    %   PDK [str]: name of PDK used to size this system

    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart of the op-amp with added/modified fields:
    %       topology [str]: voltage gain cell hardware topology
    %       Rm [num]: transimpedance gain
    %       Rf [num]: feedback resistor value
    %       Av_opamp [num]: op-amp voltage gain
    %       Rs [num]: R value of dominant pole
    %       Cs [num]: (loaded) value of internal stabilization capacitance
    %       Rout_opamp [num]: op-amp output resistance
    %       Rin [num]: input resistance of the stage
    %       Cin [num]: input capacitance of the stage
    %       Rout [num]: output resistance of the stage
    %       Cout [num]: output capacitance of the stage
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation
    
    
    % GET PDK INFO:
    [valid_PDK, PDK_info] = get_PDK_info(PDK);
    if valid_PDK
        Rmin = PDK_info.Rmin;
        Rmax = PDK_info.Rmax;
    else
        error("ERROR: Invalid PDK specified! %s is not supported!", PDK);
    end

    %% GM/ID METHODOLOGY
    % size feedback resistor
    if (Rm > Rmax) || (Rm < Rmin)
        error('Requested feedback resistance %0.3e out of %0.3e to %0.3e resistance range!', Rm, Rmin, Rmax);
    else
        Rf = Rm;
    end

    % size op-amp 
    [possible, sizing_chart_opamp] = evaluate_Av_OTA_with_CD_buffer(Av, BW, Cs, CL, "N", PDK);
    if ~possible
        error('Op-amp unable to be generated in Rm cell!');
    end

    if possible
        % calculate parameters
        Av_opamp = sizing_chart_opamp.Av;
        real_Rm = -Rf*Av_opamp/(Av_opamp + 1);
        Rin = Rf/(1 + Av_opamp);
        Cin = sizing_chart_opamp.Cin; % *(1 + Av_opamp); because the input pole is only reduced by (1 + Av), which is handled by Rin
        Rout = eval_parallel([Rf, sizing_chart_opamp.Rout])/(1 + Av_opamp);
        Cout = sizing_chart_opamp.Cout; % *(1 + Av_opamp); because the output pole is only reduced by (1 + Av), which is handled by Rout

        sizing_chart = struct('topology', "TIA with " + sizing_chart_opamp.topology, "Rm", real_Rm, "Rf", Rf, ...
            "Av_opamp", Av_opamp, "Rs", sizing_chart_opamp.Rs, "Cs", sizing_chart_opamp.Cs, ...
            "Rout_opamp", sizing_chart_opamp.Rout, "Rin", Rin, "Cin", Cin, "Rout", Rout, "Cout", Cout, ...
            "VOH", sizing_chart_opamp.VOH, "VOL", sizing_chart_opamp.VOL);
    end
end