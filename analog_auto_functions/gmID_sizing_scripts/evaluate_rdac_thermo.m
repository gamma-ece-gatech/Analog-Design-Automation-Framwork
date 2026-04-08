function [possible, sizing_chart] = evaluate_rdac_thermo(B, Rout_total, PDK)   
    % This function takes the specifications for a resistor DAC (RDAC) with
    % thermometer encoding and sizes it methodologically.

    % NOTE: Without a methodological way to predict Ron of FET switches,
    % we skip sizing the switches methodologically and use a fixed W/L
    % ratio. Can modify this later to allow user to tune W manually.

    % Inputs:
    %   B [num]: number of DAC bits
    %   Rout_total [num]: required output resistance of the RDAC 
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart for the soft cell
    %       topology [str]: name of hardware topology used to calculate param.
    %       Ru [num array]: RDAC unit resistance
    %       Ws [num]: anticipated propagation time 
    %       Ls [num]: width of transconductor transistor
    %       Rop [num]: estimated (pull-up) on-resistance of switches
    %       Rom [num]: estimated (pull-down) on-resistance of switches
    %       Cp [num]: estimated parasitic resistance contributed by switch
    %       Rin [num]: input resistance
    %       Cin [num]: input capacitance
    %       Rout [num]: output resistance
    %       Cout [num]: output capacitance
    %       In [num]: ideal output current per branch
    %       Vrefp [num]: Vrefp voltage
    %       Vrefm [num]: Vrefm voltage

    % FIXED CONSTRAINTS:
    % just guessing first-try switch width
    switch_W_L_ratio = 10;
    
    % GET PDK INFO:
    [valid_PDK, PDK_info] = get_PDK_info(PDK);
    if valid_PDK
        cgso = PDK_info.cgso;
        tox = PDK_info.tox;
        L = PDK_info.L;
        VDD = PDK_info.VDD; 
        VSS = PDK_info.VSS;
        % VTH = PDK_info.VTH;
        % Wmin = PDK_info.Wmin;
        % Wmax = PDK_info.Wmax;
        Rmin = PDK_info.Rmin;
        Rmax = PDK_info.Rmax;
    else
        error("ERROR: Invalid PDK specified! %s is not supported!", PDK);
    end

    %% SIZING METHODOLOGY
    % calculate R array based on Rout_total
    M = 2^(B - 1);
    R_unit = M*Rout_total;
    if (R_unit < Rmin) || (R_unit > Rmax)
        error("Unit R of %0.3e Ohms for the RDAC is out of range!", R_unit);
    else
        possible = 1;
    end
    In = (VDD - VSS)/R_unit;
    
    % switches have minimum length and fixed width 
    Ls = L(1);
    Ws = Ls*switch_W_L_ratio;
    
    % NO RON PREDICTION CURRENTLY
    Rop = NaN; Rom = NaN;
    [cgs, cgd] = calculate_cgs_cgd(Ws, Ls, cgso, tox);
    % extract channel capacitance from cgs & cgd
    Cch = 1.5*(cgs - cgd); % each complementary switch contributes 0.5cch = total is 1x cch

    % build sizing chart
    sizing_chart = struct('topology', "thermometer RDAC", 'Ru', R_unit, 'Ws', Ws, 'Ls', Ls, ...
        'Rop', Rop, 'Rom', Rom, 'Cp', Cch, 'Rin', Inf, 'Cin', 2*Cch, 'Rout', Rout_total, 'Cout', 0, ...
        'In', In, 'Vrefp', VDD, 'Vrefm', VSS);
end