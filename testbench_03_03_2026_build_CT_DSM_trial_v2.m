%% 3/1/2026
% 2nd order CIFF DSM trial run

clear; clc; fclose('all');
cd 'C:\Users\sandr\Dropbox\brick\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'dsm_model';
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
try
    open_system(new_system(mymodel)); % create new simulink file programmatically
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

%% simulation parameters
Fs = 1e9;
amplitude = 0.8;
OSR = 11.5;
bit = 4;
Ts = 1/Fs;
k = Fs;
N = 2^bit;
Fin = (Fs*13)/N;
Tstop = Ts*N*1.1;
GBW_min = Fs;
C_ideal = 200e-15;
Cs_ideal = 100e-15;
guess_load = 50e-15;
CL = 500e-15;
Rweight = 1000;

%% create system
% create soft cells
sine1 = SineSource("sine1", Fin, 0, amplitude, 0.9, "voltage", 0, mymodel);
vclk = PulseSource("vclk", Fs, 0, 1.8, 0.5, 10e-12, 0, "voltage", 0, mymodel);
xin = IVSink("xin", "voltage", Inf, 0, 0, mymodel);
integ1 = integVVClass("integ1", k, C_ideal, 1, GBW_min, Cs_ideal, guess_load, 0, mymodel);
vdc = SineSource("vdc", Fin, 0, 0, integ1.VOCM, "voltage", 0, mymodel);
QTZ = ClkCompClass("QTZ", Ts, 1.8/N, CL, mymodel);
yout = IVSink("yout", "voltage", Inf, CL, 0, mymodel);

% soft cell routing
series_route(sine1, 1, xin, 1, mymodel);
series_route(vdc, 1, QTZ, 2, mymodel);
series_route(integ1, 1, QTZ, 1, mymodel);
series_route(QTZ, 1, yout, 1, mymodel);
QTZ.input_type = "current"; QTZ.tf = QTZ.tf * tf(Rweight); % SUB IN RmClass!

% add clock (turn into subroutine later? that accounts for parasitics?) 
vclk.dst_blocks{1}.block = QTZ;
vclk.dst_blocks{1}.port = "ENABLE";
vclk.tf.OutputName = "vCLK";
add_line(mymodel, "vclk/out1(t)", "QTZ/Enable");

sum2 = feedback_route_voltage("sum2", "-", 1, 1, C_ideal, sine1, 1, QTZ, 1, integ1, 1, QTZ, 1, {integ1, QTZ}, mymodel);
sum2.VOCM = 0.9;

% complete tf routing
[H, L] = connect_route_with_openloop({integ1, QTZ, sum2}, QTZ, 1, QTZ, 1, QTZ.tf.OutputName);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

%% bode plot of frequency response
figure()
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h, 'FreqUnits', 'Hz');

figure()
l = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
setoptions(l, 'FreqUnits', 'Hz');

% get phase margin
[~, PM, ~, omega_pm] = margin(L_tf);
fprintf('Phase margin is %0.1f degrees at frequency %sHz.\n', 180 + PM, num2spectre(omega_pm/2/pi));

%% simulate model
simout = sim(mymodel, 'StopTime', num2str(Tstop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
xin = simout.xin;
yout = simout.yout;

% plot transient response
try % if there is a probe, plot that as well
    probe = simout.probe;
    figure()
    subplot(2,1,1);
    hold on;
    plot(xin);
    plot(yout);
    legend("X(t)", "Y(t)")
    xlabel('Time (s)');
    ylabel('Voltage (V)');
    xlim([0 1/Fin]);
    title('DSM Transient Response');
    hold off;
    subplot(2,1,2);
    plot(probe);
    xlabel('Time (s)');
    ylabel('Voltage (V)');
    xlim([0 1/Fin]);
    title('Probe Transient Response');
catch
    figure()
    hold on;
    plot(xin);
    plot(yout);
    legend("X(t)", "Y(t)")
    xlabel('Time (s)');
    ylabel('Voltage (V)');
    xlim([0 1/Fin]);
    title('DSM Transient Response');
    hold off;
end

% extract FFT
yout_data = yout.data;
mag = abs(fft(hodie(N).*yout_data(1:N)));
% mag = abs(fft(yout_data(1:N)));
mag = mag(1:N);

% power calculations
NFin = ceil(N/(Fs/Fin));
NFB = ceil(N/(OSR*2));
mag_eff = mag(1:NFB);
SigP = sum(mag_eff(NFin-10:NFin+10).^2);
TotP = sum(mag_eff(1:NFB).^2);
NP = TotP - SigP;

SNDR = 10*log10(SigP/NP);
ENOB = (SNDR-1.76)/6.02;
Pnoise = 10*log10(NP);

% plot FFT
figure()
hold on;
grid on;
semilogx(linspace(0,0.5,N/2),10*log(mag(1:N/2))-10*log(max(mag_eff)), 'LineWidth', 2);
xline((NFin-10:NFin+10)/N, 'r');
xline(NFB/N,'k' ,'LineWidth', 2);
xlabel('Frequency [f/fs]');
ylabel('Spectrum [dBFs]');

s = sprintf('Fin=%4.7fMHz',Fin/1e6);
text(2*1e-1,-55,s);
s = sprintf('SNDR=%4.7fdB',SNDR);
text(2*1e-1,-65,s);
s = sprintf('Pnoise=%4.7fdB',Pnoise);
text(2*1e-1,-75,s);
s = sprintf('ENOB=%4.7f',ENOB);
text(2*1e-1,-85,s);

title('Delta Sigma Modulator FFT');
hold off;

% %% close simulink model
% close_system(mymodel, 0);