function sizing_chart = evaluate_comp_self_biased(tp, Av_min, max_offset, CL, PDK)   
    % This function takes the specifications for a self-biased comparator 
    % and sizes it using the gm/ID methodology.

    % The goal is to meet the minimum specs while minimizing power.

    % Inputs:
    %   tp [num]: desired propagation delay
    %   Av_min [num]: minimum required DC voltage gain
    %   max_offset [num]: maximum input-referred offset allowed
    %   CL [num]: expected capacitive load
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   sizing_chart [struct]: sizing chart for the soft cell
    %       topology [str]: name of hardware topology used to calculate param.
    %       Av [num]: total DC voltage gain 
    %       Gm1 [num]: total transconductance
    %       Wn [num]: width of transconductor transistor
    %       Ln [num]: length of transconductor transistor
    %       Wp [num]: width of load transistor
    %       Lp [num]: length of load transistor
    %       Wt [num]: width of NMOS current mirror device
    %       Lt [num]: length of NMOS current mirror device
    %       Wb [num]: width of PMOS current mirror device
    %       Lb [num]: length of PMOS current mirror device
    %       ID [num]: DC bias current
    %       Iout [num]: output slewing current
    %       Rin [num]: input resistance
    %       Rs [num]: resistance at mirror node
    %       Rout [num]: output resistance
    %       Cin [num]: input capacitance
    %       Cs [num]: parasitic capacitance at mirror node
    %       Cout [num]: output capacitance
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation
    %       offset [num]: predicted offset
    %       total_area [num]: combined W*L product of all transistors
    %       IQ [num]: combined expected quiescent current consumption

    
    % FIXED SPECIFICATIONS:
    % N_type = 1; % choose input type
    gmID_gm_const = 12;
    % NP_ratio = 1.5; % this is set by Wn/Wp sizing
    inv_bias_W_ratio = 0.5; % expected ratio between widths of inv vs. bias transistors
    DC_max_curr_ratio = 2; % expected ratio between quiescent DC current and output slewing current
    overdesign_ratio = 1;
    
    % GET PDK INFO:
    [valid_PDK, PDK_info] = get_PDK_info(PDK);
    if valid_PDK
        cgso = PDK_info.cgso;
        tox = PDK_info.tox;
        L = PDK_info.L;
        path = PDK_info.path;
        VDD = PDK_info.VDD; 
        VSS = PDK_info.VSS;
        % VTH = PDK_info.VTH;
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
    % fT_N_chart = readtable(fullfile(path, 'fT_N_gmID.csv'), 'ReadVariableNames', false);
    % fT_P_chart = readtable(fullfile(path, 'fT_P_gmID.csv'), 'ReadVariableNames', false);
    id_W_N_chart = readtable(fullfile(path, 'id_W_N_gmID.csv'), 'ReadVariableNames', false);
    id_W_P_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'), 'ReadVariableNames', false);
    % gmID_N_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'), 'ReadVariableNames', false);
    % gmID_P_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'), 'ReadVariableNames', false);
    
    %% GM/ID METHODOLOGY
    % write gm/ID parameter equations
    % size for slewing response
    SR_min = (VDD - VSS)/tp;
    Iout_min = SR_min*CL;
    ID = overdesign_ratio*Iout_min/2/DC_max_curr_ratio; % ID is bias current through ONE branch
    self_gain_min = Av_min;
    
    % size inverter pairs
    possible = 0;
    for i = 1:1:length(L)
        % loop through lengths from smallest --> largest

        % find gm/ID in chart closest to gmID_gm_const
        gmID_array = self_gain_N_chart.(2*i - 1);
        [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
        self_gain_N = self_gain_N_chart(closest_index, 2*i).(1);

        % make sure we meet self gain specs
        if (self_gain_N < self_gain_min) % || (fT_N1 < fT_min)
            continue;
        else
            Ln = L(i);    
                       
            % extract W, knowing ID_min, gm/ID, and ID/W
            id_W_N = abs(id_W_N_chart(closest_index, 2*i).(1));
            Wn = ID/id_W_N; 

            % if W is too small, modify ID & gm until it's sufficient
            if Wn < Wmin
                Wn = Wmin;
                ID = Wn*id_W_N;
            end
            gmn = (gmID_array(closest_index))*ID;

            % get VGS of load for headroom calculation
            % VGS_P2 = abs(gmID_P_chart(closest_index, 2*i-1)).(1);
        end

        for j = 1:1:length(L)
            % find gm/ID in chart closest to gmID_gm_const
            gmID_array = self_gain_P_chart.(2*j - 1);
            [~, closest_index] = min(abs(gmID_array - gmID_gm_const)); 

            self_gain_P = self_gain_P_chart(closest_index, 2*j).(1);

            if (self_gain_P >= self_gain_min) % && (fT_P1 >= fT_min)
                % check that self gain is met
                Lp = L(j);                         

                % extract W, knowing ID_min, gm/ID, and ID/W
                id_W_P = abs(id_W_P_chart(closest_index, 2*j).(1));
                Wp = ID/id_W_P;

                % if W is too small, modify ID & gm until it's sufficient
                if Wp < Wmin
                    Wp = Wmin;
                    gmn = gmn*Wp*id_W_P/ID;
                    ID = Wp*id_W_P;
                    Wn = max(Wmin, ID/id_W_N); % resize Wn to maintain NP balance
                end
                gmp = (gmID_array(closest_index))*ID;

                % ensure sizing meets offset requirements
                % calculate offset
                offset_sq = AVTn^2/Wn/Ln + AVTp^2/Wp/Lp;
                offset = sqrt(offset_sq);
                if (offset > max_offset)
                    % increase Wn (and ID/Wp correspondingly)
                    % size to maintain gm/ID of all devices
                    Wn = (AVTn^2/Ln + id_W_P/id_W_N/Lp*AVTp^2)/max_offset^2;
                    if (Wn*id_W_N/min([id_W_N, id_W_P]) > Wmax)
                        Wn = Wmax*min([id_W_N, id_W_P])/id_W_N;
                    end
                    ID = Wn*id_W_N;
                    Wp = ID/id_W_P;
                    offset_sq = AVTn^2/Wn/Ln + AVTp^2/Wp/Lp;
                    offset = sqrt(offset_sq);

                    if any([Wn, Wp] > Wmax)
                        error("Transistor width exceeded Wmax (%sm)! Please reduce offset requirements.", num2spectre(Wmax));
                    end
                end

                possible = 1;
                break;
            end
        end

        if possible % finish sizing inverter pair
            break;
        end
    end

    if ~possible
        error("The inverter pair specifications were not able to be met. Sizing failed.")
    end

    if any([Wn, Wp] > Wmax)
        error("Transistor width exceeded Wmax (%sm)! Please adjust specifications.", num2spectre(Wmax));
    end

    % size bias transistors
    % use same lengths as inverter pairs
    Lb = Ln; Lt = Lp;
    Wb = Wn*inv_bias_W_ratio; 
    Wt = Wp*inv_bias_W_ratio;
    % if W is too small, set to min size (ratio is less than 1)
    if Wb < Wmin
        Wb = Wmin;
    end
    if Wt < Wmin
        Wt = Wmin;
    end

    % calculate slewing current
    Iout = ID*2*DC_max_curr_ratio;

    % calculate Gm
    Gm = gmn + gmp;

    % calculate impedances
    rop = self_gain_P/gmp;
    ron = self_gain_N/gmn;
    Rs = 1/(1/ron + 1/rop);
    Rout = 1/(1/ron + 1/rop);

    % calculate gain
    Av = Gm*Rout;

    % calculate capacitances
    [cgs_N, cgd_N] = calculate_cgs_cgd(Wn, Ln, cgso, tox);
    [cgs_P, cgd_P] = calculate_cgs_cgd(Wp, Lp, cgso, tox);
    % [cgs_T, cgd_T] = calculate_cgs_cgd(Wt, Lt, cgso, tox);
    % [cgs_B, cgd_B] = calculate_cgs_cgd(Wb, Lb, cgso, tox);

    Cin = cgs_N + cgd_N + cgs_P + cgd_P;
    Cs = Rs*(gmn*cgd_N + gmp*cgd_P); % + cgs_B + cgd_B + cgs_T + cgd_T 
    Cout = cgd_N + cgd_P;

    % calculate total area & IQ for performance comparison
    total_area = 2*Wn*Ln + 2*Wp*Lp + Wt*Lt + Wb*Lb;
    IQ = ID;

    sizing_chart = struct('topology', "self-biased", 'Av', Av, 'Gm1', Gm, 'Wn', Wn, 'Ln', Ln, ...
        'Wp', Wp, 'Lp', Lp, 'Wt', Wt, 'Lt', Lt, 'Wb', Wb, 'Lb', Lb, 'ID', ID, 'Iout', Iout, ...
        'Rin', Inf, 'Rs', Rs, 'Rout', Rout, 'Cin', Cin, 'Cs', Cs, 'Cout', Cout, 'VOH', VDD, ...
        'VOL', VSS, 'offset', offset, 'total_area', total_area, 'IQ', IQ); 
end