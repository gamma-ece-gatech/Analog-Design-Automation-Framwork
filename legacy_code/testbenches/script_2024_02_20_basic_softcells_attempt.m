%% 2.20.2024 Andrey Li
% This script controls a Simulink file that attempts to develop basic
% soft-cell models. We are trying to model both time domain and frequency
% domain simulation results for basic soft cells. 
% This is currently modeling the voltage gain soft cell.

%% February To-Do:
%       Successful transient simulation of arbitrary sinusoidal input +
%           step response. 
%       Separate time & frequency domain results.
%       Produce bode plots.
%       Make sure the bode plot is correct (i.e., expected -3dB response).
%       Model all basic soft cells.
%       Test soft cells in a system.

%% Problems: 2/20/2024
%       Simulink has problems reading my custom input vectors
%       Seems to evaluate them pointwise? 
%       In the future, will I have to break inputs into Simulink blocks? 
%       Anyway.... don't focus on this problem for now.

% clear;

% initialize simulink parameters
modelname = 'simulink_sims/soft_cell_attempt_v3';
voltageGain_DCgain = Simulink.Parameter(10);
voltageGain_BW = Simulink.Parameter(1e4); % Hz
    % NOTE: BW cannot be set to 0 Hz. Use integrator block instead
Amp1 = 1; A1 = Simulink.Parameter(Amp1); % amplitude (V)
inputfreqHz = 1e4; input_freq = Simulink.Parameter(inputfreqHz); % Hz

%% transient simulation test
% specify input vector and time vector and get time-domain output vector

Fs = 1000; % samples/s
t_duration = 2/inputfreqHz; % s
t = 0:(t_duration/Fs):t_duration;

% custom vin
custom_vin = imag(Amp1.*exp(1i.*2.*pi.*inputfreqHz.*t));
    % shown to match the simulink Sine block vector exactly

% simulation controls
open_system(modelname);
out = sim(modelname, 'StopTime', num2str(t_duration) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', string(mat2str(t)));
save_system(modelname);
% close_system(modelname);

% extract final solutions
% vout_ans = tail(out.voltageGain_vout, 1); % last row for converged sol
vout_ans = out.voltageGain_vout;
%vin_ans = out.voltageGain_vin;

figure();
hold on;
plot(t, temp, 'Color', 'red');
plot(t(2:end), vout_ans, 'Color', 'yellow');
%plot(t, vin_ans, 'Color', 'cyan');
plot(t, custom_vin, 'Color', 'green');
xlim([t(1), t(end)]);
xlabel('Time (s)'); ylabel('Voltage (V)');
% legend('V_{out1}', 'V_{out2}', 'V_{in}');
hold off;