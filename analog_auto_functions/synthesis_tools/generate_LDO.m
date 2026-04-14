function [H, L, soft_cell_array] = generate_LDO(vin, vo, vr, ALNR_max, Rout_max, tr_LG, io_max, ifb, ESR, RL, mymodel)
    % Automatically designs and synthesizes an analog LDO
    % given a particular set of parameters. Returns the closed and open
    % loop state-space models, as well as a cell array containing all soft
    % cells used in the model.

    % Inputs:
    %   vin: DC input voltage / VDD
    %   vo: desired DC output voltage
    %   vr: reference voltage
    %   ALNR_max: maximum vout/vin in linear units
    %       *Inversely proportional to line regulation
    %   Rout_max: maximum vout/iout in linear units
    %       *Inversely proportional to load regulation
    %   tr_LG: desired LDO loop response/recovery time
    %   io_max: maximum expected DC output current draw
    %   ifb: expected iQ loss through resistive divider network
    %   ESR: expected ESR value for Co output capacitor
    %   RL: expected resistive load
    %   mymodel: simulink path to add soft cells to
    
    % specify: CL, io_nom, io_max, vin, vr, vo, ESR, ALNR_max,
    % Rout_max, tr_LG, ifb

    % Outputs:
    %   H: state-space model of closed-loop system
    %   L: state-space model of open-loop system
    %   soft_cell_array: cell array containing all SoftCellClass obj used in model

    %% LDO design + synthesis
    % calculate LDO sizing parameters
    ALG0_min = 1/ALNR_max - 1;
    Rpo_max = (1 + ALGO_min)*Rout_max;
    GLG_min = ALG0_min/Rpo_max;
    f0dB_LG = 2.3/2/pi/tr_LG;
    Co = GLG_min/2/pi/f0dB_LG;
    vdo = vin - vo;
    Mv_min = ALG0_min/beta_Av;
    Mv_GBW_min = Mv_min*3*f0dB_LG; 
    Mv_fnd_min = 3*f0dB_LG;
    io_nom = vo/RL;
    Gpo_min = 1/Rpo_max;
    
    %% create system
    % create soft cells

    % iteratively size Mv & Sp, which rely on each other
    Sp = RpvClass("Sp", vdo, io_nom, io_max, Rpo_max, Gpo_min, 0.5, mymodel);
    Mv = MvClass("Mv", Mv_min, Mv_GBW_min, Mv_fnd_min, Sp.Cin(1), mymodel);
    if isfield(Mv.chart, "VOL_minus_VICM")
        VGS_max = vin - (Mv.VOL_minus_VICM + vref);
    else
        VGS_max = vin - Mv.VOL;
    end
    Sp = RpvClass("Sp", vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, mymodel);
    Mv = MvClass("Mv", Mv_min, Mv_GBW_min, Mv_fnd_min, Sp.Cin(1), mymodel);

    beta = PassiveAvClass("beta", vr/vo, vr, ifb, 0, Mv.Cin(1), 0, mymodel);
    Co = integCoClass("Co", Co, ESR, mymodel);
    
    % route LDO blocks
    series_route(vref, 1, Mv, 2, mymodel);
    series_route(Mv, 1, Sp, 1, mymodel);
    series_route(vin, 1, Sp, 2, mymodel);
    series_route(Sp, 1, Co, 1, mymodel); 
    series_route(Co, 1, beta, 1, mymodel);
    series_route(beta, 1, Mv, 1, mymodel);
    
    % complete tf routing
    [H, L] = connect_route_with_openloop({beta, Co, Mv, Sp}, Sp, 2, Co, 1, Mv.tf.OutputName);
end
