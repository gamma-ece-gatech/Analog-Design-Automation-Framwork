function [possible, sizing_chart] = evaluate_clkComp_miyahara(tp, max_offset, CL, PDK)   
    % This function takes the specifications for a clocked strongarm
    % comparator and sizes it methodologically.

    % The goal is to meet the minimum specs while minimizing power.

    % Inputs:
    %   tp [num]: desired propagation delay
    %   max_offset [num]: maximum input-referred offset allowed
    %   CL [num]: expected capacitive load
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart for OTA
    %       topology [str]: name of hardware topology used to calculate param.
    %       Av [num]: total DC voltage gain 
    %       tp [num]: anticipated propagation time 
    %       Wn12 [num]: width of transconductor transistor
    %       Ln12 [num]: length of transconductor transistor
    %       Wp34 [num]: width of load transistor
    %       Lp34 [num]: length of load transistor
    %       Wn5 [num]: width of transconductor transistor
    %       Ln5 [num]: length of transconductor transistor
    %       Wn67 [num]: width of load transistor
    %       Ln67 [num]: length of load transistor
    %       Wn89 [num]: width of load transistor
    %       Ln89 [num]: length of load transistor
    %       Wp1011 [num]: width of load transistor
    %       Lp1011 [num]: length of load transistor
    %       Wn1213 [num]: width of load transistor
    %       Ln1213 [num]: length of load transistor
    %       Wp1415 [num]: width of load transistor
    %       Lp1415 [num]: length of load transistor
    %       Iout [num]: output slewing current
    %       Rin [num]: input resistance
    %       Rs [num]: resistance at mirror node
    %       Rout [num]: output resistance
    %       Cin [num]: input capacitance
    %       Cout [num]: output capacitance
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation
    %       Vreset [num]: output value during reset phase
    %       offset [num]: predicted offset


    % FIXED CONSTANTS:
    % from simulation
    mn = 1.2e3; bn = 170e-6;
    mp = 600; bp = 100e-6;
    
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
        % AVTp = PDK_info.AVTp;
    else
        fprintf(2, "ERROR: Invalid PDK specified! %s is not supported!\n", PDK);
        return
    end

    %% wrap N vs. P as an if-else statement with chart select
    self_gain_N_chart = readtable(fullfile(path, 'self_gain_N_gmID.csv'), 'ReadVariableNames', false);
    % self_gain_P_chart = readtable(fullfile(path, 'self_gain_P_gmID.csv'), 'ReadVariableNames', false);
    % fT_N_chart = readtable(fullfile(path, 'fT_N_gmID.csv'), 'ReadVariableNames', false);
    % fT_P_chart = readtable(fullfile(path, 'fT_P_gmID.csv'), 'ReadVariableNames', false);
    id_W_N_chart = readtable(fullfile(path, 'id_W_N_gmID.csv'), 'ReadVariableNames', false);
    % id_W_P_chart = readtable(fullfile(path, 'id_W_P_gmID.csv'), 'ReadVariableNames', false);
    % gmID_N_chart = readtable(fullfile(path, 'gmID_vs_Vgs_N.csv'), 'ReadVariableNames', false);
    % gmID_P_chart = readtable(fullfile(path, 'gmID_vs_Vsg_P.csv'), 'ReadVariableNames', false);
    
    %% SIZING METHODOLOGY
    possible = 0; sizing_chart = struct();

    % choose minimum length devices for faster speed
    Ln12 = L(1); Ln34 = L(1); Ln5 = L(1); 
    Ln67 = L(1); Ln89 = L(1); Lp1011 = L(1); Ln1213 = L(1); Lp1415 = L(1);
    Wn34 = Wmin; Wn5 = Wmin;

    % size Wn12 based on offset requirements
    Wn12 = (AVTn/max_offset)^2/Ln12;

    % size M14/15 based off timing
    [cgs8, cgd8] = calculate_cgs_cgd(5e-6, Ln89, cgso, tox); % assume sizing
    [cgs12, cgd12] = calculate_cgs_cgd(5e-6, Ln1213, cgso, tox); % assume sizing
    [cgs14, cgd14] = calculate_cgs_cgd(10e-6, Lp1415, cgso, tox); % assume sizing
    [~, cgd3] = calculate_cgs_cgd(Wn34, Ln34, cgso, tox); % assume sizing
    ICM1 = bn;
    t1 = (cgs8 + cgd8 + cgs12 + cgd12 + cgs14 + cgd14 + cgd3)*VDD/ICM1;

    % calculate Iout = ICM2 based on tp approximations
    Iout = CL*VDD/(tp - t1);    

    % based on Iout, calculate Wp1415
    if (Iout < bp)
        Wp1415 = Wmin;
    else
        Wp1415 = (Iout - bp)/mp + Wmin;
    end

    % make the rest of the 2nd stage 1/2 the size of input pair
    Wn67 = 0.5*Wn12; Wn89 = 0.5*Wn12; 
    Wn1213 = 0.5*Wn12; Wp1011 = 0.5*Wn12*1.5;

    if all([Wn12, Wn67, Wn89, Wp1011, Wn1213, Wp1415] < Wmax)
        possible = 1;

        % find gm/ID of devices
        id_W12 = ICM1/2/Wn12;
        id_Wn_array = abs(id_W_N_chart.(2));
        [~, closest12] = min(abs(id_Wn_array - id_W12));
        gmid12 = id_W_N_chart(closest12, 1).(1);
        gm12 = gmid12*ICM1/2;

        % calculate rout
        gmro12 = self_gain_N_chart(closest12, 2).(1);
        ro12 = gmro12/gm12;
        Rout = ro12; % in amplification mode, only M12 are on

        % back-calculate Av
        Av = gm12*VTH/Iout;

        % calculate Cin & Cout
        [cgs12, cgd12] = calculate_cgs_cgd(Wn12, Ln12, cgso, tox);
        [cgs67, cgd67] = calculate_cgs_cgd(Wn67, Ln67, cgso, tox);
        [cgs1011, cgd1011] = calculate_cgs_cgd(Wp1011, Lp1011, cgso, tox);
        Cin = cgd12 + cgs12;
        Cout = cgs67 + cgd67 + cgs1011 + cgd1011;
        
        % back-calculate tp
        [cgs8, cgd8] = calculate_cgs_cgd(Wn89, Ln89, cgso, tox); % assume sizing
        [cgs12, cgd12] = calculate_cgs_cgd(Wn1213, Ln1213, cgso, tox); % assume sizing
        [cgs14, cgd14] = calculate_cgs_cgd(Wp1415, Lp1415, cgso, tox); % assume sizing
        t1 = (cgs8 + cgd8 + cgs12 + cgd12 + cgs14 + cgd14 + cgd3)*VDD/ICM1;
        t2 = CL*VDD/Iout;
        tp = t1 + t2;

        sizing_chart = struct('topology', "miyahara two-stage", 'Av', Av, 'tp', tp, 'Wn12', Wn12, 'Ln12', Ln12, ...
            'Wn34', Wn34, 'Ln34', Ln34, 'Wn5', Wn5, 'Ln5', Ln5, 'Wn67', Wn67, 'Ln67', Ln67, 'Wn89', Wn89, 'Ln89', Ln89, ...
            'Wp1011', Wp1011, 'Wn1213', Wn1213, 'Wp1415', Wp1415, 'Lp1415', Lp1415, 'Iout', Iout, 'Rin', Inf, 'Rout', Rout, ...
            'Cin', Cin, 'Cout', Cout, 'VOH', VDD, 'VOL', VSS, 'Vreset', VDD, 'offset', max_offset); 
    end
end