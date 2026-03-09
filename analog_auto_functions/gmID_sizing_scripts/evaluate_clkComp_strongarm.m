function [possible, sizing_chart] = evaluate_clkComp_strongarm(tp, max_offset, CL, PDK)   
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
    %       Wn34 [num]: width of load transistor
    %       Ln34 [num]: length of load transistor
    %       Wp56 [num]: width of transconductor transistor
    %       Lp56 [num]: length of transconductor transistor
    %       Wn7 [num]: width of load transistor
    %       Ln7 [num]: length of load transistor
    %       Ws [num]: width of transconductor transistor
    %       Ls [num]: length of transconductor transistor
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
    m7 = 1.2e3; b7 = 170e-6;
    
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
    Ln12 = L(1); Ln34 = L(1); Lp56 = L(1); Ln7 = L(1); Ls = L(1);
    Ws = Wmin;

    % size Wn12 based on offset requirements
    Wn12 = (AVTn/max_offset)^2/Ln12;

    % make M3 & M4 half the size of Wn12, and M5/M6 equal strength (1.5x)
    Wn34 = 0.5*Wn12; Wp56 = 1.5*Wn34;

    % calculate Iout = ICM based on tp approximations
    Iout = CL*(2*VTH + VDD)/tp;

    % based on Iout, calculate Wn7
    if (Iout < b7)
        Wn7 = Wmin;
    else
        Wn7 = (Iout - b7)/m7 + Wmin;
    end
    
    if all([Wn12, Wn34, Wp56, Wn7] < Wmax)
        possible = 1;

        % find gm/ID of devices
        id_W12 = Iout/2/Wn12; 
        id_W34 = Iout/2/Wn34;
        id_Wn_array = abs(id_W_N_chart.(2));
        [~, closest12] = min(abs(id_Wn_array - id_W12));
        gmid12 = id_W_N_chart(closest12, 1).(1);
        [~, closest34] = min(abs(id_Wn_array - id_W34));
        gmid34 = id_W_N_chart(closest34, 1).(1);

        gm12 = gmid12*Iout/2;
        gm34 = gmid34*Iout/2;

        % calculate rout
        gmro12 = self_gain_N_chart(closest12, 2).(1);
        ro12 = gmro12/gm12;
        Rout = ro12; % in amplification mode, only M12 are on

        % back-calculate Av
        Av = gm12*VTH/Iout;

        % calculate Cin & Cout
        [cgs12, cgd12] = calculate_cgs_cgd(Wn12, Ln12, cgso, tox);
        [cgs34, cgd34] = calculate_cgs_cgd(Wn34, Ln34, cgso, tox);
        [cgs56, cgd56] = calculate_cgs_cgd(Wp56, Lp56, cgso, tox);
        Cin = cgd12 + cgs12;
        Cout = cgs34 + cgd34 + cgs56 + cgd56;

        % back-calculate tp
        t1 = CL*VTH/Iout;
        t2 = gm34*CL/(1 - Cin/CL)*log(VTH);
        t3 = CL*VDD/Iout;
        tp = t1 + t2 + t3;

        sizing_chart = struct('topology', "strong-arm latch", 'Av', Av, 'tp', tp, 'Wn12', Wn12, 'Ln12', Ln12, ...
            'Wn34', Wn34, 'Ln34', Ln34, 'Wp56', Wp56, 'Lp56', Lp56, 'Wn7', Wn7, 'Ln7', Ln7, 'Ws', Ws, 'Ls', Ls, ...
            'Iout', Iout, 'Rin', Inf, 'Rout', Rout, 'Cin', Cin, 'Cout', Cout, 'VOH', VDD, 'VOL', VSS, ...
            'Vreset', VSS, 'offset', max_offset); 
    end
end