%% 2.14.2024 Andrey Li
% This script controls a Simulink file that attempts to develop basic
% soft-cell models.

clear;

% initialize simulink parameters
modelname = 'soft_cell_attempt_v1';
voltageGain_DCgain = Simulink.Parameter(10);
voltageGain_BW = Simulink.Parameter(1e4); % rad/s

Fs = 1000; % samples/s
t_duration = 10e-4; % s
t = 0:(t_duration/Fs):t_duration;
input_freq = 1e4; % Hz
input_phase = 0; % rad
input_vin = real(exp(1i.*2.*pi.*input_freq.*t + input_phase));
% note: comparing input_vin and out.input_vin suggests that simulink
% discards the first array value

% open, run, and save simulink simulation
open_system(modelname);
out = sim(modelname);
save_system(modelname);

% extract final solutions
vout_ans = tail(out.voltageGain_vout,1);

figure();
xlabel('Time (s)');
ylabel('Amplitude (V)');
hold on;
% subplot(1,2,1)
plot(t(2:end), input_vin(2:end));
% subplot(1,2,2)
plot(t(2:end), vout_ans);
legend("V_{in}", "V_{out}");
hold off;


%% 2/14: bode plot progress 
% we've successfully modeled the time-domain response, but what about
% the Bode plots for phase and magnitude now? Sweep frequency?
% Simulink doesn't inherently model the frequency response --> may be best
% just to calculate it in MATLAB using DSP techniques.

% instead of input sinusoidal wave through7uju Sine block, send input directly
% from MATLAB using a complex exponential! so now we know the input phase
% amplitude and frequency exactly. how to extract from vout?
% ==> just take FFT of Vin and Vout in MATLAB I think to get spectrum
% ==> to get bode plot, make Vin a sum of s?
% ==> at the end of the day, time domain model should be more important.
% but the ability to easily extract bode plot will be important too
% ==> make separate function file for bode plot?

% figure();
% H_abs = abs(fft(vout_ans)./fft(input_vin(2:end)));
% x_fft = linspace(-Fs/2,Fs/2,Fs); % Hz
% plot(x_fft, H_abs);
% xlabel('Frequency (Hz)');

% This doesn't work --> the DFT is different than the bode plot.
%% conclusion: time domain response works well, but now the bode response doesn't
% maybe we can evaluate for 1 period, find peak of Vin / Vout, and compare
% peak heights and time of peak to find phase and magnitude response
% but what if we have multiple fin? not a concern because bode plot will be
% a special run mode that only sweeps over 1 period

%% time domain run mode: any Vin and t_duration desired
%% frequency domain run mode: fixed Vin and t_duration, frequency sweep allowed to specify
% having issues with units ---> fix after getting bode response to work


