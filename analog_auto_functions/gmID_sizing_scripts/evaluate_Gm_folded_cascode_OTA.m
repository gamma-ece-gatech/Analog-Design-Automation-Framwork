function [possible, sizing_chart] = evaluate_Gm_folded_cascode_OTA(Gm, Av, BW, CL, PDK)   
    % This function takes the specifications for a fully differential
    % folded-cascode OTA and sizes it using the gm/ID methodology.
    % The goal is to meet the minimum specs while minimizing power.

    % NOTE: if Av is specified, BW is ignored. Otherwise, if Av = 0,
    % we use BW to size for frequency specifications.

    % Inputs:
    %   Gm: minimum overall transconductance (required)
    %   BW: bandwidth of the stage (optional)
    %   Av: DC voltage gain (optional)
    %   CL: expected capacitive load
    %   PDK: name of PDK used to size this system
    
    % Outputs:
    %   possible: boolean value that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart: struct that contains sizing calculated using gm/ID
    %       topology: name of hardware topology used to calculate param.
    %       Gm: overall transconductance that can be sized for
    %       W_gm: width of transconductor transistor
    %       L_gm: length of transconductor transistor
    %       W_nload: width of N-type load transistor
    %       L_nload: length of N-type load transistor
    %       W_pload: width of P-type load transistor
    %       L_pload: length of P-type load transistor
    %       ID: DC bias current for transconductor
    %       ID_load: DC bias current for load
    %       Rin: input resistance of the stage
    %       Rout: output resistance of the stage
    %       Cin: input capacitance of the stage
    %       Cout: output capacitance of the stage
    %       VOH: maximum output voltage before we exit saturation
    %       VOL: minimum output voltage before we exit saturation
    %       pm: mirror pole (if design is differential to single-ended)
    %       zmx: mirror zero (if design is differential to single-ended)
    %       VOCM: output common-mode (if design is differential to
    %           single-ended)
    
    % FIXED SPECIFICATIONS:
    N_type = 1; % choose input type
    gmID_gm_const = 12; % balanced between weak and strong inversion
    gmID_load_const = 7; % strong inversion for high rop, low headroom consumption, and reduced system noise
    current_scale = 0.1; % smaller --> less current & width
    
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
        self_gain_L_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'));
        fT_Gm_chart = readtable(fullfile(path, 'fT_N_gmID.csv'));
        fT_L_chart = readtable(fullfile(path, 'fT_P_gmID.csv'));
        id_W_Gm_chart = readtable(fullfile(path, 'id_W_N_gmID.csv'));
        id_W_L_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'));
        gmID_Gm_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'));
        gmID_L_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'));
    else
        self_gain_L_chart = readtable(fullfile(path, 'self_gain_N_gmID.csv'));
        self_gain_Gm_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'));
        fT_L_chart = readtable(fullfile(path, 'fT_N_gmID.csv'));
        fT_Gm_chart = readtable(fullfile(path, 'fT_P_gmID.csv'));
        id_W_L_chart = readtable(fullfile(path, 'id_W_N_gmID.csv'));
        id_W_Gm_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'));
        gmID_L_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'));
        gmID_Gm_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'));
    end
    
    %% GM/ID METHODOLOGY
    possible = 0; sizing_chart = struct();
    possibleN = 0; possibleP = 0;

    if Av == 0 % sizing for frequency response
        % write gm/ID parameter equations for folded-cascode OTA:
        gm_min = Gm;
        rout_max = 1/(2*pi*CL*BW); 
        GBW = Gm/2/pi/CL;
        fT_min = 10*GBW; % have fT/GBW > 10 at minimum

        % first, we size the transconductor
        if GBW > BW
            for i = 1:1:length(L)
                % loop through lengths from smallest --> largest
    
                % find gm/ID in chart closest to gmID_gm_const
                gmID_array = self_gain_Gm_chart.(2*i - 1);
                [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
                % self_gain_gm = self_gain_Gm_chart(closest_index, 2*i).(1);
    
                % check that gm/ID & L combination and ensure that fT/GBW ratio is met 
                fT_gm = fT_Gm_chart(closest_index, 2*i).(1);
    
                % make sure gm/ID & L combination meets transit frequency minimum
                if fT_gm < fT_min
                    continue;
                else
                    L_gm = L(i); 
    
                    % calculate current
                    gm = 1.1*gm_min; % overshoot gm by 10%
                    ID = gm/(gmID_array(closest_index));
                    % ro_gm = self_gain_gm/gm;
    
                    % extract W, knowing ID_min, gm/ID, and ID/W
                    id_W_gm = id_W_Gm_chart(closest_index, 2*i).(1);
                    W_gm = abs(ID/id_W_gm); % transconductor successfully sized
    
                    % if W_gm is too small, increase ID & gm until it's sufficient
                    if W_gm < L(1)
                        W_gm = L(1);
                        ID = W_gm*abs(id_W_gm);
                        gm = (gmID_array(closest_index))*ID;
                    end
    
                    % exit transconductor gm/ID search
                end
    
                % now size the load
                % let ID_load = ID*current_scale; 
                ID_load = ID*current_scale;
                gm_load = gmID_load_const*ID_load;
                self_gain_load_max = sqrt(2*gm_load*rout_max);
    
                % sizing the P load
                for j = 1:1:length(L) % look for smallest (L) load that meets requirements
                    % minimize capacitance
                    % find gm/ID in chart closest to gmID_load_const
                    gmID_array = self_gain_L_chart.(2*j - 1);
                    [~, closest_index] = min(abs(gmID_array - gmID_load_const));
    
                    self_gain_pload = self_gain_L_chart(closest_index, 2*j).(1);
                    fT_pload = fT_L_chart(closest_index, 2*j).(1);
    
                    if (self_gain_pload <= self_gain_load_max) && (fT_pload >= fT_min)
                        % check that self gain & fT specs are met
                        L_pload = L(j);                         
    
                        % extract W, knowing ID_min, gm/ID, and ID/W
                        id_W_pload = id_W_L_chart(closest_index, 2*j).(1);
                        % NOTE: prepare top PMOS to handle ID + Itail
                        W_pload = abs(ID/id_W_pload); % load successfully sized
    
                        if W_pload < L(1)
                            W_pload = L(1);
                        end
    
                        % exit transconductor gm/ID search
                        ro_pload = self_gain_pload/gm_load;
                        possibleP = 1;
    
                        % get VGS of pload for headroom calculation
                        VGS_pL = abs(gmID_L_chart(closest_index, 2*j-1)).(1);
    
                        break;
                    end
                end
    
                % sizing the N load
                for j = 1:1:length(L) % look for smallest (L) load that meets requirements
                    % minimize capacitance
                    % find gm/ID in chart closest to gmID_load_const
                    gmID_array = self_gain_Gm_chart.(2*j - 1);
                    [~, closest_index] = min(abs(gmID_array - gmID_load_const));
    
                    self_gain_nload = self_gain_Gm_chart(closest_index, 2*j).(1);
                    fT_nload = fT_Gm_chart(closest_index, 2*j).(1);
    
                    if (self_gain_nload <= self_gain_load_max) && (fT_nload >= fT_min)
                        % check that self gain & fT specs are met
                        L_nload = L(j);                         
    
                        % extract W, knowing ID_min, gm/ID, and ID/W
                        id_W_nload = id_W_Gm_chart(closest_index, 2*j).(1);
                        W_nload = abs(ID_load/id_W_nload); % load successfully sized
    
                        if W_nload < L(1)
                            W_nload = L(1);
                        end
    
                        % exit transconductor gm/ID search
                        ro_nload = self_gain_nload/gm_load;
                        possibleN = 1;
    
                        % get VGS of nload for headroom calculation
                        VGS_nL = abs(gmID_Gm_chart(closest_index, 2*j-1)).(1);
    
                        break;
                    end
                end
    
                if possibleP && possibleN
                    if ~N_type
                        temp1 = L_nload;
                        temp2 = W_nload;
                        temp3 = ro_nload;
                        temp4 = VGS_nL;
    
                        L_nload = L_pload;
                        W_nload = L_pload;
                        ro_nload = ro_pload;
                        VGS_nL = VGS_pL;
    
                        L_pload = temp1;
                        W_pload = temp2;
                        ro_pload = temp3;
                        VGS_pL = temp4;
                    end
    
                    possible = 1;
                    
                    % calculate output impedance
                    rout_nload = gm_load*ro_nload^2;
                    rout_pload = gm_load*ro_pload^2;
                    Rout = 1/(1/rout_nload + 1/rout_pload);
    
                    if N_type
                        % calculate Cin & Cout
                        [cgs_gm, cgd_gm] = calculate_cgs_cgd(W_gm, L_gm, cgso, tox);
                        [~, cgd_nload] = calculate_cgs_cgd(W_nload, L_nload, cgso, tox);
                        [cgs_pload, cgd_pload] = calculate_cgs_cgd(W_pload, L_pload, cgso, tox);
                        Cin = cgs_gm + cgd_gm*(1+gm/gm_load);
                        Cout = cgd_nload + cgd_pload;
    
                        % calculate VOH & VOL
                        VOH = VDD - 2*(VGS_pL - VTH);
                        VOL = VSS + 2*(VGS_nL - VTH);
    
                        % calculate pm & zmx & VOCM for d2s cells
                        pm = gm_load/2/pi/(2*cgs_pload + cgd_pload + cgd_nload);
                        zmx = 2*pm;
                        VOCM = VDD - VGS_pL;
                    end
    
                    sizing_chart = struct('topology', "folded cascode OTA", 'Gm', gm, 'W_gm', W_gm, 'L_gm', L_gm, 'W_nload', W_nload, 'L_nload', ...
                        L_nload, 'W_pload', W_pload, 'L_pload', L_pload, 'ID', ID, 'ID_load', ID_load, 'Rin', Inf, 'Rout', Rout, 'Cin', Cin, ...
                        'Cout', Cout, 'VOH', VOH, 'VOL', VOL, 'pm', pm, 'zmx', zmx, 'VOCM', VOCM);
                    break
                end
            end
        end

    else % size for DC voltage gain
        % write gm/ID parameter equations for telescopic OTA:
        gm_min = Gm;
        self_gain_min = sqrt(2*Av);
        if CL == 0
            fT_min = 0;
        else
            GBW = Gm/2/pi/CL;
            fT_min = 10*GBW;
        end
    
        for i = 1:1:length(L)
            % loop through lengths from smallest --> largest
    
            % find gm/ID in chart closest to gmID_gm_const
            gmID_array = self_gain_Gm_chart.(2*i - 1);
            [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
            % self_gain_gm = self_gain_Gm_chart(closest_index, 2*i).(1);
    
            % check that gm/ID & L combination and ensure that fT/GBW ratio is met 
            fT_gm = fT_Gm_chart(closest_index, 2*i).(1);
    
            % make sure we meet self gain specs
            if (fT_gm < fT_min)
                continue;
            end
            L_gm = L(i);    
    
            % calculate current
            gm = 1.1*gm_min; % overshoot gm by 10%
            ID = gm/(gmID_array(closest_index));
                       
            % extract W, knowing ID_min, gm/ID, and ID/W
            id_W_gm = id_W_Gm_chart(closest_index, 2*i).(1);
            W_gm = abs(ID/id_W_gm); % transconductor successfully sized

            % if W_gm is too small, increase ID & gm until it's sufficient
            if W_gm < L(1)
                W_gm = L(1);
                ID = W_gm*abs(id_W_gm);
                gm = (gmID_array(closest_index))*ID;
            end
                
            % exit transconductor gm/ID search
    
            % now size the load
            % let ID_load = ID*current_scale; 
            ID_load = ID*current_scale;
            gm_load = gmID_load_const*ID_load;
            self_gain_load_min = self_gain_min*gmID_load_const/gmID_gm_const;
        
            % sizing the P load
            for j = 1:1:length(L) % look for smallest (L) load that meets requirements
                % minimize capacitance
                % find gm/ID in chart closest to gmID_load_const
                gmID_array = self_gain_L_chart.(2*j - 1);
                [~, closest_index] = min(abs(gmID_array - gmID_load_const));
    
                self_gain_pload = self_gain_L_chart(closest_index, 2*j).(1);
                fT_pload = fT_L_chart(closest_index, 2*j).(1);
    
                if (self_gain_pload >= self_gain_load_min) && (fT_pload >= fT_min)
                    % check that self gain specs are met
                    L_pload = L(j);                         
    
                    % extract W, knowing ID_min, gm/ID, and ID/W
                    id_W_pload = id_W_L_chart(closest_index, 2*j).(1);
                    % NOTE: prepare top PMOS to handle ID + Itail
                    W_pload = abs(ID/id_W_pload); % load successfully sized

                    if W_pload < L(1)
                        W_pload = L(1);
                    end
    
                    % exit load gm/ID search
                    ro_pload = self_gain_pload/gm_load;
                    possibleP = 1;

                    % get VGS of pload for headroom calculation
                    VGS_pL = abs(gmID_L_chart(closest_index, 2*j-1)).(1);
    
                    break;
                end
            end
    
            % sizing the N load
            for j = 1:1:length(L) % look for smallest (L) load that meets requirements
                % minimize capacitance
                % find gm/ID in chart closest to gmID_load_const
                gmID_array = self_gain_Gm_chart.(2*j - 1);
                [~, closest_index] = min(abs(gmID_array - gmID_load_const));
    
                self_gain_nload = self_gain_Gm_chart(closest_index, 2*j).(1);
                fT_nload = fT_Gm_chart(closest_index, 2*j).(1);
    
                if (self_gain_nload >= self_gain_load_min) && (fT_nload >= fT_min)
                    % check that self gain specs are met
                    L_nload = L(j);                         
    
                    % extract W, knowing ID_min, gm/ID, and ID/W
                    id_W_nload = id_W_Gm_chart(closest_index, 2*j).(1);
                    W_nload = abs(ID_load/id_W_nload); % load successfully sized

                    if W_nload < L(1)
                        W_nload = L(1);
                    end
    
                    % exit transconductor gm/ID search
                    ro_nload = self_gain_nload/gm_load;
                    possibleN = 1;

                    % get VGS of nload for headroom calculation
                    VGS_nL = abs(gmID_Gm_chart(closest_index, 2*j-1)).(1);
    
                    break;
                end
            end
    
            if possibleN && possibleP
                if ~N_type
                    temp1 = L_nload;
                    temp2 = W_nload;
                    temp3 = ro_nload;
                    temp4 = VGS_nL;

                    L_nload = L_pload;
                    W_nload = L_pload;
                    ro_nload = ro_pload;
                    VGS_nL = VGS_pL;

                    L_pload = temp1;
                    W_pload = temp2;
                    ro_pload = temp3;
                    VGS_pL = temp4;
                end
    
                possible = 1;

                % calculate output impedance
                rout_nload = gm_load*ro_nload^2;
                rout_pload = gm_load*ro_pload^2;
                Rout = 1/(1/rout_nload + 1/rout_pload);

                if N_type
                    % calculate Cin & Cout
                    [cgs_gm, cgd_gm] = calculate_cgs_cgd(W_gm, L_gm, cgso, tox);
                    [~, cgd_nload] = calculate_cgs_cgd(W_nload, L_nload, cgso, tox);
                    [cgs_pload, cgd_pload] = calculate_cgs_cgd(W_pload, L_pload, cgso, tox);
                    Cin = cgs_gm + cgd_gm*(1+gm/gm_load);
                    Cout = cgd_nload + cgd_pload;

                    % calculate VOH & VOL
                    VOH = VDD - 2*(VGS_pL - VTH);
                    VOL = VSS + 2*(VGS_nL - VTH);

                    % calculate pm & zmx & VOCM for d2s cells
                    pm = gm_load/2/pi/(2*cgs_pload + cgd_pload + cgd_nload);
                    zmx = 2*pm;
                    VOCM = VDD - VGS_pL;
                end

                sizing_chart = struct('topology', "folded cascode OTA", 'Gm', gm, 'W_gm', W_gm, 'L_gm', L_gm, 'W_nload', W_nload, 'L_nload', ...
                    L_nload, 'W_pload', W_pload, 'L_pload', L_pload, 'ID', ID, 'ID_load', ID_load, 'Rin', Inf, 'Rout', Rout, 'Cin', Cin, ...
                    'Cout', Cout, 'VOH', VOH, 'VOL', VOL, 'pm', pm, 'zmx', zmx, 'VOCM', VOCM);
                break
            end
        end
    end
end