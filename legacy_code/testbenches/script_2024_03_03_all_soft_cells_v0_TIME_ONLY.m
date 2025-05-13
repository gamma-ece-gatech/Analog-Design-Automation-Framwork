%% 3.3.2024 Andrey Li
% This script controls a Simulink file that models all basic soft cells. 
% Transient response implemented in Simulink; AC response calculated.
% Input must be manually specified inside of Simulink for now.
% ** Uses external function 'phdiffmeasure'

% Notes: 
% Really takes a long time! And less robust because the calculation
% requires some information about the output. 

clc; clear;

%% initialize simulink parameters

modelname = 'simulink_sims/all_soft_cells_v0_TIME_ONLY';

bode_mode = 0;
%   0 = run transient simulation
%   1 = run ac simulation

% voltage gain soft cell:
param_Av_gain = Simulink.Parameter(10);
param_Av_BW = Simulink.Parameter(1e5); % Hz    % NOTE: BW cannot be set to 0 Hz. Use integrator block instead

% transconductance soft cell:
param_Gm_gain = Simulink.Parameter(10);
param_Gm_BW = Simulink.Parameter(1e5); % Hz

% transconductance soft cell:
param_Rm_gain = Simulink.Parameter(10);
param_Rm_BW = Simulink.Parameter(1e5); % Hz

% integrator soft cell:
K = 10;

% differentiator soft cell:
C = 10;

%% simulink test bench controls

Fs = 2000; % samples/s
n = 5; % how many periods to simulate over
    % Fs / n should be an integer for accurate results

% transient param:
Amp1 = 1; inputfreqHz = 1e5; % input vector
A1 = Simulink.Parameter(Amp1); % amplitude (V)
input_freq = Simulink.Parameter(inputfreqHz); % Hz
period = 1/inputfreqHz; % s
t_start = 2*period; % start the simulation @
t_stop = n*period; % stop the simulation @

% s param:
s = logspace(0,8,20);
bodeH = zeros(1,length(s));
phaseH = zeros(1,length(s));

if ~bode_mode
    %% transient simulation
    t = t_start:(t_stop-t_start)/Fs:t_stop;

    % simulation controls
    % open_system(modelname);
    out = sim(modelname, 'StopTime', num2str(t_stop*1.05) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't', 'MaxStep', num2str((t_stop-t_start)/Fs));
    save_system(modelname);
    % close_system(modelname);
    
    % extract final solutions
    out_ans = out.output_sig;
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
    for i = 1:1:length(s)
    
        % input vector
        Amp1 = 1; A1 = Simulink.Parameter(Amp1); % amplitude (V)
        inputfreqHz = s(i);
        input_freq = Simulink.Parameter(inputfreqHz); % Hz
        
        period = 1/inputfreqHz; % s
        t_start = 0*period; % start the simulation @
        t_stop = n*period; % stop the simulation @
        t = t_start:(t_stop-t_start)/Fs:t_stop;
            % delay by 1 period for steady-state approximation
        
        % simulation controls
        % open_system(modelname);
        out = sim(modelname, 'StopTime', num2str(t_stop*1.05) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't', 'MaxStep', num2str((t_stop-t_start)/Fs));
        save_system(modelname);
        % close_system(modelname);
        
        % extract final solutions
        % delaying t by a period seems to add an extra zero to the start of outputs
        out_ans = out.output_sig;
        in_ans = out.input_sig;
        tout = out.tout;
        
        % calculate |Vout/Vin|
        out_last_period = out_ans((length(out_ans) - floor(Fs/n)):length(out_ans));
        bodeH(i) = rms(out_last_period, 'all')*sqrt(2);
        
        % calculate Vout phase shift from Vin using DFT
        phaseH(i) = rad2deg(phdiffmeasure(in_ans, out_ans, Fs, 'dft'));
    
    end
    
    s_log = log10(s);
    bodeHdB = 20*log10(bodeH);
    
    figure();
    subplot(2,1,1);
    plot(s_log, bodeHdB); 
    xlim([s_log(1) s_log(end)]);
    xlabel('Log Frequency (Hz)');
    ylabel('Magnitude');
    subplot(2,1,2);
    plot(s_log, phaseH);
    xlim([s_log(1) s_log(end)]);
    ylabel('Phase (degrees)');
    xlabel('Log Frequency (Hz)');

end


