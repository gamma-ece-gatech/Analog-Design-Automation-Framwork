%% 3.3.2024 Andrey Li
% This script controls a Simulink file that models all basic soft cells. 
% Transient and AC simulations are implemented separately.
% Input must be manually specified inside of Simulink for now.
% TO DO: 
%   1. Custom input vector bug.
%   2. Create custom function to initalize each soft cell programmatically?
%   3. Real/complex time domain vs. s-domain mismatch.

clear; clc;

%% initialize simulink parameters

modelname = 'simulink_sims/all_soft_cells_v0';

param_bode_mode = Simulink.Parameter(1);
%   0 = run transient simulation
%   1 = run ac simulation

% voltage gain soft cell:
param_Av_gain = Simulink.Parameter(10);
param_Av_BW = Simulink.Parameter(1e5); % Hz    % NOTE: BW cannot be set to 0 Hz. Use integrator block instead

% transconductance soft cell:
param_Gm_gain = Simulink.Parameter(100);
param_Gm_BW = Simulink.Parameter(1e6); % Hz

% transconductance soft cell:
param_Rm_gain = Simulink.Parameter(10);
param_Rm_BW = Simulink.Parameter(1e5); % Hz

% integrator soft cell:
param_K = Simulink.Parameter(100);

% differentiator soft cell:
param_C = Simulink.Parameter(1/2/pi);


%% simulink test bench controls

Fs = 2000; % samples/s

% transient param:
Amp1 = 1; inputfreqHz = 1000; % input vector
A1 = Simulink.Parameter(Amp1); % amplitude (V)
input_freq = Simulink.Parameter(inputfreqHz); % Hz
period = 1/inputfreqHz; % s
n = 5; % how many periods to simulate over
    % Fs / n should be an integer for accurate results
t_start = 1*period; % start the simulation @
t_stop = n*period; % stop the simulation @

% s param:
s = logspace(1,9,100);

if ~param_bode_mode.Value
    %% transient simulation
    t = t_start:(t_stop-t_start)/Fs:t_stop;

    % simulation controls
    % open_system(modelname);
    out = sim(modelname, 'StopTime', num2str(t_stop*1.05) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't', 'MaxStep', num2str((t_stop-t_start)/Fs));
    save_system(modelname);
    % close_system(modelname);
    
    % extract final solutions
    % out_ans is complex
    out_ans = real(out.output_sig);
    in_ans = out.input_sig;
    tout = out.tout;
    
    figure();
    hold on;
    plot(tout, out_ans, 'Color', 'red');
    plot(tout, in_ans, 'Color', 'cyan');
    xlim([t_start, t_stop]);
    xlabel('Time (s)'); ylabel('Signal');
    legend('Signal_{out}', 'Signal_{in}');
    % yline(0);
    hold off;
    
else
    %% AC simulation
    t = s; % use the time vector as the s-vector for frequency sweep

    % simulation controls
    % open_system(modelname);
    out = sim(modelname, 'StopTime', num2str(t(end)*1.05) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't', 'MaxStep', num2str(t(end)-t(end-1)));
    save_system(modelname);
    % close_system(modelname);
    
    % extract final solutions
    % output will be complex
    out_ans = out.output_sig;
    sout = out.tout;
    
    s_log = log10(sout);

    figure();
    subplot(2,1,1);
    plot(s_log, 20.*log10(abs(out_ans))); 
    xlim([s_log(1) s_log(end)]);
    xlabel('Log Frequency (Hz)');
    ylabel('Magnitude (dB)');
    subplot(2,1,2);
    plot(s_log, rad2deg(angle(out_ans)));
    xlim([s_log(1) s_log(end)]);
    ylabel('Phase (degrees)');
    xlabel('Log Frequency (Hz)');

end