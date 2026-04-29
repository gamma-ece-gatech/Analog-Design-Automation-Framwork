%% 4/20/2026
% extracting NTF of CT-MOD1 with impulse response

clear; clc; fclose('all');
cd 'C:\Users\sandr\Dropbox\brick\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');
% add delta-sigma model path
addpath('..\Aman_delta_sigma_models');

% only show custom warnings
warning('off', 'all');
warning('on', 'SoftCells:general');

%% parameters
% testbench parameters
Fs = 100e6;
amplitude = 0.7;
QTZ_b = 1;

N = 2^16; % number of samples
Mn = 17;
Tstop = (N - 1)/Fs;
Fin = Fs*Mn/N;
OSR = 32; % for the output LPF
near_bins = 5;
t = 0:1/Fs:Tstop;
k1 = 1.5; k2 = 1; % from textbook

% soft cell model parameters
VCM = 0.9; 
FSR = 2*VCM;
M = 2^QTZ_b - 1;

% integrators
% NOTE: for CS miller integrator, because Rin is small, Cc must be huge to
% establish low BW --> prefer 2-stage op-amp
k_factor = 1; % reduce integrator K's by this factor to avoid huge caps
Av_integ = 100;
fnd_integ = Fs;
GBW_min = Fs/10;
Cs = 500e-15;
guess_Cin = 30e-15;
C2 = 1/k2/Fs/Av_integ/k_factor;

% comparator
comp_tp = 1/Fs/2;
comp_offset = 0.01;
output_CL = 1e-12;

% sum1
Rsum = 100;

% sum2
sumBW = 2*pi*Fs; % = 1/(RC)
R1 = 1/sumBW/C2;
C1 = k1*C2; % k1 = C1/C2

%% create loop
array = 1; %[0.1, 0.2, 0.5, 0.7, 0.9];
xlabel_name = "Differentiator Mode?"; %"Ideal/Non-ideal";
internal_plot = 1;
sndr_log = 0;
mode = 1;
differentiator_mode = 1;

