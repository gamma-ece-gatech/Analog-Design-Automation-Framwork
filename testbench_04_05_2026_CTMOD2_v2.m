%% 4/05/2026
% modeling CT-MOD2 with new soft cell arrangement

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
QTZ_b = 2;

N = 2^12; % number of samples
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
GBW_min = Fs/100;
fnd_integ = 3*GBW_min;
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
array = [0 1]; % [0.1 0.2 0.5 0.7 0.9];
xlabel_name = "Differentiator Mode"; %"Input Amplitude (V)";
internal_plot = 0;
sndr_log = 0;
differentiator_mode = 0;

fn = 5000;
f = linspace(0, 2*Fs, fn);
fx = linspace(0, 0.5, N/2);
sim_num = length(array);
NTFz_arr = zpk(zeros(1, 1, sim_num));
NTFf_arr = zeros(fn, sim_num);
STFf_arr = zeros(fn, sim_num);
tran_arr = zeros(N, sim_num);
spectrum_arr = zeros(N/2, sim_num);
SNDR_arr = zeros(1, sim_num);
SQNR_max = 10*log10(15*(M^2)*OSR^5/2/pi^4);
for c = 1:1:sim_num
    differentiator_mode = array(c);
    % sine1.set_amplitude(amplitude/Rsum);

    %% create system
    mymodel = "dsm_model";
    dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
    try
        open_system(new_system(mymodel)); % create new simulink file programmatically
    catch
        close_system(mymodel, 0);
        open_system(new_system(mymodel));
    end

    %% create system
    % create soft cells
    sine1 = SineSource("sine1", Fin, 0, amplitude/Rsum, VCM, "current", 1, mymodel);
    ut_sink = IVSink("ut_sink", "current", Inf, 0, 1, mymodel);
    yt_sink = IVSink("yt_sink", "voltage", Inf, 0, 1, mymodel);
    vt_sink = IVSink("vt_sink", "current", Inf, 0, 1, mymodel);
    sum_sink = IVSink("sum_sink", "current", Inf, 0, 1, mymodel);
    sum1 = CurrentSumClass("sum1", Rsum, 0, 1, mymodel);
    if differentiator_mode
        integ1 = integIVoClass("integ1", -Fs*k_factor, -Av_integ, GBW_min, Cs, guess_Cin, 1, mymodel);
        integ2 = integIVzClass("integ2", k2*Fs*k_factor, Av_integ, fnd_integ, guess_Cin, 1, mymodel);
        sum2 = RCnetSumFBClass("sum2", {"+", "+"}, [R1, Inf], [0, C1], Inf, 0, "current", 1, mymodel); 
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
    series_route(sum1, 1, integ1, 1, mymodel); return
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

    if flag
        integ1.ignore_fnd;
        integ2.ignore_fnd;
    end
    % complete tf routing
    if differentiator_mode
        % integ1.set_BW(integ1.BW*mult);
        connect_route([{sum1, integ1, integ2, sum2, rdac}, comp], sum1, 1, comp{1}, 1);
        Ls = sum1.tf.Numerator{1}*integ1.tf*integ2.tf*(tf(sum2.tf.Numerator{1}, sum2.tf.Denominator{1}) + tf(sum2.tf.Numerator{2}, sum2.tf.Denominator{2}))/Rsum;
    else
        integ2.set_Av(integ2.Av/integ2.Rin);
        sum2.set_Ai(sum2.Ai(1)*eval_parallel([gm2.inherent_Rout, 2*Rsum]), 1);
        sum2.set_Ai(1, 2); % arm2 already accounted for by integ2
        connect_route([{sum1, integ1, integ2, gm2, sum2, rdac}, comp], sum1, 1, comp{1}, 1);
        Ls = sum1.tf.Numerator{1}*integ1.tf*(integ2.tf*tf(sum2.tf.Numerator{1}, sum2.tf.Denominator{1}) + gm2.tf*tf(sum2.tf.Numerator{2}, sum2.tf.Denominator{1}))/Rsum;
    end

    %% simulate response

    % SIMULATE AC RESPONSE
    % calculate NTF: use the loop filter voltage gain
    % vin --> 1/Rsum --> iin --> sum1 --> ifw --> L(s) --> vout
    L1z = c2d(Ls, 1/Fs, 'zoh');
    NTFz = 1/(1 + L1z);
    NTFz_arr(:, :, c) = NTFz;
    
    if internal_plot
        figure()
        ntfz = bodeplot(NTFz); % stops around Fs/2
        setoptions(ntfz, 'FreqUnits', 'Hz');
        grid on
        title("NTF(z)");
    end
    
    % calculate STF
    NTFf = freqz(NTFz.Numerator{1}, NTFz.Denominator{1}, f, Fs);
    Lf = freqs(Ls.Numerator{1}, Ls.Denominator{1}, 2.*pi.*f);
    STFf = Lf.*NTFf;
    NTFf_arr(:, c) = NTFf;
    STFf_arr(:, c) = STFf;
    
    if internal_plot
        figure()
        hold on
        plot(f./Fs, 20*log10(abs(STFf)), 'linewidth', 2);
        plot(f./Fs, 20*log10(abs(NTFf)))
        plot(f./Fs, 20*log10(abs(Lf)))
        hold off
        legend("STF(f)", "NTF(f)", "L(f)")
        title("STF(f)");
        xlabel('Normalized Frequency (f/fs)')
        ylabel('Magnitude (dB)')
    end
    
    % SIMULATE TRANSIENT
    % set_param(mymodel, ZeroCrossAlgorithm = "Adaptive");
    simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
    tout = simout.tout;
    ut = simout.ut_sink.*Rsum;
    vn = zeros(size(ut));
    vn_sinks = zeros(length(ut), M);
    for j = 1:1:M
        vn_sink = sprintf("vn_sink%d", j);
        vn = vn + get(simout, vn_sink);
        vn_sinks(:, j) = get(simout, vn_sink);
    end
    vn = vn.*FSR./2./rdac.N;
    vt = simout.vt_sink.*Rsum;
    yt = simout.yt_sink;
    sumt = simout.sum_sink.*Rsum/2;
    tran_arr(:, c) = vn;
    
    if internal_plot
        % PLOT TRANSIENT I/O
        figure()
        hold on;
        plot(tout, ut);
        plot(tout, vn);
        plot(tout, vt);
        legend("Input u(t)", "Output v[n]", "DAC Out v(t)");
        xlabel('Time (s)');
        ylabel('Signal');
        xlim([10/Fin 11/Fin]);
        title('DSM Transient Response');
        hold off;
        
        % FURTHER DEBUGGING
        figure()
        title('DSM Transient Response');
        subplot(2, 1, 1)
        plot(tout, yt);
        legend("y(t)");
        xlabel('Time (s)');
        ylabel('Signal');
        xlim([10/Fin 11/Fin]);
        subplot(2, 1, 2)
        hold on;
        plot(tout, ut);
        plot(tout, vt);
        plot(tout, sumt);
        legend("Input u(t)", "DAC Out v(t)", "Error Signal e(t)");
        xlabel('Time (s)');
        ylabel('Signal');
        xlim([10/Fin 11/Fin]);
        hold off;

        figure()
        title('All Dout');
        legendM = cell(1, M);
        for p = 1:1:M
            subplot(M, 1, p);
            plot(tout, vn_sinks(:, p));
            xlabel('Time (s)');
            ylabel(sprintf('Dout%d', p));
            xlim([10/Fin 15/Fin]);
            legendM{p} = sprintf('Dout%d', p);
        end

        figure()
        title('All Dout');
        hold on
        plot(tout, vn_sinks);
        plot(tout, ut);
        xlabel('Time (s)');
        ylabel('Signal');
        legend([legendM, 'u(t)']);
        xlim([10/Fin 11/Fin]);
        hold off
    end
    
    % extract FFT
    mag = abs(fft(hodie(N).*vn(1:N)));
    % mag_in = abs(fft(hodie(N).*ut(1:N)));
    
    % power calculations
    NFin = Mn; % input tone
    NFB = ceil(N/(OSR*2)); % signal bandwidth
    mag_eff = mag(1:NFB);
    SigP = sum(mag_eff(NFin-near_bins:NFin+near_bins).^2); % get near_bins bins around input tone too
    TotP = sum(mag_eff(1:NFB).^2);
    NP = TotP - SigP;
    
    SNDR = 10*log10(SigP/NP);
    SNDR_arr(c) = SNDR;
    % ENOB = (SNDR-1.76)/6.02;
    % Pnoise = 10*log10(NP);

    % plot FFT
    norm_out = 10*log(mag(1:N/2)) - 10*log(max(mag_eff));
    spectrum_arr(:, c) = norm_out;
    if internal_plot
        figure()
        semilogx(fx, norm_out, 'LineWidth', 2);
        hold on % must be placed after semilogx
        grid on
        xline(((NFin-near_bins:NFin+near_bins)/N), ':r'); % input tone
        xline((NFB/N), 'k' ,'LineWidth', 2); % signal bandwidth
        xlabel('Frequency [(f/fs)]');
        xlim([fx(1) fx(end)])
        ylabel('Spectrum [dBFs]');
        title('DSM FFT');
        hold off
        fprintf("SNDR = %0.3f dB\tSQNR_max = %0.3f dB\n", SNDR, SQNR_max);
    end

    %% close simulink model
    % close_system(mymodel, 0);
