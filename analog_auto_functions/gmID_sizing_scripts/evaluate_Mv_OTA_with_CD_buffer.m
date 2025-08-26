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
    %       VICM_minus_VOCM_buffer [num]: relationship between VICM & VOCM 
    %           for output buffer
    
    % FIXED SPECIFICATIONS:
    gmID_gm_const = 12; % balanced between weak and strong inversion
    gmID_load_const = 7; % strong inversion for high rop, low headroom consumption, and reduced system noise
    N_type = 1; % always N-type for now
    
    % PDK SPECIFICATION:
    if matches(PDK, "3400_180nm")
        if N_type
            cgso = 8.06e-10;
        else
            cgso = 6.52e-10;
        end
        tox = 4e-9;
        L = (180e-9).*(1:1:10);
        path = "gmID_automation/gmID_charts_180nm_0.4V";
        VDD = 5; VSS = 0; % V
        VTH = 0.5; % V % for 180nm, a transistor with no body effect has this approx. threshold
    elseif matches(PDK, "FreePDK_45nm_VTG")
        cgso = 1.1e-10;
        tox = 1.14e-9;
        L = (45e-9).*(1:1:10);
        path = "gmID_automation/gmID_charts_FreePDK_45nm_VTG_0.3V";
        VDD = 1.8; VSS = 0; % V
        VTH = 0.4; % V % much lower if L = Lmin, but threshold rapidly increases to 400mV with L
    else
        fprintf(2, "ERROR: Invalid PDK specified! %s is not supported!\n", PDK);
        return
    end
    
    %% wrap N vs. P as an if-else statement with chart select
    if N_type
        self_gain_Gm_chart = readtable(fullfile(path, 'self_gain_N_gmID.csv'));
        self_gain_L_chart = self_gain_Gm_chart;
        fT_Gm_chart = readtable(fullfile(path, 'fT_N_gmID.csv'));
        fT_L_chart = fT_Gm_chart;
        id_W_Gm_chart = readtable(fullfile(path, 'id_W_N_gmID.csv'));
        id_W_L_chart = id_W_Gm_chart;
        gmID_Gm_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'));
        gmID_L_chart = gmID_Gm_chart;
    else
        self_gain_L_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'));
        self_gain_Gm_chart = self_gain_L_chart;
        fT_L_chart = readtable(fullfile(path, 'fT_P_gmID.csv'));
        fT_Gm_chart = fT_L_chart;
        id_W_L_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'));
        id_W_Gm_chart = id_W_L_chart;
        gmID_L_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'));
        gmID_Gm_chart = gmID_L_chart;
    end

    %% GM/ID METHODOLOGY
    possible = 0;

    % size the buffer
    [possible_buffer, sizing_chart_buffer] = evaluate_Av_CD_buffer(1, fnd, CL, "N", PDK);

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

        % calculate 
        Cs = sizing_chart_OTA.Cout + sizing_chart_buffer.Cin;

        sizing_chart = struct('topology', sizing_chart_OTA.topology + " with CD buffer", 'Av', total_Av, ...
            'Gm', sizing_chart_OTA.Gm, 'OTA_gain', OTA_gain, 'gm_buffer', sizing_chart_buffer.gm_buffer, 'buffer_gain', buffer_gain, ...
            'W_gm', sizing_chart_OTA.W_gm, 'L_gm', sizing_chart_OTA.L_gm, 'W_load', sizing_chart_OTA.W_load, 'L_load', ...
            sizing_chart_OTA.L_load, 'buffer_W_gm', sizing_chart_buffer.W_gm, 'buffer_L_gm', sizing_chart_buffer.L_gm, ...
            'buffer_W_load', sizing_chart_buffer.W_load, 'buffer_L_load', sizing_chart_buffer.L_load, 'ID', sizing_chart_OTA.ID, ...
            'ID2', sizing_chart_buffer.ID, 'OTA_Rout', sizing_chart_OTA.Rout, 'Rin', sizing_chart_OTA.Rin, 'Rout', sizing_chart_buffer.Rout, ...
            'OTA_Cout', Cs, 'Cin', sizing_chart_OTA.Cin, 'Cout', sizing_chart_buffer.Cout, 'VOH', sizing_chart_buffer.VOH, ...
            'VOL', sizing_chart_buffer.VOL, 'pm', sizing_chart_OTA.pm, 'zmx', sizing_chart_OTA.zmx);
    end
end