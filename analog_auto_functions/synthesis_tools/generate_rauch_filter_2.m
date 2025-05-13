function [H, L, soft_cell_array] = generate_rauch_filter_2(fo, G, Q, GBW, type, differential, in_cell, in_num, out_cell, out_num, mymodel)
    % Automatically designs and synthesizes a multiple feedback/Rauch filter
    % given a particular set of parameters. Returns the closed and open
    % loop state-space models, as well as a cell array containing all soft
    % cells used in the model. 

    % NOTE: This version of this function uses integrators,
    % differentiators, and sum blocks to construct a rauch filter. 

    % Inputs:
    %   omega_p: target corner frequency for closed-loop response of filter
    %   G: target filter DC gain at omega_p
    %   Q: target filter quality factor
    %   GBW: target GBW of op-amps used in TT biquad
    %   type: specifies whether this filter is a LPF, BPF, or HPF
    %   differential: pick differential or single-ended
    %   in_cell: input soft cell to feed to this system
    %   in_num: input port number of in_cell
    %   out_cell: output soft cell to feed this system into
    %   out_num: output port number of out_cell
    %   mymodel: pre-existing simulink workspace to build model in

    % Outputs:
    %   H: state-space model of closed-loop system
    %   L: state-space model of open-loop system
    %   soft_cell_array: cell array containing all soft cells used in model

    %% rauch design + synthesis
    % calculate op-amp sizing parameters
    Cload = out_cell.get_Cin(out_num);
    Av_min = G*10;

    % instantiate RC network + integrator or differentiator core
    if matches(type, "LPF")
        % core will drive C5 + Cload = 2*Cload
        if Cload == 0
            C5 = 10e-12;
            Cs_ideal = 5e-12;
        else
            C5 = Cload;
            Cs_ideal = round(0.5*Cload, 12); % round to pF
        end
        k = 2*pi*fo*C5;
        C2 = 4*Q^2*(G + 1)*C5;
        R1 = 1/Q/2/G/k;
        R3 = 1/Q/2/(G + 1)/k;
        R4 = 1/Q/2/k;

        % create integrator block
        core = integVVClass("core", -1/(R3*C5), C5, Av_min, GBW, Cs_ideal, Cload, differential, mymodel);

        % instantiate feedback loop
        sum_loaded = feedback_route_RC_loaded("sum_loaded", "+", R1, 0, R4, 0, Inf, C2, in_cell, in_num, ...
            core, 1, core, 1, {core}, mymodel);
    
    elseif matches(type, "BPF")
        % core will drive C3 (+) C4 + Cload = 2*Cload
        if Cload == 0
            C3 = 10e-12;
            Cs_ideal = 5e-12;
        else
            C3 = 2*Cload;
            Cs_ideal = round(0.5*Cload, 12); % round to pF
        end
        k = 2*pi*fo*C3;
        C4 = C3;
        R1 = 1/G/k;
        R2 = 1/(2*Q - G)/k;
        R5 = 2*Q/k;

        % create differentiator block
        core = diffVVClass("core", -R5*C3, C3, Av_min, GBW, Cs_ideal, Cload, differential, mymodel);

        % instantiate feedback loop
        sum_loaded = feedback_route_RC_loaded("sum_loaded", "+", R1, 0, Inf, C4, R2, 0, in_cell, in_num, ...
            core, 1, core, 1, {core}, mymodel);

    elseif matches(type, "HPF")
        % op-amp will drive C4 (+) (C1 + C3) + Cload = 2*Cload
        if Cload == 0
            C1 = 10e-12;
            Cs_ideal = 5e-12;
        else
            C1 = 1.5*Cload;
            Cs_ideal = round(0.5*Cload, 12); % round to pF
        end
        k = 2*pi*fo*C1;
        C3 = C1;
        C4 = C1/G;
        R2 = 1/Q/k/(2 + 1/G);
        R5 = G*(2 + 1/G)*Q/k;

        % create differentiator block
        core = diffVVClass("core", -R5*C3, C3, Av_min, GBW, Cs_ideal, Cload, differential, mymodel);

        % instantiate feedback loops
        sum_loaded = feedback_route_RC_loaded("sum_loaded", "+", Inf, C1, Inf, C4, R2, 0, in_cell, in_num, ...
            core, 1, core, 1, {core}, mymodel);

    else
        error('ERROR: Must specify Rauch filter type as "LPF", "BPF", or "HPF"!\n');
    end

    if differential
        core.set_VOCM(core.VDD/2);
    end

    % complete tf routing
    soft_cell_array = {sum_loaded, core};
    [H, L] = connect_route_with_openloop(soft_cell_array, sum_loaded, 1, core, 1, sum_loaded.tf.OutputName);

    % [Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
    % H_tf = tf(Hb, Ha);
    % [Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
    % L_tf = tf(Lb, La);
end
