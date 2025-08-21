function [possible, sizing_chart] = evaluate_Rpv_PMOS_Sp(vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, PDK)
    % This function takes the specifications for a tunable impedance
    % divider cell and sizes it using Cadence design charts.
    % The goal is to meet the minimum specs over all specified output
    % currents while minimizing the device size.

    % NOTE: This cell is designed to be used as an LDO's pass transistor.
    % Assumes that VIN = VDD of PDK for the pass transistor. 

    % Inputs:
    %   vdo [num]: drop-out voltage/minimum vds across pass transistor
    %   io_nom [num]: expected DC output current
    %   io_max [num]: maximum expected output current
    %   Rpo_max [num]: maximum allowed output impedance
    %   Gpo_min [num]: minimum allowed transconductance
    %   VGS_max [num]: maximum allowed VGS
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   possible [bool]: flag that indicates whether input specs are
    %       achievable for this topology
    %   sizing_chart [struct]: sizing chart for the pass transistor
    %       topology [str]: name of hardware topology used to calculate param.
    %       Gpo [num]: device transconductance
    %       Rpo [num]: device output impedance
    %       W [num]: device width
    %       L [num]: device length
    %       Rin1 [num]: input resistance of source port
    %       Rin2 [num]: input resistance of the gate port
    %       Rout [num]: output resistance of the stage
    %       Cin1 [num]: input capacitance of the source port
    %       Cin2 [num]: input capacitance of the gate port
    %       Cout [num]: output capacitance of the stage
    %       VOH [num]: upper output voltage headroom
    %       VOL [num]: lower output voltage headroom
    %       zby [num]: bypass zero (in gate-to-drain path)
    %       VDSAT [num]: simulated drain-source voltage
    %       VGS [num]: gate-source voltage to drive id
    %       io [num]: expected DC output current
   
    % PDK SPECIFICATION:
    if matches(PDK, "3400_180nm")
        Lmin = 180e-9;
        path = "gmID_automation/gmID_charts_180nm_0.4V";
        VDD = 5; VSS = 0; % V
        VTH = 0.5;
    elseif matches(PDK, "FreePDK_45nm_VTG")
        Lmin = 45e-9;
        path = "gmID_automation/gmID_charts_FreePDK_45nm_VTG_0.3V";
        VDD = 1.8; VSS = 0; % V
        VTH = 0.4;
    else
        fprintf(2, "ERROR: Invalid PDK specified! %s is not supported!\n", PDK);
        return
    end

    %% load in design charts
    % NOTE: design charts are currently limited to W = 1u:1u:1m(m) and io =
    % 1m:1m:1(A).
    W_array = 1e-6:1e-6:1e-3;
    io_array = 1e-3:1e-3:1;
    cgs_W_chart = readmatrix(fullfile(path, 'compressed_pmos_cgs_vs_W.csv'));
    cgd_W_chart = readmatrix(fullfile(path, 'compressed_pmos_cgd_vs_W.csv'));
    Gpo_W_chart = readmatrix(fullfile(path, 'compressed_pmos_Gpo_vs_W.csv'));
    Rpo_W_chart = readmatrix(fullfile(path, 'compressed_pmos_Rpo_vs_W.csv'));
    VDSAT_W_chart = readmatrix(fullfile(path, 'compressed_pmos_VDSAT_vs_W.csv'));
    VGS_W_chart = readmatrix(fullfile(path, 'compressed_pmos_VGS_vs_W.csv'));

    %% search for minimum width that meets all specifications
    possible = 0; sizing_chart = struct();

    % find indices that correspond to io_nom and io_max
    [~, closest_index_nom] = min(abs(io_array - io_nom));
    [~, closest_index_max] = min(abs(io_array - io_max));

    % enter loop over W and increment W until for both io_nom and io_max,
    %   1. VDSAT < vdo 
    %   2. VGS < VGS_max
    %   3. Gpo > Gm_min
    %   4. Rpo < Rpo_max
    % exit loop after all conditions are satisfied
    for i = 1:1:length(W_array)
        % check that VDSAT <= vdo
        VDSAT_inom = VDSAT_W_chart(i, closest_index_nom);
        VDSAT_imax = VDSAT_W_chart(i, closest_index_max);
        if (VDSAT_imax > vdo) || (VDSAT_inom > vdo)
            % failed; move to next W
            continue;
        end

        % check that VGS <= VGS_max
        VGS_inom = VGS_W_chart(i, closest_index_nom);
        VGS_imax = VGS_W_chart(i, closest_index_max);
        if (VGS_imax > VGS_max) || (VGS_inom > VGS_max)
            % failed; move to next W
            continue;
        end

        % check that Gpo >= Gpo_min
        Gpo_inom = Gpo_W_chart(i, closest_index_nom);
        Gpo_imax = Gpo_W_chart(i, closest_index_max);
        if (Gpo_imax < Gpo_min) || (Gpo_inom < Gpo_min)
            % failed; move to next W
            continue;
        end

        % check that Rpo <= Rpo_max (last check)
        Rpo_inom = Rpo_W_chart(i, closest_index_nom);
        Rpo_imax = Rpo_W_chart(i, closest_index_max);
        if (Rpo_imax <= Rpo_max) && (Rpo_inom <= Rpo_max)
            % sizing successful
            possible = 1;
            W = W_array(i);
            cgs = cgs_W_chart(i, closest_index_nom);
            cgd = cgd_W_chart(i, closest_index_nom);
        end
    end

    if possible
        % calculate port impedances
        Rin1 = Inf;
        Rin2 = eval_parallel([1/Gpo_inom, Rpo_inom]);
        Rout = Rpo_inom;
    
        % set input and output capacitances
        Cin2 = cgs;
        Cin1 = cgs + cgd; % cgg = cgs + cgd
        Cout = cgd;
    
        % calculate VOH & VOL as a function of VICM
        VOH = VDD - VGS_inom + VTH; % limited by drop-out (?)
        VOL = VSS; % no limit to how low drain voltage can go 
    
        % calculate zby (RHP)
        zby = -Gpo_imax/2/pi/cgd;

        % construct sizing chart
        sizing_chart = struct('topology', "PMOS pass transistor", 'Gpo', Gpo_inom, 'Rpo', Rpo_inom, ...
            'W', W, 'L', Lmin, 'Rin1', Rin1, 'Rin2', Rin2, 'Rout', Rout, 'Cin1', Cin1, 'Cin2', Cin2, 'Cout', Cout, ...
            'VOH', VOH, 'VOL', VOL, 'zby', zby, 'VDSAT', VDSAT_inom, 'VGS', VGS_inom, 'io', io_nom);
    end
end