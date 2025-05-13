%% 2.21.2024 Andrey Li
% This script controls a Simulink file that attempts to develop basic
% soft-cell models. We are trying to model both time domain and frequency
% domain simulation results for basic soft cells. 
% This is currently modeling the voltage gain soft cell.

%% February To-Do:
%%       Separate time & frequency domain results.
%%       Produce bode plots.
%%       Make sure the bode plot is correct (i.e., expected -3dB response).
%       Model all basic soft cells.
%       Test soft cells in a system.

% For these LTI systems, the output should be a scaled and phase-shifted
% version of the input. To produce the bode plot, I need to find the
% steady-state magnitude and phase shift of the output signal. 
%       Furthermore, this computation should be somewhat efficient. 

%% Problems: Custom input incorrectness
%       Simulink has problems reading my custom input vectors
%       Seems to evaluate them pointwise? 
%       In the future, will I have to break inputs into Simulink blocks? 
%       Anyway.... don't focus on this problem for now.
%% Problems: Phase shift
%       Calculation doesn't seem that good; it's like 5 degrees off @ BW
%       Doesn't settle to 90 degrees
%       Won't work if vout is too small
%% Problems: How to integrate this intuitively into a model?

clear;

% initialize simulink parameters
modelname = 'simulink_sims/soft_cell_attempt_v4';
voltageGain_DCgain = Simulink.Parameter(10);
voltageGain_BW = Simulink.Parameter(1e4); % Hz
    % NOTE: BW cannot be set to 0 Hz. Use integrator block instead

%% transient simulation test
% specify input vector and time vector and get time-domain output vector

% input vector
Amp1 = 1; A1 = Simulink.Parameter(Amp1); % amplitude (V)
inputfreqHz = 1e6; input_freq = Simulink.Parameter(inputfreqHz); % Hz

Fs = 2000; % samples/s
t_duration = 2/inputfreqHz; % s
t_start = 10*t_duration; % start the simulation @
t_stop = 11*t_duration; % stop the simulation @
t = t_start:(t_duration/Fs):t_stop;
    % delay by 1 period for steady-state approximation

% simulation controls
% open_system(modelname);
out = sim(modelname, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', string(mat2str(t)));
save_system(modelname);
% close_system(modelname);

% extract final solutions
% delaying t by a period seems to add an extra zero to the start of outputs
vout_ans = out.voltageGain_vout(2:end);
vin_ans = out.voltageGain_vin(2:end);

figure();
hold on;
plot(t, vout_ans, 'Color', 'red');
plot(t, vin_ans, 'Color', 'cyan');
xlim([t_start, t_stop]);
xlabel('Time (s)'); ylabel('Voltage (V)');
legend('V_{out}', 'V_{in}');
yline(0);
hold off;

fprintf("\n|Vout| = %0.3f\n", rms(vout_ans, 'all')*sqrt(2));

% find first zero crossing of input
% ivin = find(vin_ans(1:end-1).*vin_ans(2:end)<0); % index of zero crossings
% mvin = (vin_ans(ivin+1)-vin_ans(ivin))./(t(ivin+1)-t(ivin)); % slope
% t0vin = -vin_ans(ivin)./mvin+t(ivin);               % t coordinates of zero crossings linear interpolated
% tzero_vin = t0vin(1,2); % first zero crossing of the output

% find 2nd zero crossing of output
ivout = find(vout_ans(1:end-1).*vout_ans(2:end)<0); % index of zero crossings
mvout = (vout_ans(ivout+1)-vout_ans(ivout))./(t(ivout+1)-t(ivout)); % slope
t0vout = -vout_ans(ivout)./mvout+t(ivout); % t coordinates of zero crossings linear interpolated
tzero_vout = t0vout(1,2); % first zero crossing of the output
phase_shift = -2*pi*inputfreqHz*(tzero_vout - t_start)*180/pi; % degrees
fprintf("Phase shift = %0.3f\n", phase_shift + 180);
