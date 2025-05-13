%% 3.1.2024 Andrey Li
% This script controls a Simulink file that attempts to develop basic
% soft-cell models. We are trying to model both time domain and frequency
% domain simulation results for basic soft cells. 
% This is currently modeling the voltage gain soft cell.

% This attempt will try to model ac & tran simulations separately to save
% computation time.

%% Conclusion: 
%      

clear; clc;

% initialize simulink parameters
modelname = 'simulink_sims/soft_cell_attempt_v7';
bode_mode = Simulink.Parameter(0);
%   0 = run transient simulation
%   1 = run ac simulation
voltageGain_DCgain = Simulink.Parameter(10);
voltageGain_BW = Simulink.Parameter(1e4 ); % Hz
    % NOTE: BW cannot be set to 0 Hz. Use integrator block instead

%% simulink controls

Fs = 2000; % samples/s

% transient param:
Amp1 = 1; inputfreqHz = 1e3; % input vector
A1 = Simulink.Parameter(Amp1); % amplitude (V)
input_freq = Simulink.Parameter(inputfreqHz); % Hz
period = 1/inputfreqHz; % s
n = 5; % how many periods to simulate over
    % Fs / n should be an integer for accurate results
t_start = 1*period; % start the simulation @
t_stop = n*period; % stop the simulation @


% s param:
s = logspace(1,10,100);


if ~bode_mode.Value % transient simulation

    t = t_start:(t_stop-t_start)/Fs:t_stop;

    % simulation controls
    % open_system(modelname);
    out = sim(modelname, 'StopTime', num2str(t_stop*1.05) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't', 'MaxStep', num2str((t_stop-t_start)/Fs));
    save_system(modelname);
    % close_system(modelname);
    
    % extract final solutions
    % delaying t by a period seems to add an extra zero to the start of outputs
    % vout_ans is complex
    vout_ans = real(out.voltageGain_vout);
    vin_ans = out.voltageGain_vin;
    tout = out.tout;
    
    figure();
    hold on;
    plot(tout, vout_ans, 'Color', 'red');
    plot(tout, vin_ans, 'Color', 'cyan');
    xlim([t_start, t_stop]);
    xlabel('Time (s)'); ylabel('Voltage (V)');
    legend('V_{out}', 'V_{in}');
    % yline(0);
    hold off;
    
else % ac analysis

    t = s; % use the time vector as the s-vector for frequency sweep

    % simulation controls
    % open_system(modelname);
    out = sim(modelname, 'StopTime', num2str(t(end)*1.05) ,'OutputOptions', 'SpecifiedOutputTimes', 'OutputTimes', 't', 'MaxStep', num2str(t(end)-t(end-1)));
    save_system(modelname);
    % close_system(modelname);
    
    % extract final solutions
    % output will be complex
    vout_ans = out.voltageGain_vout;
    vin_ans = out.voltageGain_vin;
    sout = out.tout;
    
    s_log = log10(sout);

    figure();
    subplot(2,1,1);
    plot(s_log, 20.*log10(abs(vout_ans))); 
    xlim([s_log(1) s_log(end)]);
    xlabel('Log Frequency (Hz)');
    ylabel('Magnitude (dB)');
    subplot(2,1,2);
    plot(s_log, rad2deg(angle(vout_ans)));
    xlim([s_log(1) s_log(end)]);
    ylabel('Phase (degrees)');
    xlabel('Log Frequency (Hz)');


end