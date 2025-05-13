function [possible, sizing_chart] = evaluate_Gt_PMOS(vdo, id, PDK)
    % This function takes the specifications for a tunable conductance cell
    % and sizes it using square law approximation for channel resistance.
    % The transconductance is found using the gm/ID methodology.
    % The goal is to meet the minimum specs while minimizing power.

    % NOTE: This cell is primarily used for the LDO model. As a result, we
    % calculate sizing based on drop-out voltage.

    % Inputs:
    %   vdo: drop-out voltage of the pass transistor
    %   id: drain current required by output
    
    % Outputs:
    %   possible: boolean value that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart: struct that contains sizing calculated using gm/ID
    %       topology: name of hardware topology used to calculate param.
    %       Gm: overall transconductance that can be sized for
    %       W: width of PMOS
    %       L: length of PMOS
    %       Rin1: input resistance of source port
    %       Rin2: input resistance of the gate port
    %       Rout: output resistance of the stage
    %       Cin1: input capacitance of the source port
    %       Cin2: input capacitance of the gate port
    %       Cout: output capacitance of the stage
    %       VOH: upper output voltage headroom
    %       VOL: lower output voltage headroom
    %       zby: bypass zero (in gate-to-drain path)
    %       Rch: approximated channel resistance
    %       VGS: gate-source voltage to drive id
   
    % PDK SPECIFICATION:
    if matches(PDK, "3400_180nm")
        tox = 4e-9;
        Lmin = 180e-9;
        path = "gmID_automation/gmID_charts_180nm_0.4V";
        VDD = 5; VSS = 0; % V
        VTH = 0.5;
        mu_n = 0.0265;
        mu_p = 0.0103;
    elseif matches(PDK, "FreePDK_45nm_VTG")
        cgso = 1.1e-10;
        tox = 1.14e-9;
        Lmin = 45e-9;
        path = "gmID_automation/gmID_charts_FreePDK_45nm_VTG_0.3V";
        VDD = 1.8; VSS = 0; % V
        VTH = 0.4;
        mu_n = 0.045;
        mu_p = 0.02;
    else
        fprintf(2, "ERROR: Invalid PDK specified! %s is not supported!\n", PDK);
        return
    end
    
    %% CALCULATE WIDTH FROM RCH --> ASSUMING VDS = V_DROPOUT
    possible = 0; sizing_chart = struct();

    % load in sizing charts for PMOS device
    % NOTE: id/W is a direct function of vdo
    id_W_Gm_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'));
    self_gain_Gm_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'));
    gmID_Vgs_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'));

    % find vgs from vdo = vdsat
    vgs_max = vdo + VTH;
    vgs_array = gmID_Vgs_chart.(1); % for minimum length
    [error, closest_index] = min(abs(vgs_array - vgs_max));
    
    % make sure closest vgs doesn't exceed vgs_max
    if (error > 0)
        closest_index = closest_index - 1;
    end
    VGS = gmID_Vgs_chart(closest_index, 1).(1);

    % find gm from gm/ID
    gmID = gmID_Vgs_chart(closest_index, 2).(1);
    gm = gmID*id;

    % find W from self-gain
    id_W = id_W_Gm_chart(closest_index, 2).(1);
    W = abs(id/id_W);

    % find ro from gm & self-gain
    self_gain = self_gain_Gm_chart(closest_index, 2).(1);
    ro = self_gain/gm;

    % make sure calculated Rch doesn't exceed vdo/id
    % calculate kappa = mu * Cox
    epsilon0 = 8.854e-12;
    epsilonr = 3.9;
    Cox = epsilon0*epsilonr/tox;
    kappa_p = mu_p*Cox;

    % calculate Wmin from Rch_max
    Rch_max = vdo/id;
    while 1
        Rch = Lmin/(kappa_p*W*(VDD - VTH - 0.5*vdo));
        if (Rch <= Rch_max)
            possible = 1;
            break
        end

        % keep increasing W by decrementing VGS
        closest_index = closest_index - 1;
        VGS = gmID_Vgs_chart(closest_index, 1).(1);

        % find gm from gm/ID
        gmID = gmID_Vgs_chart(closest_index, 2).(1);
        gm = gmID*id;
    
        % find W from self-gain
        id_W = id_W_Gm_chart(closest_index, 2).(1);
        W = abs(id/id_W);
    
        % find ro from gm & self-gain
        self_gain = self_gain_Gm_chart(closest_index, 2).(1);
        ro = self_gain/gm;
    end

    % calculate port impedances
    Rin2 = 1/gm;
    Rin1 = Inf;
    Rout = ro;

    % calculate capacitances
    [cgs, cgd] = calculate_cgs_cgd(W, Lmin, cgso, tox);

    % assuming Gm*Rout >> 1
    Cin2 = cgs;
    Cin1 = self_gain*cgd;
    Cout = cgd;

    % calculate VOH & VOL as a function of VICM
    VOH = VDD - vdo; % limited by drop-out (?)
    VOL = VSS; % no limit to how low drain voltage can go 

    % calculate zby
    zby = gm/2/pi/cgd;

    % construct sizing chart
    if possible
        sizing_chart = struct('topology', "PMOS pass transistor", 'Gm', gm, 'W', W, 'L', Lmin, 'Rin1', Rin1, 'Rin2', Rin2, ...
            'Rout', Rout, 'Cin1', Cin1, 'Cin2', Cin2, 'Cout', Cout, 'VOH', VOH, 'VOL', VOL, 'zby', zby, 'Rch', Rch, 'VGS', VGS);
    end
end