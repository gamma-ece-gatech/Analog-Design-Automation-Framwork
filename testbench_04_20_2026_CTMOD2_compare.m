%% 4/05/2026
% modeling CT-MOD2 with new soft cell arrangement

% clear; clc; fclose('all');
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
M = 2^QTZ_b - 1;

%% create loop
array = [0 1];
xlabel_name = "Using Non-ideal Loop Filter (No Deriv.)";
internal_plot = 1;
sndr_log = 0;
mode = 0;

fn = 5000;
f = linspace(0, 2*Fs, fn);
fx = linspace(0, 0.5, N/2);
sim_num = length(array);
tran_arr = zeros(N, sim_num);
spectrum_arr = zeros(N/2, sim_num);
SNDR_arr = zeros(1, sim_num);
for c = 1:1:sim_num
    mode = array(c);
    % sine1.set_amplitude(amplitude/Rsum);

    %% create system
    if mode
        mymodel = '..\Aman_delta_sigma_models\Second_Order_modified_loopfilter';
        dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
        open_system(mymodel); 
    else
        mymodel = '..\Aman_delta_sigma_models\Second_Order_modified';
        dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
        open_system(mymodel); 
    end

    %% simulate response
    SQNR_max = 10*log10(15*(M^2)*OSR^5/2/pi^4);
    
    % SIMULATE TRANSIENT
    % set_param(mymodel, ZeroCrossAlgorithm = "Adaptive");
    simout = sim(mymodel, 'StartTime', '0', 'StopTime', num2str(Tstop), 'FixedStep', num2str(1/Fs), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
    tout = simout.tout;
    ut = simout.ut_sink.Data;
    % vn = zeros(size(ut));
    vn = simout.vn_sink.Data;
    % vn_sinks = zeros(length(ut), M);
    % for j = 1:1:M
    %     vn_sink = sprintf("vn_sink%d", j);
    %     vn = vn + get(simout, vn_sink);
    %     vn_sinks(:, j) = get(simout, vn_sink);
    % end
    % vn = vn.*FSR./2./M;
    yt = simout.yt_sink.Data;
    tran_arr(:, c) = vn;
    
    if internal_plot
        % PLOT TRANSIENT I/O
        figure()
        hold on;
        plot(tout, ut);
        plot(tout, vn);
        legend("Input u(t)", "DAC Out v(t)");
        xlabel('Time (s)');
        ylabel('Signal');
        xlim([10/Fin 11/Fin]);
        title('DSM Transient Response');
        hold off;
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

    % % close simulink model
    % close_system(mymodel, 0);
end

% plot loop results
legendCell = cell(1, sim_num);
for d = 1:1:sim_num
    legendCell{d} = sprintf("n=%s", num2spectre(array(d)));
end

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