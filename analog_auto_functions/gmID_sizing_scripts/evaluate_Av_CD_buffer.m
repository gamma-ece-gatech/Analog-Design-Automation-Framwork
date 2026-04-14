function sizing_chart = evaluate_Av_CD_buffer(Av, GBW, CL, NP, PDK)   
    % This function takes the specifications for a voltage amplifier
    % consisting of a common-drain output buffer sizes it using the gm/ID 
    % methodology. 
    
    % The goal is to meet the minimum specs while minimizing power.

    % Inputs:
    %   Av [num]: DC voltage gain
    %   GBW [num]: gain-bandwidth product
    %   CL [num]: expected capacitive load
    %   NP [str]: "N" if buffer is NMOS; "P" if buffer is PMOS
    %   PDK [str]: name of PDK used to size this system

    % Outputs:
    %   sizing_chart [struct]: sizing chart of the buffer
    %       topology [str]: voltage gain cell hardware topology
    %       Av [num]: buffer voltage gain
    %       gm_buffer [num]: transconductance of transconductor transistor
    %       W_gm [num]: width of transconductor transistor
    %       L_gm [num]: length of transconductor transistor
    %       W_load [num]: width of load transistor
    %       L_load [num]: length of load transistor
    %       ID [num]: DC bias current for buffer stage
    %       Rin [num]: input resistance of the stage
    %       Rout [num]: output resistance of the stage
    %       Cin [num]: input capacitance of the stage
    %       Cout [num]: output capacitance of the stage
    %       VICM_minus_VOCM [num]: relation between input & output CM level for CD buffers
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation
    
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
        gmID_L_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'), 'ReadVariableNames', false);
        gmID_Gm_chart = gmID_L_chart;
    end
    
    %% GM/ID METHODOLOGY
    % write gm/ID parameter equations
    gm_min = GBW*2*pi*CL;
    % no constraint on self gain? Av = self_gain/(1 + self_gain) roughly
    % pick arbitrary self gain minimum --> determines buffer accuracy
    self_gain_min = 10;
    fT_min = 10*GBW;
    
    % sizing the buffer stage
    if (Av ~= 1)
        error("Buffers target gain of 1. Please adjust Av or pick another soft cell!");
    end

    % first, size the transconductor
    possible = 0;
    for i = 1:1:length(L)
        % loop through lengths from smallest --> largest

        % find gm/ID in chart closest to gmID_gm_const
        gmID_array = self_gain_Gm_chart.(2*i - 1);
        [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
        
        self_gain_gm = self_gain_Gm_chart(closest_index, 2*i).(1);
        fT_gm = fT_Gm_chart(closest_index, 2*i).(1);

        % make sure we meet specs
        if (self_gain_gm < self_gain_min) || (fT_gm < fT_min)
            continue;
        else
            L_gm = L(i);    

            % calculate ID
            gm = gm_min;
            ID = gm/(gmID_array(closest_index));
                       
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

    % ensure max transistor width is not exceeded
    if any([W_gm, W_load] > Wmax)
        error("Transistor width exceeded Wmax (%sm)! Please adjust specifications.", num2spectre(Wmax));
    end

    % calculate output impedance
    Rout = 1/(1/ro_load + gm);

    % calculate buffer gain
    buffer_gain = gm*Rout;

    if N_type
        % calculate Cin & Cout
        [~, cgd_gm] = calculate_cgs_cgd(W_gm, L_gm, cgso, tox);
        [~, cgd_load] = calculate_cgs_cgd(W_load, L_load, cgso, tox);
        Cin = cgd_gm;
        Cout = cgd_load;

        % calculate VOH & VOL_minus_VICM
        VOH = VDD - (VGS_Gm - VTH);
        VOL = VSS + (VGS_L - VTH);
        VICM_minus_VOCM = VGS_Gm;
    else
        % calculate Cin & Cout
        [~, cgd_gm] = calculate_cgs_cgd(W_gm, L_gm, cgso, tox);
        [~, cgd_load] = calculate_cgs_cgd(W_load, L_load, cgso, tox);
        Cin = cgd_gm;
        Cout = cgd_load;

        % calculate VOH & VOL_minus_VICM
        VOH = VDD - (VGS_L - VTH);
        VOL = VSS + (VGS_Gm - VTH);
        VICM_minus_VOCM = -VGS_Gm;
    end

    sizing_chart = struct('topology', "common drain buffer", 'Av', buffer_gain, 'gm_buffer', gm, 'W_gm', W_gm, 'L_gm', L_gm, 'W_load', W_load, ...
        'L_load', L_load, 'ID', ID, 'Rin', Inf, 'Rout', Rout, 'Cin', Cin, 'Cout', Cout, 'VICM_minus_VOCM', VICM_minus_VOCM, ...
        'VOH', VOH, 'VOL', VOL, 'Ntype', N_type);
end