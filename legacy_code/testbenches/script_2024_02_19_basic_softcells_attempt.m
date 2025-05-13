%% 2.19.2024 Andrey Li
% This script controls a Simulink file that attempts to develop basic
% soft-cell models. We are trying to model both time domain and frequency
% domain simulation results for basic soft cells. 
% This is currently modeling the voltage gain soft cell.

%% to do:
%       Separate time & frequency domain results.
%       Produce bode plots.
%       Make sure the bode plot is correct (i.e., expected -3dB response).

%% Problems: 2/20/2024
%       Simulink has problems reading my custom input vectors
%       Test with Simulink sine block first - able to read phase shift etc.
%       Make my custom transfer function block that works if BW = 0 -->
%       integrator

clear;

% initialize simulink parameters
modelname = 'simulink_sims/soft_cell_attempt_v2';
voltageGain_DCgain = Simulink.Parameter(1);
voltageGain_BW = Simulink.Parameter(1e4); % Hz

%% transient simulation test
% specify input vector and time vector and get time-domain output vector

Fs = 1000; % samples/s
input_freq1 = 1e4; % Hz
t_duration = 2/input_freq1; % s
t = 0:(t_duration/Fs):t_duration;
input_phase1 = 0; % radians
A1 = 1; % amplitude
input_vin = real(A1.*exp(1i.*2.*pi.*input_freq1.*t + input_phase1));
% note: comparing input_vin and out.input_vin suggests that simulink
% discards the first array value

% simulation controls
open_system(modelname);
% simulation controls
% sim(modelname,'StartTime','0','StopTime',num2str(t_duration),'FixedStep',num2str((t_duration)));
    % control start, stop, and step time
out = sim(modelname, 'StopTime', num2str(t_duration) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', string(mat2str(t)) );
    % specifies output times
save_system(modelname);
% close_system(modelname);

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