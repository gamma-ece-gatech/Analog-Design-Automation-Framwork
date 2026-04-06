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

%% initialize testbench
% mymodel = '..\Aman_delta_sigma_models\Second_Order_modified';
mymodel = "dsm_model";
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
% open_system(mymodel); % open existing ideal CT-MOD2 model
try
    open_system(new_system(mymodel)); % create new simulink file programmatically
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

%% parameters
% testbench parameters
Fs = 100e6;
amplitude = 0.8;
FSR = 2;

N = 2^16; % number of samples
M = 37;
Tstop = N/Fs;
Fin = Fs*M/N;
OSR = 128; % for the output LPF
B = 1;
near_bins = 8;
t = 0:1/Fs:Tstop;
k1 = 1.5; k2 = 1; % from textbook

% soft cell model parameters
% integrators
k_factor = 1; % reduce integrator K's by this factor to avoid huge caps
Av_integ = 100;
fnd_integ = 3*Fs;
GBW_min = Fs;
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

%% create system
% create soft cells
sine1 = SineSource("sine1", Fin, 0, amplitude, 0.9, "current", 1, mymodel);
vdc = SineSource("vdc", Fin, 0, 0, 0.9, "voltage", 1, mymodel);
ut_sink = IVSink("ut_sink", "current", Inf, 0, 1, mymodel);
yt_sink = IVSink("yt_sink", "voltage", Inf, 0, 1, mymodel);
vn_sink = IVSink("vn_sink", "voltage", Inf, output_CL, 1, mymodel);
integ1 = integIVoClass("integ1", -Fs*k_factor, -Av_integ, GBW_min, Cs, guess_Cin, 1, mymodel);
integ2 = integIVzClass("integ2", k2*Fs*k_factor, Av_integ, fnd_integ, guess_Cin, 1, mymodel);
sum1 = CurrentSumClass("sum1", Rsum, 0, 1, mymodel);
sum2 = RCnetSumFBClass("sum2", {"+", "+"}, [R1, Inf], [0, C1], Inf, 0, 1, mymodel);
adc = ClkCompClass("adc", comp_tp, comp_offset, output_CL, 1, mymodel);
rdac = RdacClass("rdac", 1, Rsum, 1, mymodel);

% add clock
adc.set_Fs(Fs)

% soft cell routing
series_route(sine1, 1, ut_sink, 1, mymodel);
series_route(sine1, 1, sum1, 1, mymodel);
series_route(sum1, 1, integ1, 1, mymodel);
series_route(integ1, 1, sum2, 1, mymodel);
series_route(integ1, 1, sum2, 2, mymodel);
series_route(sum2, 1, integ2, 1, mymodel);
series_route(integ2, 1, adc, 1, mymodel);
series_route(integ2, 1, yt_sink, 1, mymodel);
series_route(vdc, 1, adc, 2, mymodel);
series_route(adc, 1, vn_sink, 1, mymodel);
series_route(adc, 1, rdac, 1, mymodel);
series_route(rdac, 1, sum1, 2, mymodel);

%% parameter loop
tp0 = adc.tp;
iter = 1; iterations = 1:1:iter;
SNDR = zeros(1, iter);
SQNR_max = 10*log10(15*B^2*OSR^5/2/pi^4);
STF = cell(1, iter);
NTF = cell(1, iter);
PM = zeros(1, iter);
LGBW = zeros(1, iter);
for i = iterations
    % adc.set_tp(tp0*i*0.1);
    adc.set_tp(tp0);

    % SIMULATE AC RESPONSE
    % complete tf routing
    H = connect_route({sum1, integ1, sum2, integ2, adc, rdac}, sum1, 1, adc, 1);
    [Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
    H_tf = tf(Hb, Ha);
   
    % SIMULATE TRANSIENT
    % set_param(mymodel, ZeroCrossAlgorithm = "Adaptive");
    simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
    tout = simout.tout;
    ut = simout.ut_sink - ut_sink.VICM;
    vn = simout.vn_sink;
    
    % figure()
    % hold on;
    % plot(tout, ut);
    % plot(tout, vn);
    % legend("Input u(t)", "Output v[n]");
    % xlabel('Time (s)');
    % ylabel('Signal');
    % xlim([10/Fin 11/Fin]);
    % title('DSM Transient Response');
    % hold off;
    
    % extract FFT
    mag = abs(fft(hodie(N).*vn(1:N)));
    % mag_in = abs(fft(hodie(N).*ut(1:N)));
    
    % power calculations
    NFin = M; % input tone
    NFB = ceil(N/(OSR*2)); % signal bandwidth
    mag_eff = mag(1:NFB);
    SigP = sum(mag_eff(NFin-near_bins:NFin+near_bins).^2); % get near_bins bins around input tone too
    TotP = sum(mag_eff(1:NFB).^2);
    NP = TotP - SigP;
    
    SNDR = 10*log10(SigP/NP);
    SNDR(i) = SNDR;
    % ENOB = (SNDR-1.76)/6.02;
    % Pnoise = 10*log10(NP);
    
    % plot FFT
    fx = linspace(0, 0.5, N/2);
    norm_out = 10*log(mag(1:N/2)) - 10*log(max(mag_eff));
    % norm_in = 10*log(mag_in(1:N/2)) - 10*log(max(mag_eff));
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
   
    % %% close simulink model
    % close_system(mymodel, 0);
end

return
% plot cumulative results
figure()
title("Sweep Results")
subplot(2, 1, 1)
plot(iterations.*tp0, PM);
ylabel("Phase Margin (deg)");
subplot(2, 1, 2)
plot(iterations.*tp0, SNDR);
ylabel("SNDR (dB)")
xlabel("Comparator Delay (s)")