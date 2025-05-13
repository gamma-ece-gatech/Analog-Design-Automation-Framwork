function [H, L, soft_cell_array] = generate_TT_biquad(omega_p, G, Q, GBW, type, in_cell, in_num, out_cell, out_num, mymodel)
    % Automatically designs and synthesizes a Tow-Thomas biquad filter
    % given a particular set of parameters. Returns the closed and open
    % loop state-space models, as well as a cell array containing all soft
    % cells used in the model. 

    % Inputs:
    %   omega_p: target corner frequency for closed-loop response of filter
    %   G: target filter DC gain at omega_p
    %   Q: target filter quality factor
    %   GBW: target GBW of op-amps used in TT biquad
    %   type: specifies whether this filter is a LPF, BPF, or HPF
    %   in_cell: input soft cell to feed to this system
    %   in_num: input port number of in_cell
    %   out_cell: output soft cell to feed this system into
    %   out_num: output port number of out_cell
    %   mymodel: pre-existing simulink workspace to build model in

    % Outputs:
    %   H: state-space model of closed-loop system
    %   L: state-space model of open-loop system
    %   soft_cell_array: cell array containing all soft cells used in model

    %% biquad design
    % calculate RC's
    ideal_R = 50e3; % arbitrary specifications
    R1 = ideal_R;
    R4 = R1;
    R2 = ideal_R/Q;
    C1 = 1/R2/(2*pi*omega_p);
    
    % round RC's to resonable sig figs
    R2 = round(R2, -2);
    R3 = R2;
    C1 = round(C1*0.95, 12); % round to pF
    C2 = C1;

    % calculate op-amp sizing parameters
    Av_min = G*10;
    Cs_ideal = round(0.25*C1, 12); % round to pF

    %% soft cell synthesis
    % create soft cells
    if matches(type, "LPF")
        Av1 = AvClass("Av1", Av_min, GBW, Cs_ideal, C1, mymodel);
        Av2 = AvClass("Av2", Av_min, GBW, Cs_ideal, C2 + out_cell.get_Cin(out_num), mymodel);
    elseif matches(type, "BPF") || matches(type, "HPF")
        Av1 = AvClass("Av1", Av_min, GBW, Cs_ideal, C1 + out_cell.get_Cin(out_num), mymodel);
        Av2 = AvClass("Av2", Av_min, GBW, Cs_ideal, C2, mymodel);
    else
        error('ERROR: Must specify Tow-Thomas filter type as "LPF", "BPF", or "HPF"!\n');
    end

    % model CMFB of op-amps
    VOCM = Av.VDD/2;
    Av1.set_VOCM(VOCM);
    Av2.set_VOCM(VOCM);
    
    % create RC feedback network
    if matches(type, "HPF")
        % calculate input capacitor for HPF configuration
        Cx = G*C1;

        sum1 = feedback_route_RC("sum1", "-", Inf, Cx, R1, C1, in_cell, in_num, Av1, 1, Av1, 1, {Av1}, mymodel);
    else
        sum1 = feedback_route_RC("sum1", "-", R4, 0, R1, C1, in_cell, in_num, Av1, 1, Av1, 1, {Av1}, mymodel);
    end
    sum2 = feedback_route_RC("sum2", "-", R2, 0, Inf, C2, Av1, 1, Av2, 1, Av2, 1, {Av2}, mymodel);
    feedback_route_RC_add_arm(sum1, "-", R3, 0, Av2, 1, {Av1, sum2, Av2});
    
    % complete tf routing
    soft_cell_array = {sum1, sum2, Av1, Av2};
    if matches(type, "LPF")
        [H, L] = connect_route_with_openloop(soft_cell_array, sum1, 1, Av2, 1, Av2.tf.OutputName);
    else
        [H, L] = connect_route_with_openloop(soft_cell_array, sum1, 1, Av1, 1, Av2.tf.OutputName);
    end
end
