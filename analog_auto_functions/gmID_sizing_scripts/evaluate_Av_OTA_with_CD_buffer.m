function [possible, sizing_chart] = evaluate_Av_OTA_with_CD_buffer(Av, GBW, Cs, CL, NP, PDK)   
    % This function takes the specifications for a voltage amplifier
    % consisting of an appropriate OTA + a common-drain output buffer and
    % sizes it using the gm/ID methodology. The voltage amplifier is
    % internally stabilized with a set capacitance Cs. 

    % The goal is to meet the minimum specs while minimizing power.

    % NOTE: If Gm is specified, Cs is ignored. Otherwise, if Gm = 0, 
    % then Gm is calculated from specified Cs & GBW.

    % Inputs:
    %   Av [num]: DC voltage gain
    %   GBW [num]: minimum required gain-bandwidth product
    %   Cs [num]: internal stabilization capacitor value
    %   CL [num]: expected output load
    %   NP [str]: "N" if buffer is NMOS; "P" if buffer is PMOS
    %   PDK [str]: name of PDK used to size this system

    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart of the OTA with added/modified fields:
    %       topology [str]: voltage gain cell hardware topology
    %       Av [num]: voltage gain
    %       gm_buffer [num]: transconductance of transconductor transistor
    %       buffer_gain [num]: buffer voltage gain
    %       OTA_gain [num]: OTA voltage gain
    %       Rs [num]: R value of dominant pole
    %       Cs [num]: (loaded) value of internal stabilization capacitance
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

    % determine device type
    if matches(NP, "N")
        N_type = 1;
    elseif matches(NP, "P")
        N_type = 0;
    else
        error("Argument NP must be either 'N' or 'P' to indicate NMOS or PMOS device type!");
    end
    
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
        self_gain_Gm_chart = readtable(fullfile(path, 'self_gain_N_gmID.csv'), 'ReadVariableNames', false);
        self_gain_L_chart = self_gain_Gm_chart;
        fT_Gm_chart = readtable(fullfile(path, 'fT_N_gmID.csv'), 'ReadVariableNames', false);
        fT_L_chart = fT_Gm_chart;
        id_W_Gm_chart = readtable(fullfile(path, 'id_W_N_gmID.csv'), 'ReadVariableNames', false);
        id_W_L_chart = id_W_Gm_chart;
        gmID_Gm_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'), 'ReadVariableNames', false);
        gmID_L_chart = gmID_Gm_chart;
    else
        self_gain_L_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'), 'ReadVariableNames', false);
        self_gain_Gm_chart = self_gain_L_chart;
        fT_L_chart = readtable(fullfile(path, 'fT_P_gmID.csv'), 'ReadVariableNames', false);
        fT_Gm_chart = fT_L_chart;
        id_W_L_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'), 'ReadVariableNames', false);
        id_W_Gm_chart = id_W_L_chart;
        gmID_L_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'), 'ReadVariableNames', false);
        gmID_Gm_chart = gmID_L_chart;
    end

    %% GM/ID METHODOLOGY
    possible = 0; sizing_chart = struct();

    % write gm/ID parameter equations
    % if Gm == 0
    gm_OTA = GBW*2*pi*Cs;
    % else
    %     gm_OTA = Gm;
    % end

    % no constraint on self gain? Av = self_gain/(1 + self_gain) roughly
    % pick arbitrary self gain minimum
    self_gain_min = 10; % doesn't need that much accuracy
    fT_min = 10*GBW;
    gm_min = fnd*2*pi*CL;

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
        error('OTA unable to be generated in Av cell!');
        return % not possible to generate an OTA that means gain & gm requirements
    end

    % then size the buffer
    % first, size the transconductor
    for i = 1:1:length(L)
        % loop through lengths from smallest --> largest

        % find gm/ID in chart closest to gmID_gm_const
        gmID_array = self_gain_Gm_chart.(2*i - 1);
        [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
        self_gain_gm = self_gain_Gm_chart(closest_index, 2*i).(1);

        % check that gm/ID & L combination and ensure that fT/BW ratio is met 
        fT_gm = fT_Gm_chart(closest_index, 2*i).(1);

        % make sure we meet specs
        if (self_gain_gm < self_gain_min) || (fT_gm < fT_min)
            continue;
        else
            L_gm = L(i);    

            % calculate ID
            ID = sizing_chart_OTA.ID; % to ensure stage 1 slews first
            gm = (gmID_array(closest_index))*ID; 

            if gm < gm_min
                ID = gm_min/(gmID_array(closest_index));
                gm = gm_min;
            end
                       
            % extract W
            id_W_gm = id_W_Gm_chart(closest_index, 2*i).(1);
            W_gm = abs(ID/id_W_gm); % transconductor successfully sized

            % if W_gm is too small, increase ID & gm until it's sufficient
            if W_gm < L(1)
                W_gm = L(1);
                ID = W_gm*abs(id_W_gm);
                gm = (gmID_array(closest_index))*ID;
            end

            % get VGS of transconductor for VICM & headroom calculation
            VGS_Gm = abs(gmID_Gm_chart(closest_index, 2*i-1)).(1);
            
            % exit transconductor gm/ID search
        end

        % now size the load
        self_gain_load_min = self_gain_min*gmID_load_const/gmID_gm_const;

        for j = 1:1:length(L) % look for smallest (L) load that meets requirements
            % minimize capacitance
            % find gm/ID in chart closest to gmID_load_const
            gmID_array = self_gain_L_chart.(2*j - 1);
            [~, closest_index] = min(abs(gmID_array - gmID_load_const));

            self_gain_load = self_gain_L_chart(closest_index, 2*j).(1);
            fT_load = fT_L_chart(closest_index, 2*j).(1);

            if (self_gain_load >= self_gain_load_min) && (fT_load >= fT_min)
                % check that self gain is met
                L_load = L(j);        

                % calculate gm & ro
                gm_load = (gmID_array(closest_index))*ID; 
                ro_load = self_gain_load/gm_load;

                % extract W, knowing ID_min, gm/ID, and ID/W
                id_W_load = id_W_L_chart(closest_index, 2*j).(1);
                W_load = abs(ID/id_W_load); % load successfully sized

                % if W_gm is too small, set to minimum size
                if W_load < L(1)
                    W_load = L(1);
                end

                % exit transconductor gm/ID search
                possible = 1;

                % get VGS of load for headroom calculation
                VGS_L = abs(gmID_L_chart(closest_index, 2*j-1)).(1);

                break;
            end
        end

        if possible
            % calculate output impedance
            Rout = 1/(1/ro_load + gm);

            % calculate gains
            buffer_gain = gm*Rout;
            OTA_gain = sizing_chart_OTA.Gm*sizing_chart_OTA.Rout;
            total_Av = OTA_gain*buffer_gain;

            if N_type
                % calculate Cs & Cout
                % [~, cgd_gm] = calculate_cgs_cgd(W_gm, L_gm, cgso, tox);
                [~, cgd_load] = calculate_cgs_cgd(W_load, L_load, cgso, tox);
                Cout = cgd_load;

                % calculate VOH & VOL
                VOH = VDD - (VGS_Gm - VTH);
                VOL = VSS + (VGS_L - VTH);
            else
                % calculate Cin & Cout
                % [~, cgd_gm] = calculate_cgs_cgd(W_gm, L_gm, cgso, tox);
                [~, cgd_load] = calculate_cgs_cgd(W_load, L_load, cgso, tox);
                Cout = cgd_load;

                % calculate VOH & VOL_minus_VICM
                VOH = VDD - (VGS_L - VTH);
                VOL = VSS + (VGS_Gm - VTH);
            end

            sizing_chart = struct('topology', sizing_chart_OTA.topology + " with CD buffer", 'Gm', sizing_chart_OTA.Gm, ...
                'gm_buffer', gm, 'buffer_gain', buffer_gain, 'OTA_gain', OTA_gain, 'Av', total_Av, ...
                'W_gm', sizing_chart_OTA.W_gm, 'L_gm', sizing_chart_OTA.L_gm, 'W_load', sizing_chart_OTA.W_load, 'L_load', ...
                sizing_chart_OTA.L_load, 'buffer_W_gm', W_gm, 'buffer_L_gm', L_gm, 'buffer_W_load', W_load, ...
                'buffer_L_load', L_load, 'ID', sizing_chart_OTA.ID, 'ID2', ID, 'Rs', sizing_chart_OTA.Rout, 'Cs', Cs, ...
                'Rin', sizing_chart_OTA.Rin, 'Rout', Rout, 'Cin', sizing_chart_OTA.Cin, 'Cout', Cout, 'VOH', VOH, 'VOL', VOL, ...
                'pm', sizing_chart_OTA.pm, 'zmx', sizing_chart_OTA.zmx, 'Ntype', N_type);
            break
        end
    end
end