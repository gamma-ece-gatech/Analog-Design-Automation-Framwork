%% 3.16.2024 Andrey Li
% This script controls a Simulink file that models all basic soft cells. 
% Transient behavior will be implemented in Simulink while AC response will
% be wrapped in MATLAB code. Need to figure out how to do this. 

%% How can we wrap the AC response in MATLAB code?

% What are the requirements of a "soft cell"?
%   1.  Actually, they don't need to be placed by users because they are
%       generated from the higher linear model. 
%   2.  However, they need to be a "cell" - be modular and functionally
%       independent, taking in an input and producing output.
%   3.  They need to simulate both AC and transient behavior efficiently.

% Approach v0:
%   > Turn soft cells into MATLAB functions with an input and output.
%   > These soft cells will contain MATLAB code describing the frequency
%   response while instantiating its time response blocks in Simulink
%   > The final result in Simulink should look just like the time_only
%   results from February's research.

% There's two ways to place down soft cells, through Simulink GUI or
% through the MATLAB script. Simulink GUI is convenient but it's hard to
% backwrite code into the MATLAB script. MATLAB script controls is more
% suitable long-term, but where will I place Simulink blocks spatially?
% For now, just keep a system that tracks coordinates?

% Step 1: make custom blocks of time domain responses
% Step 2: make MATLAB functions that place these blocks and can run them

clear; clc;

%% test bench

in = 1;

out = integrate(Av_H(in, s, 100, 1e6), s, 100);
out_mag = 20*log10(out); out_phase = rad2deg(angle(out));
slog = log10(s);

figure();
subplot(2,1,1)
plot(slog, out_mag);
xlabel('Log Frequency (Hz)');
ylabel('Magnitude');
xlim([min(slog) max(slog)]);
subplot(2,1,2)
plot(slog, out_phase);
xlabel('Log Frequency (Hz)');
ylabel('Phase (deg)');
xlim([min(slog) max(slog)]);

%% functions library (temp)

% first, write bode code; test, and verify
% then add time domain Simulink simulations

% use systems of equations toolbox
% instead of focusing on taking an input and producing an output every
% step, focus on producing a system in which we can send in an input and
% take a final output

% freq domain: produce system transfer function as output
% time domain: build time domain model in simulink extension

% VOLTAGE GAIN CELL
function vout_sys = Av_H(Av_gain, Av_BW)

    s_BW = Av_BW.*2.*pi; % convert bandwidth to rad/s
    vout_sys = tf('s');


end

% TRANSCONDUCTANCE CELL
function iout_s   = Gm_H(vin_s, s, Gm_gain, Gm_BW)

omega = s.*1i.*2*pi;
omega_BW = Gm_BW.*2.*pi;

iout_s = vin_s.*Gm_gain./(1 + omega./omega_BW);
end

% TRANSIMPEDANCE CELL 
function vout_s   = Rm_H(iin_s, s, Rm_gain, Rm_BW)

omega = s.*1i.*2*pi;
omega_BW = Rm_BW.*2.*pi;

vout_s = iin_s.*Rm_gain./(1 + omega./omega_BW);

end

% DIFFERENTIATOR
function out_s = differentiate(in_s, s, C)

omega = s.*1i.*2*pi;

out_s = in_s.*omega.*C;

end

% INTEGRATOR
function out_s  = integrate(in_s, s, K)

omega = s.*1i.*2*pi;

out_s = in_s.*K./omega;

end