fn = 5000;
f = linspace(0, 2*Fs, fn);
fx = linspace(0, 0.5, N/2);
sim_num = length(array);
NTFz_c2d_arr = zpk(zeros(1, 1, sim_num));
NTFz_iir_arr = zpk(zeros(1, 1, sim_num));
STFf_c2d_arr = zeros(fn, sim_num);
STFf_iir_arr = zeros(fn, sim_num);
tran_arr = zeros(N, sim_num);
fit_arr = zeros(1, sim_num);
for c = 1:1:sim_num
    differentiator_mode = array(c);

    %% create system
    if mode
        mymodel = "dsm_model";
        dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
        try
            open_system(new_system(mymodel)); % create new simulink file programmatically
        catch
            close_system(mymodel, 0);
            open_system(new_system(mymodel));
        end

        % create soft cells
        sine1 = ImpulseSource("sine1", Fs, N, VCM, "current", 1, mymodel);
        ut_sink = IVSink("ut_sink", "current", Inf, 0, 1, mymodel);
        yt_sink = IVSink("yt_sink", "voltage", Inf, 0, 1, mymodel);
        vt_sink = IVSink("vt_sink", "current", Inf, 0, 1, mymodel);
        sum_sink = IVSink("sum_sink", "current", Inf, 0, 1, mymodel);
        sum1 = CurrentSumClass("sum1", Rsum, 0, 1, mymodel);
        if differentiator_mode
            integ1 = integIVoClass("integ1", -Fs*k_factor, -Av_integ, GBW_min, Cs, guess_Cin, 1, mymodel);
            integ2 = integIVzClass("integ2", k2*Fs*k_factor, Av_integ, fnd_integ, guess_Cin, 1, mymodel);
            sum2 = RCnetSumFBClass("sum2", {"+", "+"}, [R1, Inf], [0, C1], Inf, 0, 1, mymodel); 
        else
            integ1 = integIVzClass("integ1", -Fs*k_factor, -Av_integ, fnd_integ, guess_Cin, 1, mymodel);
            gm2 = GmClass("gm2", k1/Rsum, 20, 0, guess_Cin, mymodel);
            integ2 = integIVoClass("integ2", k2*Fs*k_factor, Av_integ, GBW_min, Cs, guess_Cin, 1, mymodel);
            sum2 = CurrentSumClass("sum2", Rsum, Rsum, 1, mymodel);
            integ2.input_type = "voltage";
            integ2.output_type = "current";
            sum2.output_type = "voltage";
        end
    
        % soft cell routing
        series_route(sine1, 1, ut_sink, 1, mymodel);
        series_route(sine1, 1, sum1, 1, mymodel);
        series_route(sum1, 1, integ1, 1, mymodel);
        if differentiator_mode
            series_route(integ1, 1, sum2, 1, mymodel);
            series_route(integ1, 1, sum2, 2, mymodel);
            series_route(sum2, 1, integ2, 1, mymodel);
            series_route(integ1, 1, yt_sink, 1, mymodel);
        else
            series_route(integ1, 1, gm2, 1, mymodel);
            series_route(integ1, 1, integ2, 1, mymodel);
            series_route(gm2, 1, sum2, 1, mymodel);
            series_route(integ2, 1, sum2, 2, mymodel);
            series_route(sum2, 1, yt_sink, 1, mymodel);
        end
        series_route(sum1, 1, sum_sink, 1, mymodel); 
    
        % create QTZ
        rdac = RdacClass("rdac", QTZ_b, FSR, Rsum, 1, mymodel);
        series_route(rdac, 1, sum1, 2, mymodel);
        series_route(rdac, 1, vt_sink, 1, mymodel);
        [vref, comp, vn_sink] = generate_nbit_flash(QTZ_b, VCM, Fs, comp_tp, comp_offset, output_CL + rdac.Cout, mymodel);
        for i = 1:1:M
            if differentiator_mode
                series_route(integ2, 1, comp{i}, 1, mymodel);
            else
                series_route(sum2, 1, comp{i}, 1, mymodel);
            end
            series_route(comp{i}, 1, rdac, i, mymodel);
        end

        % complete tf routing
        if differentiator_mode
            % integ1.set_BW(integ1.BW*mult);
            sum1.set_Ai(sum1.Ai(1)/Rsum, 1); % since input is now an impulse
            connect_route([{sum1, integ1, integ2, sum2, rdac}, comp], sum1, 1, comp{1}, 1);
            Ls = -1.*sum1.tf.Numerator{1}*integ1.tf*integ2.tf*(tf(sum2.tf.Numerator{1}, sum2.tf.Denominator{1}) + tf(sum2.tf.Numerator{2}, sum2.tf.Denominator{2}));
        
            % disconnect loop
            for i = 1:1:M
                delete_line(mymodel, integ2.unique_name + "/1", comp{i}.unique_name + "/1");
            end
        else
            integ2.set_Av(integ2.Av/integ2.Rin);
            sum2.set_Ai(sum2.Ai(1)*eval_parallel([gm2.inherent_Rout, 2*Rsum]), 1);
            sum2.set_Ai(1, 2); % arm2 already accounted for by integ2
            sum1.set_Ai(sum1.Ai(1)/Rsum, 1); % since input is now an impulse
            connect_route([{sum1, integ1, integ2, gm2, sum2, rdac}, comp], sum1, 1, comp{1}, 1);
            Ls = -1.*sum1.tf.Numerator{1}*integ1.tf*(integ2.tf*tf(sum2.tf.Numerator{1}, sum2.tf.Denominator{1}) + gm2.tf*tf(sum2.tf.Numerator{2}, sum2.tf.Denominator{2}));
            
            % disconnect loop
            for i = 1:1:M
                delete_line(mymodel, sum2.unique_name + "/1", comp{i}.unique_name + "/1");
            end
        end
    else
        if differentiator_mode
            mymodel = "..\Aman_delta_sigma_models\Second_Order_modified_diff";
        else
            mymodel = "..\Aman_delta_sigma_models\Second_Order_modified";
        end
        open_system(mymodel);
    end
    
    %% simulate response

    % SIMULATE TRANSIENT
    % set_param(mymodel, ZeroCrossAlgorithm = "Adaptive");
    % simout = sim(mymodel, 'StartTime', '0', 'StopTime', num2str(Tstop), 'FixedStep', num2str(1/Fs));
    simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
    tout = simout.tout;
    if mode
        ut = simout.ut_sink;
        yt = -1.*simout.yt_sink;
    else
        ut = simout.ut_sink.Data;
        yt = -1.*simout.yt_sink.Data;
    end
    tran_arr(:, c) = yt;
    
    % get NTF from loop filter L(s)
    if ~mode
        if differentiator_mode
            Ls = tf(Fs, [1 0])*tf(Fs, [1 0])*(tf(k2) + tf([k1/Fs 0], 1));
        else
            Ls = tf(Fs, [1 0])*(tf(k1) + tf(k2*Fs, [1 0]));
        end
    end
    L1z = c2d(Ls, 1/Fs, 'zoh');
    NTFz = feedback(1, L1z);
    NTFz_c2d_arr(:, :, c) = NTFz;

    % get NTF assuming IIR
    data = iddata(yt, ut, 1/Fs);
    sys = arx(data, [2 2 1]);
    if internal_plot
        figure()
        compare(data, sys)
    end
    [~, fit, ~] = compare(data, sys);
    fit_arr(c) = fit;
    Lzr = zpk(sys);
    NTFz_id = feedback(1, Lzr);
    NTFz_iir_arr(:, :, c) = NTFz_id;
    
    if internal_plot
        figure()
        ntfz = bodeplot(NTFz_id, NTFz); % stops around Fs/2
        setoptions(ntfz, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
        legend("h[n]", "L(s)")
        grid on
        title("NTF(z)");

        figure()
        ntfz = bodeplot(Lzr, L1z); % stops around Fs/2
        setoptions(ntfz, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
        legend("h[n]", "L(s)")
        grid on
        title("L1(z)");
    end
    
    % calculate STFs
    NTFf = freqz(NTFz.Numerator{1}, NTFz.Denominator{1}, f, Fs);
    Lf = freqs(Ls.Numerator{1}, Ls.Denominator{1}, 2.*pi.*f);
    STFf = Lf.*NTFf;
    STFf_c2d_arr(:, c) = STFf;

    [b_id, a_id] = tfdata(NTFz_id, 'v');
    NTFf_id = freqz(b_id, a_id, f, Fs);
    STFf_id = Lf.*NTFf_id;
    STFf_iir_arr(:, c) = STFf_id;
    
    if internal_plot
        figure()
        hold on
        plot(f./Fs, 20*log10(abs(Lf)))
        plot(f./Fs, 20*log10(abs(NTFf)))
        plot(f./Fs, 20*log10(abs(STFf)), 'linewidth', 2);
        hold off
        legend("L(f)", "NTF(f)", "STF(f)")
        title("STF(f) (Loop filter c2d Method)");
        xlabel('Normalized Frequency (f/fs)')
        ylabel('Magnitude (dB)')

        figure()
        hold on
        plot(f./Fs, 20*log10(abs(Lf)))
        plot(f./Fs, 20*log10(abs(NTFf_id)))
        plot(f./Fs, 20*log10(abs(STFf_id)), 'linewidth', 2);
        hold off
        legend("L(f)", "NTF(f)", "STF(f)")
        title("STF(f) (Impulse Response IIR Method)");
        xlabel('Normalized Frequency (f/fs)')
        ylabel('Magnitude (dB)')

        figure()
        hold on
        plot(f./Fs, 20*log10(abs(STFf_id)));
        plot(f./Fs, 20*log10(abs(STFf)));
        hold off
        legend("h[n]", "L(s)")
        xlabel('Normalized Frequency (f/fs)')
        title("STF(f) (Method Comparison)");
        ylabel('Magnitude (dB)')
    end

    % % close simulink model
    % close_system(mymodel, 0);
end

if sim_num > 1
    figure()
    hold on
    grid on
    legendCell = cell(1, sim_num);
    for d = 1:1:sim_num
        ntfz = bodeplot(NTFz_c2d_arr(:, :, d)); % stops around Fs/2
        setoptions(ntfz, 'FreqUnits', 'Hz');
        legendCell{d} = sprintf("n=%s", num2spectre(array(d)));
    end
    hold off
    legend(legendCell);
    title(sprintf("L(s) NTF(z) vs. %s", xlabel_name));
    
    figure()
    hold on
    grid on
    for d = 1:1:sim_num
        ntfz = bodeplot(NTFz_iir_arr(:, :, d)); % stops around Fs/2
        setoptions(ntfz, 'FreqUnits', 'Hz');
    end
    hold off
    legend(legendCell);
    title(sprintf("h[n] NTF(z) vs. %s", xlabel_name));
    
    figure()
    hold on
    hold on
    title(sprintf('Impulse Response vs. %s', xlabel_name));
    scatter(tout, tran_arr, 'filled');
    scatter(tout, ut, 'filled');
    legend([legendCell, 'Impulse']);
    hold off
    xlabel('Time (s)');
    ylabel('h[n]')
    hold off
    
    figure()
    title(sprintf("L(s) STF(f) vs. %s", xlabel_name));
    hold on
    plot(f./Fs, 20*log10(abs(STFf_c2d_arr)));
    legend(legendCell);
    xlabel('Normalized Frequency (f/fs)')
    ylabel('|STF(f)| (dB)')
    hold off
    
    figure()
    title(sprintf("h[n] STF(f) vs. %s", xlabel_name));
    hold on
    plot(f./Fs, 20*log10(abs(STFf_iir_arr)));
    legend(legendCell);
    xlabel('Normalized Frequency (f/fs)')
    ylabel('|STF(f)| (dB)')
    hold off

    figure()
    hold on
    title("Arx Fit")
    c = linspace(1,10,length(array));
    scatter(array, fit_arr, 40, c, 'filled');
    xlabel(xlabel_name);
    ylabel("Fit Goodness (%)");
    grid on
    hold off
end