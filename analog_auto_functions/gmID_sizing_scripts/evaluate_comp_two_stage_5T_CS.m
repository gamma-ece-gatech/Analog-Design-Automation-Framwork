function sizing_chart = evaluate_comp_two_stage_5T_CS(tp, Av_min, max_offset, CL, PDK)   
    % This function takes the specifications for a two-stage comparator 
    % and sizes it using the gm/ID methodology. The two stages are a 5T
    % stage and a common source stage, respectively.
    % The goal is to meet the minimum specs while minimizing power.

    % Inputs:
    %   tp [num]: desired propagation delay
    %   Av_min [num]: minimum required DC voltage gain
    %   max_offset [num]: maximum input-referred offset allowed
    %   CL [num]: expected capacitive load
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   sizing_chart [struct]: sizing chart for OTA
    %       topology [str]: name of hardware topology used to calculate param.
    %       Av [num]: total DC voltage gain 
    %       Av1 [num]: 1st stage DC voltage gain 
    %       Av2 [num]: 2nd stage DC voltage gain 
    %       Gm1 [num]: 1st stage transconductance
    %       Gm2 [num]: 2nd stage transconductance
    %       W_gm1 [num]: width of transconductor transistor (1st stage)
    %       L_gm1 [num]: length of transconductor transistor (1st stage)
    %       W_ld1 [num]: width of load transistor (1st stage)
    %       L_ld1 [num]: length of load transistor (1st stage)
    %       W_gm2 [num]: width of transconductor transistor (2nd stage)
    %       L_gm2 [num]: length of transconductor transistor (2nd stage)
    %       W_ld2 [num]: width of load transistor (2nd stage)
    %       L_ld2 [num]: length of load transistor (2nd stage)
    %       ID1 [num]: DC bias current for 1st stage
    %       ID2 [num]: DC bias current for 2nd stage
    %       Iout [num]: output slewing current 
    %       Rin [num]: input resistance of the stage
    %       Rs [num]: output resistance of 1st stage
    %       Rout [num]: output resistance of the 2ncd stage
    %       Cin [num]: input capacitance of the stage
    %       Cs [num]: parasitic capacitance of 1st stage output node
    %       Cout [num]: output capacitance of the 2nd stage
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation
    %       offset [num]: predicted offset
    %       total_area [num]: combined W*L product of all transistors
    %       IQ [num]: combined expected quiescent current consumption

    
    % FIXED SPECIFICATIONS:
    % N_type = 1; % choose input type
    gmID_gm_const = 15; % increased gm/ID to reduce Vov 
    gmID_load_const = 10; 
    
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
        AVTn = PDK_info.AVTn;
        AVTp = PDK_info.AVTp;
    else
        error("ERROR: Invalid PDK specified! %s is not supported!", PDK);
    end
    
    %% wrap N vs. P as an if-else statement with chart select
    self_gain_N_chart = readtable(fullfile(path, 'self_gain_N_gmID.csv'), 'ReadVariableNames', false);
    self_gain_P_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'), 'ReadVariableNames', false);
    fT_N_chart = readtable(fullfile(path, 'fT_N_gmID.csv'), 'ReadVariableNames', false);
    fT_P_chart = readtable(fullfile(path, 'fT_P_gmID.csv'), 'ReadVariableNames', false);
    id_W_N_chart = readtable(fullfile(path, 'id_W_N_gmID.csv'), 'ReadVariableNames', false);
    id_W_P_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'), 'ReadVariableNames', false);
    % gmID_N_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'), 'ReadVariableNames', false);
    gmID_P_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'), 'ReadVariableNames', false);
    
    %% GM/ID METHODOLOGY
    % write gm/ID parameter equations
    overdesign = 2; % overdesign factor for tp
    Cs = 10e-15*L(1)/(65e-6); % guess (and scale based on 65nm guess)
    BW_min = 1/(2*pi*tp); % assume m = 1; k = 1
    fT_min = 10*BW_min;
    % Av_min = (VOH - VOL)/vin_min;
    self_gain_min = 2*sqrt(Av_min);
    Rout2_max = 1/(2*pi*BW_min*CL); 
    Rout1_max = 1/(2*pi*BW_min*Cs);
    % vdsp_max = VDD - VOH; vdsm_max = VOL - VSS;
    
    % size 1st stage
    possible = 0;
    for i = 1:1:length(L)
        % loop through lengths from smallest --> largest

        % size the transconductors
        % find gm/ID in chart closest to gmID_gm_const
        gmID_array = self_gain_N_chart.(2*i - 1);
        [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
        self_gain_N1 = self_gain_N_chart(closest_index, 2*i).(1);

        % check that gm/ID & L combination and ensure that fT/BW ratio is met 
        fT_N1 = fT_N_chart(closest_index, 2*i).(1);

        % make sure we meet self gain specs
        if (self_gain_N1 < self_gain_min) || (fT_N1 < fT_min)
            continue;
        else
            Ln1 = L(i);    

            % try to back-calculate Gm from Rout
            Gm1 = overdesign*self_gain_N1/Rout1_max/2;
            ID1 = Gm1/(gmID_array(closest_index)); 
                       
            % extract W, knowing ID_min, gm/ID, and ID/W
            id_W_N1 = abs(id_W_N_chart(closest_index, 2*i).(1));
            Wn1 = ID1/id_W_N1; % transconductor successfully sized

            % if W_gm is too small, adjust ID & gm until it's sufficient
            if Wn1 < Wmin
                Wn1 = Wmin;
                ID1 = Wn1*id_W_N1;
                Gm1 = (gmID_array(closest_index))*ID1;
            end
            ron1 = self_gain_N1/Gm1;
            % exit transconductor gm/ID search
        end

        % now size the load
        for j = 1:1:length(L) % look for smallest (L) load that meets requirements
            % minimize capacitance

            % find gm/ID in chart closest to gmID_load_const
            % NOTE: the load of the first stage has the same gmid as the Gm device of the 2nd stage
            gmID_array = self_gain_P_chart.(2*j - 1);
            [~, closest_index] = min(abs(gmID_array - gmID_gm_const)); 

            self_gain_P1 = self_gain_P_chart(closest_index, 2*j).(1);
            fT_P1 = fT_P_chart(closest_index, 2*j).(1);

            if (self_gain_P1 >= self_gain_min) && (fT_P1 >= fT_min)
                % check that self gain is met
                Lp1 = L(j);                         

                % extract W, knowing ID_min, gm/ID, and ID/W
                id_W_P1 = abs(id_W_P_chart(closest_index, 2*j).(1));
                Wp1 = ID1/id_W_P1; % load successfully sized

                % if W_load is too small, increase current
                if Wp1 < Wmin
                    Wp1 = Wmin;
                    Gm1 = Gm1*Wp1*id_W_P1/ID1;
                    ID1 = Wp1*id_W_P1;
                    ron1 = self_gain_N1/Gm1;
                    Wn1 = max(Wmin, ID1/id_W_N1);
                end

                % exit transconductor gm/ID search
                rop1 = self_gain_P1/Gm1; % gm_load = gm_gm = Gm1 here
                possible = 1;
                break;
            end
        end

        if possible % finish sizing first stage check
            break;
        end
    end

    if ~possible
        error("The first-stage specifications were not able to be met. Sizing failed.")
    end

    % size 2nd stage
    possible = 0;
    for i = 1:1:length(L)
        % loop through lengths from smallest --> largest

        % size the transconductors
        % find gm/ID in chart closest to gmID_gm_const
        gmID_array = self_gain_P_chart.(2*i - 1);
        [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
        self_gain_P2 = self_gain_P_chart(closest_index, 2*i).(1);

        % check that gm/ID & L combination and ensure that fT/BW ratio is met 
        fT_P2 = fT_P_chart(closest_index, 2*i).(1);

        % make sure we meet self gain specs
        if (self_gain_P2 < self_gain_min) || (fT_P2 < fT_min)
            continue;
        else
            Lp2 = L(i);    

            % try to back-calculate Gm from Rout
            Gm2 = overdesign*self_gain_P2/Rout2_max/2;
            ID2 = Gm2/(gmID_array(closest_index)); 
                       
            % extract W, knowing ID_min, gm/ID, and ID/W
            id_W_P2 = abs(id_W_P_chart(closest_index, 2*i).(1));
            Wp2 = ID2/id_W_P2; % transconductor successfully sized

            % if W_gm is too small, adjust ID & gm until it's sufficient
            if Wp2 < Wmin
                Wp2 = Wmin;
                ID2 = Wp2*id_W_P2;
                Gm2 = (gmID_array(closest_index))*ID2;
            end
            rop2 = self_gain_P2/Gm2;

            % get VGS of load for headroom calculation
            VGS_P2 = abs(gmID_P_chart(closest_index, 2*i-1)).(1);

            % exit transconductor gm/ID search
        end

        % now size the load
        for j = 1:1:length(L) % look for smallest (L) load that meets requirements
            % minimize capacitance

            % find gm/ID in chart closest to gmID_load_const
            gmID_array = self_gain_N_chart.(2*j - 1);
            [~, closest_index] = min(abs(gmID_array - gmID_load_const)); 

            self_gain_N2 = self_gain_N_chart(closest_index, 2*j).(1);
            fT_N2 = fT_N_chart(closest_index, 2*j).(1);

            if (self_gain_N2 >= self_gain_min) && (fT_N2 >= fT_min)
                % check that self gain is met
                Ln2 = L(j);                         

                % extract W, knowing ID_min, gm/ID, and ID/W
                id_W_N2 = abs(id_W_N_chart(closest_index, 2*j).(1));
                Wn2 = ID2/id_W_N2; % load successfully sized

                % if W_load is too small, adjust current
                if Wn2 < Wmin
                    Wn2 = Wmin;
                    Gm2 = Gm2*Wn2*id_W_N2/ID2;
                    ID2 = Wn2*id_W_N2;
                    rop2 = self_gain_P2/Gm2;
                    Wp2 = max(Wmin, ID2/id_W_P2);
                end

                % ensure sizing meets offset requirements
                % calculate offset
                offset_sq = AVTn^2/Wn1/Ln1 + ((gmID_load_const/gmID_gm_const)^2)*AVTp^2/Wp1/Lp1;
                offset = sqrt(offset_sq);
                if (offset > max_offset)
                    % increase Wn (and ID/Wp correspondingly)
                    % size to maintain gm/ID of all devices
                    Wn1 = (AVTn^2/Ln1 + id_W_P1/id_W_N1/Lp1*(AVTp*gmID_load_const/gmID_gm_const)^2)/max_offset^2;
                    if (Wn1*id_W_N1/min([id_W_N1, id_W_P1]) > Wmax)
                        Wn1 = Wmax*min([id_W_N1, id_W_P1])/id_W_N1;
                    end
                    ID1 = Wn1*id_W_N1;
                    Wp1 = ID1/id_W_P1;
                    offset_sq = AVTn^2/Wn1/Ln1 + ((gmID_load_const/gmID_gm_const)^2)*AVTp^2/Wp1/Lp1;
                    offset = sqrt(offset_sq);

                    if any([Wp1, Wn1] > Wmax)
                        error("Transistor width exceeded Wmax (%sm)! Please reduce offset requirements.", num2spectre(Wmax));
                    end
                end

                % exit transconductor gm/ID search
                gm_load = Gm2*gmID_load_const/gmID_gm_const;
                ron2 = self_gain_N2/gm_load;
                possible = 1;
                break;
            end
        end

        if possible % finish sizing second stage check
            break;
        end
    end

    if ~possible
        error("The second-stage specifications were not able to be met. Sizing failed.")
    end

    if any([Wp1, Wn1] > Wmax)
        error("Transistor width exceeded Wmax (%sm)! Please adjust specifications.", num2spectre(Wmax));
    end

    % calculate output impedance
    Rs = 1/(1/ron1 + 1/rop1);
    Rout = 1/(1/ron2 + 1/rop2);

    % calculate gains
    Av1 = Gm1*Rs; Av2 = Gm2*Rout;
    Av = Av1*Av2;

    % calculate capacitances
    [~, cgd_N1] = calculate_cgs_cgd(Wn1, Ln1, cgso, tox);
    [cgs_N2, cgd_N2] = calculate_cgs_cgd(Wn2, Ln2, cgso, tox);
    [~, cgd_P2] = calculate_cgs_cgd(Wp2, Lp2, cgso, tox);

    % assuming Gm*Rout >> 1
    Cin = cgd_N1*Av1;
    Cs = cgd_P2*Av2;
    Cout = cgd_P2 + cgd_N2 + cgs_N2;

    % calculate VOH & VOL
    VOH = VDD - (VGS_P2 - VTH);
    VOL = VSS;

    % calculate total area & IQ for performance comparison
    total_area = 2*Wn1*Ln1 + 2*Wp1*Lp1 + Wp2*Lp2 + 2*Wn2*Ln2;
    IQ = ID1 + ID2;

    sizing_chart = struct('topology', "two-stage 5T OTA-CS", 'Av', Av, 'Av1', Av1, 'Av2', Av2, 'Gm1', Gm1, 'Gm2', Gm2, ...
        'W_gm1', Wn1, 'L_gm1', Ln1, 'W_ld1', Wp1, 'L_ld1', Lp1, 'W_gm2', Wp2, 'L_gm2', Lp2, 'W_ld2', Wn2, 'L_ld2', ...
        Ln2, 'ID1', ID1, 'ID2', ID2, 'Iout', ID2, 'Rin', Inf, 'Rs', Rs, 'Rout', Rout, 'Cin', Cin, 'Cs', Cs, 'Cout', Cout, ...
        'VOH', VOH, 'VOL', VOL, 'offset', offset, 'total_area', total_area, 'IQ', IQ); 
end