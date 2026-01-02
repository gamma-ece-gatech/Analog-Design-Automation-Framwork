function [possible, sizing_chart] = evaluate_comp_clamped(tp, Av_min, CL, PDK)   
    % This function takes the specifications for a clamped comparator 
    % and sizes it using the gm/ID methodology. For the clamped comparator,
    % we assume that the current mirror ratio is B = 4 by default
    % (literature says B = 3~5 usually). 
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
    %       B [num]: current mirror ratio
    %       Gm1 [num]: input pair transconductance
    %       Gm2 [num]: current mirror transconductance
    %       Wn1 [num]: width of transconductor transistor
    %       Ln1 [num]: length of transconductor transistor
    %       Wp1 [num]: width of load transistor
    %       Lp1 [num]: length of load transistor
    %       Wn2 [num]: width of NMOS current mirror device
    %       Ln2 [num]: length of NMOS current mirror device
    %       Wp2 [num]: width of PMOS current mirror device
    %       Lp2 [num]: length of PMOS current mirror device
    %       ID [num]: DC bias current
    %       ID2 [num]: current mirror / output current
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
    gmID_gm_const = 15;
    gmID_load_const = 10; 
    B = 4;
    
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
    % gmID_N_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'), 'ReadVariableNames', false);
    % gmID_P_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'), 'ReadVariableNames', false);
    
    %% GM/ID METHODOLOGY
    possible = 0; sizing_chart = struct();

    % write gm/ID parameter equations
    % size for slewing response
    SR_min = (VDD - VSS)/tp;
    Iout_min = SR_min*CL;
    Rout_min = 2*Av_min/Iout_min/gmID_gm_const;
    ID2 = Iout_min/2;
    Gm2 = gmID_load_const*ID2;
    self_gain_min = Gm2*Rout_min*2;
    ID1 = Iout_min/2/B;
    Gm1 = ID1*gmID_gm_const;
    % vdsp_max = VDD - VOH; vdsm_max = VOL - VSS;
    
    % size current mirror
    for i = 1:1:length(L)
        % loop through lengths from smallest --> largest

        % size the P current mirrors
        % find gm/ID in chart closest to gmID_load_const
        gmID_array = self_gain_P_chart.(2*i - 1);
        [~, closest_index] = min(abs(gmID_array - gmID_load_const));
        self_gain_P2 = self_gain_P_chart(closest_index, 2*i).(1);

        % check that gm/ID & L combination and ensure that fT/BW ratio is met 
        % fT_N1 = fT_N_chart(closest_index, 2*i).(1);

        % make sure we meet self gain specs
        if (self_gain_P2 < self_gain_min) % || (fT_N1 < fT_min)
            continue;
        else
            Lp2 = L(i);    
                       
            % extract W, knowing ID_min, gm/ID, and ID/W
            id_W_P2 = id_W_P_chart(closest_index, 2*i).(1);
            Wp2 = abs(ID2/id_W_P2); 

            % if W is too small, increase ID & gm until it's sufficient
            if Wp2 < L(1)
                Wp2 = L(1);
                ID2 = Wp2*abs(id_W_P2);
                Gm2 = (gmID_array(closest_index))*ID2;
            end

            % get VGS of load for headroom calculation
            % VGS_P2 = abs(gmID_P_chart(closest_index, 2*i-1)).(1);
        end

        % now size the N current mirrors
        for j = 1:1:length(L) % look for smallest (L) load that meets requirements
            % minimize capacitance

            % find gm/ID in chart closest to gmID_load_const
            gmID_array = self_gain_N_chart.(2*j - 1);
            [~, closest_index] = min(abs(gmID_array - gmID_load_const)); 

            self_gain_N2 = self_gain_N_chart(closest_index, 2*j).(1);
            % fT_P1 = fT_P_chart(closest_index, 2*j).(1);

            if (self_gain_N2 >= self_gain_min) % && (fT_P1 >= fT_min)
                % check that self gain is met
                Ln2 = L(j);                         

                % extract W, knowing ID_min, gm/ID, and ID/W
                id_W_N2 = id_W_N_chart(closest_index, 2*j).(1);
                Wn2 = abs(ID2/id_W_N2);

                % if W is too small, set to min size
                if Wn2 < L(1)
                    Wn2 = L(1);
                    % Gm2 = Gm2*Wn1*abs(id_W_N1)/ID2;
                    % ID2 = Wn1*abs(id_W_N1);
                end

                possible = 1;
                p_index = j;
                break;
            end
        end

        if possible % finish sizing current mirror
            break;
        end
    end

    if possible
        % SIZE INPUT STAGE
        Ln1 = L(1); % no gain requirement on input pair --> use Lmin
    
        % find gm/ID in chart closest to gmID_gm_const
        gmID_array = self_gain_N_chart.(1);
        [~, closest_index] = min(abs(gmID_array - gmID_gm_const));
        self_gain_N1 = self_gain_N_chart(closest_index, 2).(1);
    
        % extract W, knowing ID_min, gm/ID, and ID/W
        id_W_N1 = id_W_N_chart(closest_index, 2).(1);
        Wn1 = abs(ID1/id_W_N1);
    
        % if W_gm is too small, increase ID & gm until it's sufficient
        if Wn1 < L(1)
            Wn1 = L(1);
            ID1 = Wn1*abs(id_W_N1);
            Gm1 = (gmID_array(closest_index))*ID1;
    
            % also update current mirror stage
            Gm2 = Gm2*B*ID1/ID2;
            ID2 = B*ID1;
            Wp2 = abs(ID2/id_W_P2); 
            % leave N mirrors to be (not as important) (?)    
        end
    
        Lp1 = L(p_index); % match current mirror lengths
    
        % find gm/ID in chart closest to gmID_load_const
        gmID_array = self_gain_P_chart.(2*p_index - 1);
        [~, closest_index] = min(abs(gmID_array - gmID_load_const)); 
        self_gain_P1 = self_gain_P_chart(closest_index, 2*p_index).(1);
        
        % extract W, knowing ID_min, gm/ID, and ID/W
        id_W_P1 = id_W_P_chart(closest_index, 2*p_index).(1);
        Wp1 = abs(ID1/id_W_P1);
    
        % if W_load is too small, increase current
        if Wp1 < L(1)
            Wp1 = L(1);
            Gm1 = Gm1*Wp1*abs(id_W_P1)/ID1;
            ID1 = Wp1*abs(id_W_P1);

            % also update current mirror stage
            Gm2 = Gm2*B*ID1/ID2;
            ID2 = B*ID1;
            Wp2 = abs(ID2/id_W_P2); 
            % leave N mirrors to be (not as important) (?)  
        end
    
        % calculate output impedance
        gm1_load = Gm1*gmID_load_const/gmID_gm_const;
        rop1 = self_gain_P1/gm1_load;
        ron1 = self_gain_N1/Gm1;
        ron2 = self_gain_N2/Gm2; % Gmp2 = Gmn2
        rop2 = self_gain_P2/Gm2;
        Rs = 1/(gm1_load + 1/ron1 + 1/rop1);
        Rout = 1/(1/ron2 + 1/rop2);

        % calculate gains
        Av = B*Gm1*Rout;

        % calculate capacitances
        [cgs_N1, cgd_N1] = calculate_cgs_cgd(Wn1, Ln1, cgso, tox);
        [cgs_P1, ~] = calculate_cgs_cgd(Wp1, Lp1, cgso, tox);
        [~, cgd_N2] = calculate_cgs_cgd(Wn2, Ln2, cgso, tox);
        [cgs_P2, cgd_P2] = calculate_cgs_cgd(Wp2, Lp2, cgso, tox);

        Cin = cgd_N1 + cgs_N1; % miller effect negligable
        Cs = cgs_P1 + cgs_P2 + cgd_P2*Gm2*Rout;
        Cout = cgd_P2 + cgd_N2;

        % calculate VOH & VOL
        VOH = VDD;
        VOL = VSS;

        sizing_chart = struct('topology', "clamped", 'Av', Av, 'B', B, 'Gm1', Gm1, 'Gm2', Gm2, 'Wn1', Wn1, ...
            'Ln1', Ln1, 'Wp1', Wp1, 'Lp1', Lp1, 'Wp2', Wp2, 'Lp2', Lp2, 'Wn2', Wn2, 'Ln2', Ln2, 'ID', ID1, 'ID2', ID2, ...
            'Iout', B*ID1*2, 'Rin', Inf, 'Rs', Rs, 'Rout', Rout, 'Cin', Cin, 'Cs', Cs, 'Cout', Cout, 'VOH', VOH, 'VOL', VOL); 
    end
end