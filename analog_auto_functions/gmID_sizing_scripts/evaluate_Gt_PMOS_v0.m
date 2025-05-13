function [possible, sizing_chart] = evaluate_Gt_PMOS(vin0, vctrl0, vdo, id, PDK)
    % This function takes the specifications for a tunable conductance cell
    % and sizes it using square law approximation for channel resistance.
    % The transconductance is found using the gm/ID methodology.
    % The goal is to meet the minimum specs while minimizing power.

    % NOTE: This cell is primarily used for the LDO model. As a result, we
    % calculate sizing based on drop-out voltage.

    % Inputs:
    %   vin0: common-mode level of the source terminal
    %   vctrl0: common-mode level of the gate terminal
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
    
    % FIXED SPECIFICATIONS:
    
    % gm/ID simulation information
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

    % calculate kappa = mu * Cox
    epsilon0 = 8.854e-12;
    epsilonr = 3.9;
    Cox = epsilon0*epsilonr/tox;
    kappa_p = mu_p*Cox;
    
    % calculate Wmin from (max) Rch
    Rch = vdo/id;
    Wmin = Lmin/(kappa_p*Rch*(vin0 - vctrl0 - VTH - 0.5*vdo));

    % load in sizing charts for PMOS device
    % NOTE: id/W is a direct function of vdo
    id_W_Gm_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'));
    self_gain_Gm_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'));
    gmID_Vgs_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'));

    % iterate and increase W until we find a possible sizing
    W = Wmin;
    while 1
        % find gm from id/W
        id_W = -id/W;
        id_W_array = id_W_Gm_chart.(2); % for minimum length
        [error, closest_index] = min(abs(id_W_array - id_W));
        gmID = id_W_Gm_chart(closest_index, 1).(1);
        gm = gmID*id;
    
        % find ro from gm & self-gain
        self_gain = self_gain_Gm_chart(closest_index, 2).(1);
        ro = self_gain/gm;
    
        % calculate VGS
        VGS = gmID_Vgs_chart(closest_index, 1).(1);

        % make sure the error rate between id/W found and id/W calculated 
        % does not exceed 15%, and VGS doesn't exceed half of supply
        if (abs(error/id_W) > 0.15)
            % set id_W to its max value so that it doesn't exceed the error
            id_W_found = id_W_Gm_chart(closest_index, 2).(1);
            id_W_max = 1.15*id_W_found;
            W = abs(id/id_W_max);
            continue
        elseif (VGS > 0.5*(VDD - VSS))
            % move up one index in gm/ID to Vov
            closest_index = closest_index - 1;
            id_W_new = id_W_Gm_chart(closest_index, 2).(1);
            W = abs(id/id_W_new);
        else
            possible = 1;
            break
        end
    end

    %% iterate and change Wmax for smaller and smaller W until 
    %   1) we find a matching id/W
    %   2) VGS doesn't exceed limits

    % calculate port impedances
    Rin1 = 1/gm;
    Rin2 = Inf;
    Rout = ro;

    % calculate capacitances
    [cgs, cgd] = calculate_cgs_cgd(W, Lmin, cgso, tox);

    % assuming Gm*Rout >> 1
    Cin1 = cgs;
    Cin2 = self_gain*cgd;
    Cout = cgd;

    % calculate VOH & VOL as a function of VICM
    VOH = VDD - vdo; % limited by drop-out (?)
    VOL = -Inf; % no limit to how low drain voltage can go 

    % calculate zby
    zby = gm/2/pi/cgd;

    % construct sizing chart
    sizing_chart = struct('topology', "PMOS pass transistor", 'Gm', gm, 'W', W, 'L', Lmin, 'Rin1', Rin1, 'Rin2', Rin2, ...
        'Rout', Rout, 'Cin1', Cin1, 'Cin2', Cin2, 'Cout', Cout, 'VOH', VOH, 'VOL', VOL, 'zby', zby, 'Rch', Rch, 'VGS', VGS);
end