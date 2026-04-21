function sizing_chart = evaluate_integVV_OTA_with_CD_buffer(K, C_ideal, Av, GBW, Cs, CL, PDK)  
    % This function takes the specifications for an inverting RC
    % integrator. The integrator uses an op-amp circuit that consists of an
    % appropriate OTA + a common drain buffer sized with gm/ID methodology. 
    % The voltage amplifier is internally stabilized with a set capacitance
    % Cs. The goal is to meet the minimum specs while minimizing power. The
    % RC network values are determined by C = CL (acceptable load
    % specification). R is calculated from the integrator constant K.

    % Inputs:
    %   K [num]: integrator constant gain factor
    %   C_ideal [num]: desired C for RC network
    %   Av [num]: desired DC voltage gain of the internal op-amp
    %   GBW [num]: desired gain-bandwidth product of the internal op-amp
    %   Cs [num]: internal stabilization capacitor value
    %   CL [num]: expected capacitive load of the stage
    %   PDK [str]: name of PDK used to size this system

    % Outputs:
    %   sizing_chart [struct]: sizing chart of the OTA with added/modified fields:
    %       topology [str]: integrator cell hardware topology
    %       Av [num]: voltage gain
    %       R [num]: inverting op-amp RC network R value
    %       C [num]: inverting op-amp RC network C value
    %       Gm [num]: transconductance of the OTA stage
    %       gm_buffer [num]: transconductance of the buffer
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
    %       VOCM [num]: single-ended output common-mode level
    
    % FIXED SPECIFICATIONS:
    N_type = 1; % choose input type
    gmID_gm_const = 12; % balanced between weak and strong inversion
    gmID_load_const = 7; % strong inversion for high rop, low headroom consumption, and reduced system noise
    
    % GET PDK INFO:
    [valid_PDK, PDK_info] = get_PDK_info(PDK);
    if valid_PDK
        cgso = PDK_info.cgso;
        tox = PDK_info.tox;
        L = PDK_info.L;
        path = PDK_info.path;
        VDD = PDK_info.VDD; 
        VSS = PDK_info.VSS;
        VTH = PDK_info.VTH; 
        Wmin = PDK_info.Wmin;
        Wmax = PDK_info.Wmax;
        Cmin = PDK_info.Cmin;
        Cmax = PDK_info.Cmax;
        Rmin = PDK_info.Rmin;
        Rmax = PDK_info.Rmax;
    else
        error("ERROR: Invalid PDK specified! %s is not supported!", PDK);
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
        gmID_L_chart = readtable(fullfile(path, 'gmID_vs_Vgs_P.csv'), 'ReadVariableNames', false);
        gmID_Gm_chart = gmID_L_chart;
    end

    %% GM/ID METHODOLOGY
    % check that RC values are permittable
    if (Cs > Cmax) || (Cs < Cmin)
        error("Compensation capacitor Cs is out of range! Pick a value between %sF and %sF.", num2spectre(Cmin), num2spectre(Cmax));
    end

    % calculate RC network values
    C = C_ideal;
    R = 1/K/C/Av; % K = 1/AvRC
    if (C > Cmax) || (C < Cmin)
        error("Differentiating capacitor C = C_ideal is out of range! Pick a value between %sF and %sF.", num2spectre(Cmin), num2spectre(Cmax));
    end
    if (R > Rmax) || (R < Rmin)
        error("Feedback resistor R (%sOhms) is out of range! Please adjust K and C_ideal specifications.", num2spectre(R));
    end

    % write gm/ID parameter equations
    % for OTA:
    gm_OTA = GBW*2*pi*Cs;

    % for buffer:
    % no constraint on self gain? Av = self_gain/(1 + self_gain) roughly
    % pick arbitrary self gain minimum
    self_gain_min = 20; % doesn't need that much accuracy
    fT_min = 10*GBW;
    fnd = 3*GBW;
    gm_min = fnd*2*pi*(CL + C_ideal);

    % size OTA
    % try 5T OTA, then telescopic OTA, then folded-cascode OTA
    try
        sizing_chart_OTA = evaluate_Gm_5T_OTA(gm_OTA, Av, -1, 0, PDK);
    catch
        try 
            sizing_chart_OTA = evaluate_Gm_telescopic_OTA(gm_OTA, Av, -1, 0, PDK);
        catch
            try
                sizing_chart_OTA = evaluate_Gm_folded_cascode_OTA(gm_OTA, Av, -1, 0, PDK);
            catch
                error('OTA unable to be generated in integVV cell!');
            end
        end
    end

    % then size the buffer
    % first, size the transconductor
    possible = 0;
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

            % if W_gm is too small, modify ID & gm until it's within bounds
            if W_gm < Wmin
                W_gm = Wmin;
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

                % if W_load is too small, set to minimum size
                if W_load < Wmin
                    W_load = Wmin;
                end

                % exit transconductor gm/ID search
                possible = 1;

                % get VGS of load for headroom calculation
                VGS_L = abs(gmID_L_chart(closest_index, 2*j-1)).(1);

                break;
            end
        end

        if possible
            break
        end
    end

    if ~possible
        error("The buffer specifications were not able to be met. Sizing failed.")
    end

    if any([W_gm, W_load] > Wmax)
        error("Transistor width exceeded Wmax (%sm)! Please adjust specifications.", num2spectre(Wmax));
    end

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
        % Cin = cgd_gm;
        % loaded_Cs = Cs + Cin + sizing_chart.Cout;
        Cout = cgd_load + C;

        % calculate VOH & VOL
        VOH = VDD - (VGS_Gm - VTH);
        VOL = VSS + (VGS_L - VTH);

        % calculate VOCM (for single-ended operation)
        VOCM = sizing_chart_OTA.VOCM - VGS_Gm;
    end

    sizing_chart = struct('topology', sizing_chart_OTA.topology + "-based RC integrator", 'R', R, 'C', C, ...
        'Gm', sizing_chart_OTA.Gm, 'gm_buffer', gm, 'buffer_gain', buffer_gain, 'OTA_gain', OTA_gain, 'Av', total_Av, ...
        'W_gm', sizing_chart_OTA.W_gm, 'L_gm', sizing_chart_OTA.L_gm, 'W_load', sizing_chart_OTA.W_load, 'L_load', ...
        sizing_chart_OTA.L_load, 'buffer_W_gm', W_gm, 'buffer_L_gm', L_gm, 'buffer_W_load', W_load, ...
        'buffer_L_load', L_load, 'ID', sizing_chart_OTA.ID, 'ID2', ID, 'Rs', sizing_chart_OTA.Rout, 'Cs', Cs, ...
        'Rin', R, 'Rout', Rout, 'Cin', 0, 'Cout', Cout, 'VOH', VOH, 'VOL', VOL, 'VOCM', VOCM);
            
end