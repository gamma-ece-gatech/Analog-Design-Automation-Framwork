function [possible, sizing_chart] = evaluate_Gm_telescopic_OTA(Gm, Av, BW, CL, PDK)   
    % This function takes the specifications for a fully differential
    % telescopic OTA and sizes it using the gm/ID methodology.
    % The goal is to meet the minimum specs while minimizing power.

    % NOTE: if Av is specified, BW is ignored. Otherwise, if Av = 0,
    % we use BW to size for frequency specifications.

    % Inputs:
    %   Gm [num]: minimum overall transconductance (required)
    %   BW [num]: bandwidth of the stage (optional)
    %   Av [num]: DC voltage gain (optional)
    %   CL [num]: expected capacitive load
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart for OTA
    %       topology [str]: name of hardware topology used to calculate param.
    %       Gm [num]: overall transconductance that can be sized for
    %       W_gm [num]: width of transconductor transistor
    %       L_gm [num]: length of transconductor transistor
    %       W_load [num]: width of load transistor
    %       L_load [num]: length of load transistor
    %       ID [num]: DC bias current
    %       Rin [num]: input resistance of the stage
    %       Rout [num]: output resistance of the stage
    %       Cin [num]: input capacitance of the stage
    %       Cout [num]: output capacitance of the stage
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL_minus_VICM [num]: minimum output voltage before we exit saturation (minus VICM)
    %       pm [num]: mirror pole (if design is differential to single-ended)
    %       zmx [num]: mirror zero (if design is differential to single-ended)
    %       VOCM [num]: output common-mode (if design is differential to
    %           single-ended)
    
    % FIXED SPECIFICATIONS:
    N_type = 1; % choose input type
    gmID_gm_const = 12; % balanced between weak and strong inversion
    gmID_load_const = 7; % strong inversion for high rop, low headroom consumption, and reduced system noise
    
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
    possible = 0; sizing_chart = struct();

    if Av == 0 % sizing for frequency specifications
        % write gm/ID parameter equations for telescopic OTA:
        gm_min = Gm;
        rout_max = 1/(2*pi*CL*BW);
        ro_max = sqrt(2*rout_max/gm_min);
        % GBW = Gm/2/pi/CL;
        % fT_min = 10*GBW; % have fT/GBW > 10 at minimum

        % first, we size the transconductor

        % if GBW > BW
        for i = 1:1:length(L)
            % loop through lengths from smallest --> largest

            % find gm/ID in chart closest to gmID_gm_const
            gmID_array = self_gain_Gm_chart.(2*i - 1);
            [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
            self_gain_gm = self_gain_Gm_chart(closest_index, 2*i).(1);

            % check that gm/ID & L combination and ensure that fT/GBW ratio is met 
            % fT_gm = fT_Gm_chart(closest_index, 2*i).(1);

            % make sure gm/ID & L combination meets transit frequency minimum
            % if fT_gm < fT_min
            %     continue;
            % else
            L_gm = L(i);    

            gm = 1.1*gm_min; % overshoot gm by 10%
            ro_gm = self_gain_gm/gm;
            if ro_gm > ro_max
                continue;
            end

            % calculate current
            ID = gm/(gmID_array(closest_index)); % don't overshoot, biasing conditions very sensitive here

            % extract W, knowing ID_min, gm/ID, and ID/W
            id_W_gm = id_W_Gm_chart(closest_index, 2*i).(1);
            W_gm = abs(ID/id_W_gm); % transconductor successfully sized

            % if W_gm is too small, increase ID & gm until it's sufficient
            if W_gm < L(1)
                W_gm = L(1);
                ID = W_gm*abs(id_W_gm);
                gm = (gmID_array(closest_index))*ID;
            end

            % get VGS of transconductor for headroom calculation
            VGS_Gm = abs(gmID_Gm_chart(closest_index, 2*i-1)).(1);

            % exit transconductor gm/ID search
            % end

            % now size the load
            % set rop = ron so that gain expression is as accurate as possible
            gm_load = gmID_load_const*ID;
            self_gain_load_max = gm_load*ro_max;

            for j = 1:1:length(L) % look for smallest (L) load that meets requirements
                % minimize capacitance
                % find gm/ID in chart closest to gmID_load_const
                gmID_array = self_gain_L_chart.(2*j - 1);
                [~, closest_index] = min(abs(gmID_array - gmID_load_const));

                self_gain_load = self_gain_L_chart(closest_index, 2*j).(1);
                % fT_load = fT_L_chart(closest_index, 2*j).(1);

                if (self_gain_load <= self_gain_load_max) % && (fT_load >= fT_min)
                    % check that self gain & fT specs are met
                    L_load = L(j);                         

                    % extract W, knowing ID_min, gm/ID, and ID/W
                    id_W_load = id_W_L_chart(closest_index, 2*j).(1);
                    W_load = abs(ID/id_W_load); % load successfully sized

                    % if W_gm is too small, set to minimum size
                    if W_load < L(1)
                        W_load = L(1);
                    end

                    % exit transconductor gm/ID search
                    ro_load = self_gain_load/gm_load;
                    possible = 1;

                    % get VGS of load for headroom calculation
                    VGS_L = abs(gmID_L_chart(closest_index, 2*j-1)).(1);

                    break;
                end
            end

            if possible
                % calculate output impedance
                rout_gm = gm*ro_gm^2;
                rout_load = gm_load*ro_load^2;
                Rout = 1/(1/rout_gm + 1/rout_load);

                if N_type
                    % calculate capacitances
                   [cgs_gm, cgd_gm] = calculate_cgs_cgd(W_gm, L_gm, cgso, tox);
                   [cgs_load, cgd_load] = calculate_cgs_cgd(W_load, L_load, cgso, tox);

                    Cin = cgs_gm + 2*cgd_gm;
                    Cout = cgd_gm + cgd_load;

                    % calculate VOH & VOL_minus_VICM
                    VOH = VDD - 2*(VGS_L - VTH);
                    VOL_minus_VICM = -VTH + (VGS_Gm - VTH); % VOL = VICM - VTH + VDSAT(Gm)

                    % calculate pm & zmx & VOCM for d2s cells
                    pm = gm_load/2/pi/(2*cgs_load + cgd_load + cgd_gm);
                    zmx = 2*pm;
                    VOCM = VDD - VGS_L;
                end                

                sizing_chart = struct('topology', "telescopic OTA", 'Gm', gm, 'W_gm', W_gm, 'L_gm', L_gm, 'W_load', W_load, 'L_load', ...
                    L_load, 'ID', ID, 'Rin', Inf, 'Rout', Rout, 'Cin', Cin, 'Cout', Cout, 'VOH', VOH, 'VOL_minus_VICM', VOL_minus_VICM, ...
                    'pm', pm, 'zmx', zmx, 'VOCM', VOCM);
                break
            end
        % end
        end

    else % size for DC voltage gain
        % write gm/ID parameter equations for telescopic OTA:
        gm_min = Gm;
        self_gain_min = sqrt(2*Av);
        % if CL == 0
        %     fT_min = 0;
        % else
        %     GBW = Gm/2/pi/CL;
        %     fT_min = 10*GBW;
        % end
        
        for i = 1:1:length(L)
            % loop through lengths from smallest --> largest
    
            % find gm/ID in chart closest to gmID_gm_const
            gmID_array = self_gain_Gm_chart.(2*i - 1);
            [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
            self_gain_gm = self_gain_Gm_chart(closest_index, 2*i).(1);
    
            % check that gm/ID & L combination and ensure that fT/BW ratio is met 
            % fT_gm = fT_Gm_chart(closest_index, 2*i).(1);
    
            % make sure we meet self gain specs
            if (self_gain_gm < self_gain_min) % || (fT_gm < fT_min)
                continue;
            else
                L_gm = L(i);    
    
                % calculate current
                gm = 1.1*gm_min; % overshoot gm1 by 10%
                ID = gm/(gmID_array(closest_index)); 
                ro_gm = self_gain_gm/gm;
                           
                % extract W, knowing ID_min, gm/ID, and ID/W
                id_W_gm = id_W_Gm_chart(closest_index, 2*i).(1);
                W_gm = abs(ID/id_W_gm); % transconductor successfully sized

                % if W_gm is too small, increase ID & gm until it's sufficient
                if W_gm < L(1)
                    W_gm = L(1);
                    ID = W_gm*abs(id_W_gm);
                    gm = (gmID_array(closest_index))*ID;
                end
                
                % get VGS of transconductor for headroom calculation
                VGS_Gm = abs(gmID_Gm_chart(closest_index, 2*i-1)).(1);

                % exit transconductor gm/ID search
            end
    
            % now size the load
            % set rop = ron so that gain expression is as accurate as possible
            gm_load = gmID_load_const*ID;
            % self_gain_load_min = gm_load*ro_gm;
            % ^^ problem with above set-up is if above gm is too small,
            % then ro becomes extremely large and thus the load self-gain
            % becomes too large to possibly size. thus:
            self_gain_load_min = self_gain_min*gmID_load_const/gmID_gm_const;
        
            for j = 1:1:length(L) % look for smallest (L) load that meets requirements
                % minimize capacitance
                % find gm/ID in chart closest to gmID_load_const
                gmID_array = self_gain_L_chart.(2*j - 1);
                [~, closest_index] = min(abs(gmID_array - gmID_load_const));
    
                self_gain_load = self_gain_L_chart(closest_index, 2*j).(1);
                % fT_load = fT_L_chart(closest_index, 2*j).(1);
    
                if (self_gain_load >= self_gain_load_min) % && (fT_load >= fT_min)
                    % check that self gain specs are met
                    L_load = L(j);                         
    
                    % extract W, knowing ID_min, gm/ID, and ID/W
                    id_W_load = id_W_L_chart(closest_index, 2*j).(1);
                    W_load = abs(ID/id_W_load); % load successfully sized

                    % if W_gm is too small, set to minimum size
                    if W_load < L(1)
                        W_load = L(1);
                    end
    
                    % exit transconductor gm/ID search
                    ro_load = self_gain_load/gm_load;
                    possible = 1;

                    % get VGS of load for headroom calculation
                    VGS_L = abs(gmID_L_chart(closest_index, 2*j-1)).(1);
    
                    break;
                end
            end
    
            if possible
                % calculate output impedance
                rout_gm = gm*ro_gm^2;
                rout_load = gm_load*ro_load^2;
                Rout = 1/(1/rout_gm + 1/rout_load);

                if N_type
                    % calculate capacitances
                   [cgs_gm, cgd_gm] = calculate_cgs_cgd(W_gm, L_gm, cgso, tox);
                   [cgs_load, cgd_load] = calculate_cgs_cgd(W_load, L_load, cgso, tox);

                    Cin = cgs_gm + 2*cgd_gm;
                    Cout = cgd_gm + cgd_load;

                    % calculate VOH & VOL_minus_VICM
                    VOH = VDD - 2*(VGS_L - VTH);
                    VOL_minus_VICM = -VTH + (VGS_Gm - VTH); % VOL = VICM - VTH + VDSAT(Gm)

                    % calculate pm & zmx & VOCM for d2s cells
                    pm = gm_load/2/pi/(2*cgs_load + cgd_load + cgd_gm);
                    zmx = 2*pm;
                    VOCM = VDD - VGS_L;
                end                

                sizing_chart = struct('topology', "telescopic OTA", 'Gm', gm, 'W_gm', W_gm, 'L_gm', L_gm, 'W_load', W_load, 'L_load', ...
                    L_load, 'ID', ID, 'Rin', Inf, 'Rout', Rout, 'Cin', Cin, 'Cout', Cout, 'VOH', VOH, 'VOL_minus_VICM', VOL_minus_VICM, ...
                    'pm', pm, 'zmx', zmx, 'VOCM', VOCM);
                break
            end
        end    
    end
end