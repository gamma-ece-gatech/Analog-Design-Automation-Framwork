function [tpp, tpm] = tp_calculator_full(ID2, FSR, pBW, pnd, CL)   
    % This function physical input parameters and
    % and predicts the rising and falling propagation delays.
    adj = 1;

    % calculate slewing delay
    SR = ID2/CL;
    tp_SR = FSR/SR;

    % calculate linear delay (with worst-case k = 1)
    m = pnd/pBW;
    tp_lin = 1/pBW/sqrt(m);

    % set edge slew rates with adjustment
    tpp = tp_lin*adj; tpm = max(tp_SR, tp_lin)*adj;
end