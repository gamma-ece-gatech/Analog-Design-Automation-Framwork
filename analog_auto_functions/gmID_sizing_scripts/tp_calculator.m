function [tpp, tpm] = tp_calculator(chart, CL)   
    % This function takes the sizing chart from evaluate_comp_two_stage_5T_CS
    % and predicts the rising and falling propagation delays.
    adj = 2;

    % calculate slewing delay
    SR = chart.ID2/CL;
    tp_SR = (chart.VOH - chart.VOL)/SR;

    % calculate linear delay (with worst-case k = 1)
    pBW = 1/chart.Rout/(chart.Cout + CL);
    pnd = 1/chart.Rs/chart.Cs;
    m = pnd/pBW;
    tp_lin = 1/pBW/sqrt(m);

    % set edge slew rates with adjustment
    tpp = tp_lin*adj; tpm = max(tp_SR, tp_lin)*adj;
end