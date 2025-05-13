%% 2.15.2024 Andrey Li
% This script controls a Simulink file that attempts to develop basic
% soft-cell models. We are trying to model both time domain and frequency
% domain simulation results for basic soft cells. 
% This is currently modeling the voltage gain soft cell.

%% to do:
%       Separate time & frequency domain results.
%       Produce bode plots.
%       Make sure the bode plot is correct (i.e., expected -3dB response).

clear;

% initialize simulink parameters
modelname = 'simulink_sims/soft_cell_attempt_v2';
voltageGain_DCgain = Simulink.Parameter(10);
voltageGain_BW = Simulink.Parameter(1e4); % Hz
bode_mode = 0; % set the simulation mode
    % bode_mode = 0 for transient simulation
    % bode_mode = 1 for AC simulation

%% transient simulation test
% specify input vector and time vector and get time-domain output vector

if bode_mode == 0

% initialize simulation parameters, t_in, and v_in

Fs = 1000; % samples/s
t_duration = 1e-2; % s
t = 0:(t_duration/Fs):t_duration;
input_freq1 = 1e4; % Hz
input_freq2 = 1e4; % Hz
input_phase1 = 0; % radians
input_phase2 = 0; % radians
A1 = 1; A2 = 0; % amplitude
input_vin = real(A1.*exp(1i.*2.*pi.*input_freq1.*t + input_phase1)) + real(A2.*exp(1i.*2.*pi.*input_freq2.*t + input_phase2));
% note: comparing input_vin and out.input_vin suggests that simulink
% discards the first array value

% simulation controls
% sim(modelname,'StartTime','0','StopTime',num2str(t_duration),'FixedStep',num2str((t_duration/Fs)));
    % control start, stop, and step time
open_system(modelname);
out = sim(modelname);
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

%% AC simulation test
% fixed input and time vector while sweeping frequency for freq. response
% recieve bode plots for amplitude and phase

elseif bode_mode == 1

% initialize sweep parameters

p = 1; n = 1; % logarithmic sweep of n points up to 10^p Hz
Fs = 1000; % samples/s sampling frequency of each simulink sim

% initalize frequency and result vectors
input_freq = logspace(1,p,n).*(10); % logarithmic sweep of n points up to 10^p Hz
abs_H = zeros(1,n); % abs(Vout/Vin)
phase_H = zeros(1,n); % phase difference between Vout and Vin in degrees

for i = 1:1:n
    s = input_freq(i);
    fprintf('%d\n', s);
    t_duration = 1/input_freq(end); % max period in Hz
    t = 0:(t_duration/Fs):t_duration;
    
    % input sinusoid with A = 1, 0 phase shift, and variable frequency
    input_vin = real(exp(1i.*2.*pi.*s.*t)); 
    
    % simulation controls
    sim(modelname,'StartTime','0','StopTime',num2str(1/s),'FixedStep',num2str((1/Fs*s)));
        % run over 1 period
    open_system(modelname);
    out = sim(modelname);
    save_system(modelname);
    % close_system(modelname);
    
    % extract final solutions
    vout_ans = tail(out.voltageGain_vout,1);

    % extract amplitude with RMS calculation
    abs_H(i) = rms(vout_ans);

    % problem: simulink doesn't read this as a different frequency because
    % of the fact we don't control sim time in simulink. find way to
    % resolve this.    
end


else 
    fprintf('Invalid simulation mode!\n');
end