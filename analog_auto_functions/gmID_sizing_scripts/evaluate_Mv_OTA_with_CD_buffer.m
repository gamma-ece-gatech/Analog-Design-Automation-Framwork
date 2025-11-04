function [possible, sizing_chart] = evaluate_Mv_OTA_with_CD_buffer(Av, GBW, fnd, CL, PDK)   
    % This function takes the specifications for a voltage amplifier
    % consisting of an appropriate OTA + a common-drain output buffer and
    % sizes it using the gm/ID methodology. The Mv cell is designed for
    % differential-to-single-ended operation. 

    % The goal is to meet the minimum specs while minimizing power.

    % Inputs:
    %   Av [num]: DC voltage gain
    %   GBW [num]: gain-bandwidth product of the system
    %   fnd [num]: non-dominant / output / buffer pole
    %   CL [num]: expected output load
    %   PDK [str]: name of PDK used to size this system

    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart of the OTA with added/modified fields:
    %       topology [str]: voltage gain cell hardware topology
    %       Av [num]: voltage gain
    %       gm_buffer [num]: transconductance of transconductor transistor
    %       OTA_gain [num]: OTA voltage gain
    %       OTA_Rout [num]: OTA output resistance
    %       OTA_Cout [num]: OTA output capacitance
    %       buffer_gain [num]: buffer voltage gain
    %       buffer_W_gm [num]: width of transconductor transistor
    %       buffer_L_gm [num]: length of transconductor transistor
    %       buffer_W_load [num]: width of load transistor
    %       buffer_L_load [num]: length of load transistor
    %       ID2 [num]: DC bias current for buffer stage
    %       Rout [num]: output resistance of the stage
    %       Cout [num]: output capacitance of the stage
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation
    %       VOH_OTA [num]: VOH of the OTA stage
    %       VOL_OTA [num]: VOL of the OTA stage
    %       VOH or VOL_minus_VICM [num]: VOH of OTA stage if it's
    %           defined, or VOL - VICM if VOL depends on VICM

    %% GM/ID METHODOLOGY
    possible = 0;

    % size the buffer
    [possible_buffer, sizing_chart_buffer] = evaluate_Av_CD_buffer(1, fnd, CL, "P", PDK);

    if ~possible_buffer
        fprintf(2, 'Buffer unable to be generated in Mv cell!\n');
        return
    end

    % write gm/ID calculations for the OTA stage
    gm_OTA = GBW*2*pi*sizing_chart_buffer.Cin;

    % size OTA
    % try 5T OTA, then telescopic OTA, then folded-cascode OTA
    [possible_OTA, sizing_chart_OTA] = evaluate_Gm_5T_OTA(gm_OTA, Av, -1, 0, PDK);
    if ~possible_OTA
        [possible_OTA, sizing_chart_OTA] = evaluate_Gm_telescopic_OTA(gm_OTA, Av, -1, 0, PDK);
    end
    if ~possible_OTA
        [possible_OTA, sizing_chart_OTA] = evaluate_Gm_folded_cascode_OTA(gm_OTA, Av, -1, 0, PDK);
    end
    if ~possible_OTA
        fprintf(2, 'OTA unable to be generated in Mv cell!\n');
    end

    % evaluate sizing possibility 
    possible = possible_buffer & possible_OTA;

    if possible
        % calculate gains
        buffer_gain = sizing_chart_buffer.Av;
        OTA_gain = sizing_chart_OTA.Gm*sizing_chart_OTA.Rout;
        total_Av = OTA_gain*buffer_gain;

        % calculate other parameters
        Cs = sizing_chart_OTA.Cout + sizing_chart_buffer.Cin;
        VOL_minus_VICM = sizing_chart_OTA.VOL_minus_VICM - sizing_chart_buffer.VICM_minus_VOCM;

        sizing_chart = struct('topology', sizing_chart_OTA.topology + " with CD buffer", 'Av', total_Av, ...
            'Gm', sizing_chart_OTA.Gm, 'OTA_gain', OTA_gain, 'gm_buffer', sizing_chart_buffer.gm_buffer, 'buffer_gain', buffer_gain, ...
            'W_gm', sizing_chart_OTA.W_gm, 'L_gm', sizing_chart_OTA.L_gm, 'W_load', sizing_chart_OTA.W_load, 'L_load', ...
            sizing_chart_OTA.L_load, 'buffer_W_gm', sizing_chart_buffer.W_gm, 'buffer_L_gm', sizing_chart_buffer.L_gm, ...
            'buffer_W_load', sizing_chart_buffer.W_load, 'buffer_L_load', sizing_chart_buffer.L_load, 'ID', sizing_chart_OTA.ID, ...
            'ID2', sizing_chart_buffer.ID, 'OTA_Rout', sizing_chart_OTA.Rout, 'Rin', sizing_chart_OTA.Rin, 'Rout', sizing_chart_buffer.Rout, ...
            'OTA_Cout', Cs, 'Cin', sizing_chart_OTA.Cin, 'Cout', sizing_chart_buffer.Cout, 'pm', sizing_chart_OTA.pm, 'zmx', sizing_chart_OTA.zmx, ...
            'VOH', sizing_chart_buffer.VOH);

        if isfield(sizing_chart_OTA, "VOL")
            sizing_chart.VOL = sizing_chart_buffer.VOL;
        else
            sizing_chart.VOL_minus_VICM = VOL_minus_VICM;
        end
    end
end