end

% plot loop results
figure()
hold on
grid on
legendCell = cell(1, sim_num);
for d = 1:1:sim_num
    ntfz = bodeplot(NTFz_arr(:, :, d)); % stops around Fs/2
    setoptions(ntfz, 'FreqUnits', 'Hz');
    legendCell{d} = sprintf("n=%s", num2spectre(array(d)));
end
hold off
legend(legendCell);
title(sprintf("NTF(z) vs. %s", xlabel_name));

figure()
title(sprintf("STF(f) vs. %s", xlabel_name));
hold on
plot(f./Fs, 20*log10(abs(STFf_arr)));
legend(legendCell);
xlabel('Normalized Frequency (f/fs)')
ylabel('|STF(f)| (dB)')
hold off

figure()
title(sprintf("DSM Transient Response vs. %s", xlabel_name));
hold on;
plot(tout, ut);
plot(tout, tran_arr);
legend(["Input u(t)", legendCell]);
xlabel('Time (s)');
ylabel('Signal');
xlim([10/Fin 11/Fin]);
hold off;

figure()
semilogx(fx, spectrum_arr);
hold on
grid on
xline((NFB/N), 'k' ,'LineWidth', 2); % signal bandwidth
legend([legendCell, "Bandwidth"]);
xlim([fx(1) fx(end)]);
% ylim([-150 50]);
xlabel('Frequency [(f/fs)]');
ylabel('Spectrum [dBFs]');
title(sprintf('DSM FFT vs. %s', xlabel_name));
hold off

figure()
hold on
c = linspace(1,10,length(array));
if sndr_log
    scatter(log10(array), SNDR_arr, 40, c, 'filled');
    xlabel(sprintf("Log %s", xlabel_name));
else
    scatter(array, SNDR_arr, 40, c, 'filled');
    xlabel(sprintf("%s", xlabel_name));
end
yline(SQNR_max, 'LineWidth', 2);
hold off
grid on
legend("SNDR", "SQNR_{max}")
title(sprintf("SNDR vs %s", xlabel_name));
ylabel('SNDR (dB)')

% figure()
% hold on;
% plot(tout, vn_mod1);
% plot(tout, vn_mod2);
% legend("CT-MOD1", "CT-MOD2");
% xlabel('Time (s)');
% ylabel('Signal');
% xlim([10/Fin 11/Fin]);
% title('v[n]');
% hold off;
% 
% figure()
% ntfz = bodeplot(NTFz_mod1, NTFz_mod2); % stops around Fs/2
% setoptions(ntfz, 'FreqUnits', 'Hz');
% grid on
% title("NTF(z)");
% legend("CT-MOD1", "CT-MOD2");