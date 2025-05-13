%% 2.25.2024 Andrey Li
% This script controls a Simulink file that attempts to develop basic
% soft-cell models. We are trying to model both time domain and frequency
% domain simulation results for basic soft cells. 
% This is currently modeling the voltage gain soft cell.

% This attempt will try to model ac & tran simulations separately to save
% computation time.

%% Problems: Custom input incorrectness
%       Simulink has problems reading my custom input vectors
%       Seems to evaluate them pointwise? 
%       In the future, will I have to break inputs into Simulink blocks? 
%       Anyway.... don't focus on this problem for now.

%% Problem: vin_ans & vout_ans length mismatch with t vector.

%% Problems: current bode plot approach not cascadable?
%   find a way to feed output ---> input
%   problematic modular approach if the initial input MUST be in
%   time-domain ---> when do we do the conversion? can't do the conversion
%   every cell?
%   also output is difficult to handle

%% Conclusion: 
%      

clear; clc;

% initialize simulink parameters
modelname = 'simulink_sims/soft_cell_attempt_v5';
bode_mode = Simulink.Parameter(0);
%   0 = run transient simulation
%   1 = run ac simulation
voltageGain_DCgain = Simulink.Parameter(10);
voltageGain_BW = Simulink.Parameter(1e4); % Hz
    % NOTE: BW cannot be set to 0 Hz. Use integrator block instead

%% simulink controls

% transient param:
Amp1 = 1; inputfreqHz = 1e2;

% s param:
s = logspace(1,8,10);
bodeH = zeros(1,length(s));
phaseH = zeros(1,length(s));

Fs = 2000; % samples/s
n = 4; % how many periods to simulate over
% Fs / n should be an integer for accurate results

if ~bode_mode.Value % transient simulation

    % input vector
    A1 = Simulink.Parameter(Amp1); % amplitude (V)
    input_freq = Simulink.Parameter(inputfreqHz); % Hz
    
    period = 1/inputfreqHz; % s
    t_start = 0*period; % start the simulation @
    t_stop = n*period; % stop the simulation @
    t = t_start:(t_stop-t_start)/Fs:t_stop;
        % delay by 1 period for steady-state approximation
    
    % simulation controls
    % open_system(modelname);
    out = sim(modelname, 'StopTime', num2str(t_stop*1.1) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', string(mat2str(t)));
    save_system(modelname);
    % close_system(modelname);
    
    % extract final solutions
    % delaying t by a period seems to add an extra zero to the start of outputs
    vout_ans = squeeze(out.voltageGain_vout(1,:,1:end-1));
    vin_ans = out.voltageGain_vin(1:end-1);
    
    figure();
    hold on;
    plot(t, vout_ans, 'Color', 'red');
    plot(t, vin_ans, 'Color', 'cyan');
    xlim([t_start, t_stop]);
    xlabel('Time (s)'); ylabel('Voltage (V)');
    legend('V_{out}', 'V_{in}');
    % yline(0);
    hold off;
    
    % % calculate |Vout/Vin|
    % vout_last_period = vout_ans((length(vout_ans) - floor(Fs/n)):length(vout_ans));
    % bodeH(i) = rms(vout_last_period, 'all')*sqrt(2);
    % 
    % % calculate Vout phase shift from Vin using DFT
    % phaseH(i) = rad2deg(phdiffmeasure(vin_ans, vout_ans, Fs, 'dft'));
    
else % ac analysis

    % input vector
    A1 = Simulink.Parameter(Amp1); % amplitude (V)
    input_freq = Simulink.Parameter(inputfreqHz); % Hz
    
    period = 1/inputfreqHz; % s
    t_start = 0*period; % start the simulation @
    t_stop = n*period; % stop the simulation @
    t = t_start:(t_stop-t_start)/Fs:t_stop;
        % delay by 1 period for steady-state approximation

    % simulation controls
    % open_system(modelname);
    out = sim(modelname, 'StopTime', num2str(t_stop*1.1) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', string(mat2str(t)));
    save_system(modelname);
    % close_system(modelname);
    
    % extract final solutions
    % delaying t by a period seems to add an extra zero to the start of outputs
    vout_ans = squeeze(out.voltageGain_vout(2:end-1,:,1:end-1));
    vin_ans = out.voltageGain_vin(1:end-1);
    
    % s_log = log10(s);
    % bodeHdB = 20*log10(bodeH);
    % 
    % figure();
    % subplot(2,1,1);
    % plot(s_log, bodeHdB); 
    % xlim([s_log(1) s_log(end)]);
    % xlabel('Log Frequency (Hz)');
    % ylabel('Magnitude');
    % subplot(2,1,2);
    % plot(s_log, phaseH);
    % xlim([s_log(1) s_log(end)]);
    % ylabel('Phase (degrees)');


end