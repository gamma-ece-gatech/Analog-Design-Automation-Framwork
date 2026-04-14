function sizing_chart = evaluate_integIV_CS_active_integrator(K, Av, p_out, CL, PDK)   
    % This function takes the specifications for a common-source output
    % stage with Miller compensation and sizes it using the gm/ID
    % methodology. 

    % Inputs:
    %   K [num]: integrator constant gain factor
    %   Av [num]: DC voltage gain of the integrator stage
    %   p_out [num]: output pole of the stage
    %   CL [num]: expected capacitive load of the stage
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   sizing_chart [struct]: sizing chart for the active integrator
    %       topology [str]: name of hardware topology used to calculate param.
    %       Cc [num]: Miller capacitance
    %       Rz [num]: optimal value of nulling resistor
    %       W_gm [num]: width of transconductor transistor
    %       L_gm [num]: length of transconductor transistor
    %       W_load [num]: width of load transistor
    %       L_load [num]: length of load transistor
    %       ID [num]: DC bias current
    %       Gm [num]: overall transconductance of the stage
    %       Rin [num]: input resistance of the stage
    %       Rout [num]: output resistance of the stage
    %       Cin [num]: input capacitance of the stage
    %       Cout [num]: output capacitance of the stage
    %       VICM [num]: input common-mode level
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation

    % FIXED SPECIFICATIONS:
    N_type = 0; % choose input type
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
        Cmax = PDK_info.Cmax;
        Cmin = PDK_info.Cmin;
    else
        error("ERROR: Invalid PDK specified! %s is not supported!", PDK);
    end
    
    %% wrap N vs. P as an if-else statement with chart select
    if N_type
        self_gain_Gm_chart = readtable(fullfile(path, 'self_gain_N_gmID.csv'), 'ReadVariableNames', false);
        self_gain_L_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'), 'ReadVariableNames', false);
        fT_Gm_chart = readtable(fullfile(path, 'fT_N_gmID.csv'), 'ReadVariableNames', false);
        fT_L_chart = readtable(fullfile(path, 'fT_P_gmID.csv'), 'ReadVariableNames', false);
        id_W_Gm_chart = readtable(fullfile(path, 'id_W_N_gmID.csv'), 'ReadVariableNames', false);
        id_W_L_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'), 'ReadVariableNames', false);
        gmID_Gm_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'), 'ReadVariableNames', false);
        gmID_L_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'), 'ReadVariableNames', false);
    else
        self_gain_L_chart = readtable(fullfile(path, 'self_gain_N_gmID.csv'), 'ReadVariableNames', false);
        self_gain_Gm_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'), 'ReadVariableNames', false);
        fT_L_chart = readtable(fullfile(path, 'fT_N_gmID.csv'), 'ReadVariableNames', false);
        fT_Gm_chart = readtable(fullfile(path, 'fT_P_gmID.csv'), 'ReadVariableNames', false);
        id_W_L_chart = readtable(fullfile(path, 'id_W_N_gmID.csv'), 'ReadVariableNames', false);
        id_W_Gm_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'), 'ReadVariableNames', false);
        gmID_L_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'), 'ReadVariableNames', false);
        gmID_Gm_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'), 'ReadVariableNames', false);
    end
    
    %% GM/ID METHODOLOGY
    % write gm/ID parameter equations
    gm_min = p_out*2*pi*CL; % BW (non-dom pole) = gm/(2pi*CL)
    Rz = 1/gm_min;
    self_gain_min = 2*Av;
    GBW = gm_min/2/pi/CL;
    fT_min = 10*GBW;
    
    possible = 0;
    for i = 1:1:length(L)
        % loop through lengths from smallest --> largest
    
        % find gm/ID in chart closest to gmID_gm_const
        gmID_array = self_gain_Gm_chart.(2*i - 1);
        [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
        self_gain_gm = self_gain_Gm_chart(closest_index, 2*i).(1);
    
        % check that gm/ID & L combination and ensure that fT/BW ratio is met 
        fT_gm = fT_Gm_chart(closest_index, 2*i).(1);
    
        % make sure gm/ID & L combination meets transit frequency minimum
        if (self_gain_gm < self_gain_min) || (fT_gm < fT_min)
            continue;
        else
            L_gm = L(i);    
    
            gm = gm_min;
            ID = gm/(gmID_array(closest_index));
            ro_gm = self_gain_gm/gm_min;
                       
            % extract W, knowing ID_min, gm/ID, and ID/W
            id_W_gm = id_W_Gm_chart(closest_index, 2*i).(1);
            W_gm = abs(ID/id_W_gm); % transconductor successfully sized

            % if W_gm is too small, modify ID & gm until it's within bounds
            if W_gm < Wmin
                W_gm = Wmin;
                ID = W_gm*abs(id_W_gm);
                gm = (gmID_array(closest_index))*ID;
                Rz = 1/gm;
            end

            % get VGS of transconductor for VICM & headroom calculations
            VGS_Gm = abs(gmID_Gm_chart(closest_index, 2*i-1)).(1);
            
            % exit transconductor gm/ID search
        end
    
        % now size the load
        gm_load = gmID_load_const*ID;
        self_gain_load_min = self_gain_min*gmID_load_const/gmID_gm_const;
    
        for j = 1:1:length(L) % look for smallest (L) load that meets requirements
            % minimize capacitance
            % find gm/ID in chart closest to gmID_load_const
            gmID_array = self_gain_L_chart.(2*j - 1);
            [~, closest_index] = min(abs(gmID_array - gmID_load_const));
    
            self_gain_load = self_gain_L_chart(closest_index, 2*j).(1);
            fT_load = fT_L_chart(closest_index, 2*j).(1);
    
            % if (self_gain_load <= self_gain_load_max) && (fT_load >= fT_min)
            if (self_gain_load >= self_gain_load_min) && (fT_load >= fT_min)
                % check that self gain & fT specs are met
                L_load = L(j);                         
    
                % extract W, knowing ID_min, gm/ID, and ID/W
                id_W_load = id_W_L_chart(closest_index, 2*j).(1);
                W_load = abs(ID/id_W_load); % load successfully sized

                % if W_load is too small, set to minimum size
                if W_load < Wmin
                    W_load = Wmin;
                end
    
                % exit load gm/ID search
                ro_load = self_gain_load/gm_load;
                possible = 1;

                % get VGS of load for headroom calculations
                VGS_L = abs(gmID_L_chart(closest_index, 2*j-1)).(1);
 
                break;
            end
        end

        if possible
            break
        end
    end

    if ~possible
        error("The integrator specifications were not able to be met. Sizing failed.")
    end

    if any([W_gm, W_load] > Wmax)
        error("Transistor width exceeded Wmax (%sm)! Please adjust specifications.", num2spectre(Wmax));
    end

    % calculate output impedance
    Rout = 1/(1/ro_gm + 1/ro_load);
   
    % calculate miller capacitance
    Cc = 1/K/(gm*Rout + 1);
    if (Cc > Cmax) || (Cc < Cmin)
        error("Miller capacitance Cc (%sF) is out of range! Please adjust K and gain specifications.", num2spectre(Cc));
    end

    % check that Cc is permittable
    if (Cc > Cmax) || (Cc < Cmin)
        error("Miller capacitor Cc (%s) is out of range! Please adjust K or gain specifications.", num2spectre(Cc));
    end

    if ~N_type
        % calculate Cin & Cout
        [cgs_gm, cgd_gm] = calculate_cgs_cgd(W_gm, L_gm, cgso, tox);
        [~, cgd_load] = calculate_cgs_cgd(W_load, L_load, cgso, tox);

        % since we know the input pole will be dominant...
        Cin = (Cc + cgd_gm)*gm*Rout;
        Cout = cgd_load + 1/(1/Cc + 1/(cgs_gm + cgd_gm)) + cgd_gm;

        % calculate VICM
        VICM = VDD - VGS_Gm;

        % calculate VOH & VOL
        VOH = VDD - (VGS_Gm - VTH);
        VOL = VSS + (VGS_L - VTH);
    end

    sizing_chart = struct('topology', "common source active integrator", 'Cc', Cc, 'Rz', Rz, 'W_gm', W_gm, 'L_gm', L_gm, ...
        'W_load', W_load, 'L_load', L_load, 'ID', ID, 'Gm', gm, 'Rin', Inf, 'Rout', Rout, 'Cin', Cin, 'Cout', Cout, 'VICM', VICM, ...
        'VOH', VOH, 'VOL', VOL);
end