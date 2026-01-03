function [possible, sizing_chart] = evaluate_comp_self_biased(tp, Av_min, CL, PDK)   
    % This function takes the specifications for a self-biased comparator 
    % and sizes it using the gm/ID methodology.

    % The goal is to meet the minimum specs while minimizing power.

    % Inputs:
    %   tp [num]: desired propagation delay
    %   Av_min [num]: minimum required DC voltage gain
    %   CL [num]: expected capacitive load
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart for OTA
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

    
    % FIXED SPECIFICATIONS:
    % N_type = 1; % choose input type
    gmID_gm_const = 12;
    % NP_ratio = 1.5; % this is set by Wn/Wp sizing
    inv_bias_W_ratio = 0.5; % expected ratio between widths of inv vs. bias transistors
    DC_max_curr_ratio = 2; % expected ratio between quiescent DC current and output slewing current
    overdesign_ratio = 1;
    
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
        % VTH = 0.5; % V % for 180nm, a transistor with no body effect has this approx. threshold
    elseif matches(PDK, "FreePDK_45nm_VTG")
        cgso = 1.1e-10;
        tox = 1.14e-9;
        L = (45e-9).*(1:1:10);
        path = "gmID_automation/gmID_charts_FreePDK_45nm_VTG_0.3V";
        VDD = 1.8; VSS = 0; % V
        % VTH = 0.4; % V % much lower if L = Lmin, but threshold rapidly increases to 400mV with L
    else
        fprintf(2, "ERROR: Invalid PDK specified! %s is not supported!\n", PDK);
        return
    end
    
    %% wrap N vs. P as an if-else statement with chart select
    self_gain_N_chart = readtable(fullfile(path, 'self_gain_N_gmID.csv'), 'ReadVariableNames', false);
    self_gain_P_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'), 'ReadVariableNames', false);
    % fT_N_chart = readtable(fullfile(path, 'fT_N_gmID.csv'), 'ReadVariableNames', false);
    % fT_P_chart = readtable(fullfile(path, 'fT_P_gmID.csv'), 'ReadVariableNames', false);
    id_W_N_chart = readtable(fullfile(path, 'id_W_N_gmID.csv'), 'ReadVariableNames', false);
    id_W_P_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'), 'ReadVariableNames', false);
    gmID_N_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'), 'ReadVariableNames', false);
    gmID_P_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'), 'ReadVariableNames', false);
    
    %% GM/ID METHODOLOGY
    possible = 0; sizing_chart = struct();

    % write gm/ID parameter equations
    % size for slewing response
    SR_min = (VDD - VSS)/tp;
    Iout_min = SR_min*CL;
    ID = overdesign_ratio*Iout_min/2/DC_max_curr_ratio; % ID is bias current through ONE branch
    self_gain_min = Av_min;
    
    % size inverter pairs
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
            id_W_N = id_W_N_chart(closest_index, 2*i).(1);
            Wn = abs(ID/id_W_N); 

            % if W is too small, increase ID & gm until it's sufficient
            if Wn < L(1)
                Wn = L(1);
                ID = Wn*abs(id_W_N);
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
                id_W_P = id_W_P_chart(closest_index, 2*j).(1);
                Wp = abs(ID/id_W_P);

                % if W is too small, set to min size
                if Wp < L(1)
                    Wp = L(1);
                    gmn = gmn*Wp*abs(id_W_P)/ID;
                    ID = Wp*abs(id_W_P);
                end
                gmp = (gmID_array(closest_index))*ID;

                possible = 1;
                break;
            end
        end

        if possible % finish sizing inverter pair
            break;
        end
    end

    if possible
        % size bias transistors
        % use same lengths as inverter pairs
        Lb = Ln; Lt = Lp;
        Wb = Wn*inv_bias_W_ratio; 
        Wt = Wp*inv_bias_W_ratio;
        % if W is too small, set to min size
        if Wb < L(1)
            Wb = L(1);
        end
        if Wt < L(1)
            Wt = L(1);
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

        sizing_chart = struct('topology', "self-biased", 'Av', Av, 'Gm1', Gm, 'Wn', Wn, 'Ln', Ln, ...
            'Wp', Wp, 'Lp', Lp, 'Wt', Wt, 'Lt', Lt, 'Wb', Wb, 'Lb', Lb, 'ID', ID, 'Iout', Iout, ...
            'Rin', Inf, 'Rs', Rs, 'Rout', Rout, 'Cin', Cin, 'Cs', Cs, 'Cout', Cout, 'VOH', VDD, 'VOL', VSS); 
    end
end