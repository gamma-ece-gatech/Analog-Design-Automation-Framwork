%% Back-to-back sampled-capacitor charge-sharing sample
% This script uses condensed event-driven computation rather than a large
% Simulink schematic. Two single-ended top-plate sampling capacitors are
% driven by opposite non-overlapping phases:
%   - phi1: cap1 acquires from the input with finite settling
%   - phi2: cap1 and cap2 are connected and share charge through Ron_share
%
% This is the compact architectural model:
%   1. update TH1 to end-of-track using exp(-Ttrack/tau1)
%   2. update TH1 and TH2 together using charge conservation plus finite
%      equalization over the phi2 window
%
% No Simulink model is generated here on purpose; the goal is to keep the
% sampled-data flow concise.

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 10e6;
N_samples = 32;
Vstart = 0.30;
Vend = 1.50;

C1 = 2e-12;
C2 = 1e-12;
Ron1 = 20e3;
Rsrc1 = 10e3;
Ron_share = 10e3;

phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);

Ts = phi1.get_period();
Tstop = N_samples * Ts;
pts_per_sample = 30;
t_plot = 0:Ts/pts_per_sample:Tstop;

% Quasi-static staircase input for easy visual inspection.
step_values = linspace(Vstart, Vend, N_samples + 1);
vin_samples = step_values(1:N_samples);

tau1 = (Ron1 + Rsrc1) * C1;
tau_share = Ron_share * (C1 * C2) / (C1 + C2);

%% EVENT-DRIVEN SOFT CELLS
cap1 = SampleCapClass("cap1", C1, Vstart, "");
cap2 = SampleCapClass("cap2", C2, 0, "");
track1 = TrackSourceLinkClass("track1", phi1, Ron1, Rsrc1, "", "event");
track1.configure_from_cap(cap1);
link12 = SwitchedCapLinkClass("link12", phi2, Ron_share, "", "event");
link12.configure_from_cells(cap1, cap2);

t_track = track1.get_track_time();
t_share = link12.get_share_time();

v1_start = Vstart;
v2_start = 0;
v1_end_track = zeros(1, N_samples);
v1_after_share = zeros(1, N_samples);
v2_after_share = zeros(1, N_samples);
share_alpha = zeros(1, N_samples);

for n = 1:N_samples
    v1_end_track(n) = track1.predict_track(cap1, v1_start, vin_samples(n), t_track);
    [v1_after_share(n), v2_after_share(n), share_alpha(n)] = ...
        link12.predict_share(cap1, v1_end_track(n), cap2, v2_start, t_share);

    v1_start = v1_after_share(n);
    v2_start = v2_after_share(n);
end

% Reconstruct piecewise waveforms for plotting.
vin_plot = zeros(size(t_plot));
phi1_plot = zeros(size(t_plot));
phi2_plot = zeros(size(t_plot));
v1_plot = zeros(size(t_plot));
v2_plot = zeros(size(t_plot));

for k = 1:length(t_plot)
    t_now = t_plot(k);
    cycle_idx = min(floor(t_now / Ts) + 1, N_samples);
    t_local = t_now - (cycle_idx - 1) * Ts;

    vin_plot(k) = vin_samples(cycle_idx);
    phi1_plot(k) = double((t_local >= phi1.phase_offset * Ts) && (t_local < phi1.phase_offset * Ts + t_track));
    phi2_plot(k) = double((t_local >= phi2.phase_offset * Ts) && (t_local < phi2.phase_offset * Ts + t_share));

    if cycle_idx == 1
        v1_prev_share = Vstart;
        v2_prev_share = 0;
    else
        v1_prev_share = v1_after_share(cycle_idx - 1);
        v2_prev_share = v2_after_share(cycle_idx - 1);
    end

    if phi1_plot(k) > 0.5
        t_rel = t_local - phi1.phase_offset * Ts;
        alpha_local = exp(-t_rel / tau1);
        v1_plot(k) = vin_samples(cycle_idx) + alpha_local * (v1_prev_share - vin_samples(cycle_idx));
        v2_plot(k) = v2_prev_share;
    elseif phi2_plot(k) > 0.5
        t_rel = t_local - phi2.phase_offset * Ts;
        [v1_plot(k), v2_plot(k)] = local_partial_share( ...
            v1_end_track(cycle_idx), C1, v2_prev_share, C2, Ron_share, t_rel);
    elseif t_local < phi2.phase_offset * Ts
        % Both switches are open here. TH1 should hold the end-of-track
        % value from phi1, while TH2 still holds its previous value.
        v1_plot(k) = v1_end_track(cycle_idx);
        v2_plot(k) = v2_prev_share;
    else
        v1_plot(k) = v1_after_share(cycle_idx);
        v2_plot(k) = v2_after_share(cycle_idx);
    end
end

%% PLOT
figure();
yyaxis left;
hold on;
stairs(t_plot, vin_plot, 'LineWidth', 1.4);
plot(t_plot, v1_plot, 'LineWidth', 1.5);
plot(t_plot, v2_plot, 'LineWidth', 1.5);
xlabel('Time (s)');
ylabel('Voltage (V)');

yyaxis right;
stairs(t_plot, phi1_plot, ':', 'LineWidth', 1.0);
stairs(t_plot, phi2_plot, '--', 'LineWidth', 1.0);
ylabel('Clock Phase');
ylim([-0.05 1.05]);

title('Back-to-Back T/H with Opposite Phases and Charge Sharing');
legend('Input staircase', 'Cap 1 node V1', 'Cap 2 node V2', 'phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_back_to_back_th_charge_sharing_response.png');
saveas(gcf, plot_path);

fprintf('Saved transient plot to %s\n', plot_path);
fprintf('tau1 = %0.3e s\n', tau1);
fprintf('tau_share(diff mode) = %0.3e s\n', tau_share);
fprintf('Finite-share alpha over phi2 = %0.3f\n', exp(-t_share / tau_share));

function [V1_now, V2_now] = local_partial_share(V1_start, C1, V2_start, C2, Ron_share, share_time)
    [V1_now, V2_now] = SwitchedCapLinkClass.predict_share_values( ...
        V1_start, C1, V2_start, C2, Ron_share, share_time);
end
