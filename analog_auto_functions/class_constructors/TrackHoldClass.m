classdef TrackHoldClass < SISOCellClass
    % Deprecated combined track-and-hold for behavioral-only modeling.
    %
    % New switched-capacitor work should use:
    %   - SampleCapClass
    %   - TrackSourceLinkClass
    %   - SwitchedCapLinkClass
    %
    % TrackHoldClass remains only as a compatibility shim for older
    % experiments that have not yet been migrated.
    %
    % Lightweight nonideal track-and-hold for behavioral-only modeling.
    % This model captures one physical top-plate/output node whose voltage
    % follows the switched differential equation:
    %   dVcap/dt = gate * (Vin - Vcap) / ((Rsrc + Ron) * Chold)
    % Therefore:
    %   - during track, the node moves toward the input through the RC path
    %   - during hold, the same node freezes
    %
    % It is intentionally still conservative:
    %   - single-ended only
    %   - no sizing
    %   - no netlisting
    %   - no charge injection / feedthrough / kT/C yet

    properties
        Chold {mustBeNumeric} = 1e-12
        Ron {mustBeNumeric} = 0
        Rsrc {mustBeNumeric} = 0
        held_IC {mustBeNumeric} = 0
        simulation_mode string = "event"
    end

    properties (Hidden = true)
        clock_phase = []
        acquisition_tau {mustBeNumeric} = 0
        differential logical = 0
    end

    methods
        %% CLASS CONSTRUCTOR
        function obj = TrackHoldClass(unique_name, clock_phase, Chold, Ron, Rsrc, VOCM, path, simulation_mode)
            if nargin < 6 || isempty(VOCM)
                VOCM = 0;
            end
            if nargin < 7 || isempty(path)
                path = "";
            end
            if nargin < 8 || isempty(simulation_mode)
                simulation_mode = "event";
            end

            TrackHoldClass.validate_clock_phase(clock_phase);
            TrackHoldClass.validate_nonnegative_scalar(Chold, "Chold", true);
            TrackHoldClass.validate_nonnegative_scalar(Ron, "Ron", false);
            TrackHoldClass.validate_nonnegative_scalar(Rsrc, "Rsrc", false);
            simulation_mode = TrackHoldClass.validate_simulation_mode(simulation_mode);

            warning('SoftCells:deprecated', ...
                ['TrackHoldClass is deprecated and retained only for compatibility. ' ...
                 'Prefer SampleCapClass plus TrackSourceLinkClass for new switched-capacitor work.']);

            tau = local_calculate_tau(Ron, Rsrc, Chold);
            alpha = local_track_alpha(clock_phase, tau);
            th_tf = local_make_track_tf(unique_name, tau, clock_phase, simulation_mode);

            obj@SISOCellClass(unique_name, th_tf, path);

            if strlength(path) > 0
                block_name = path + "/" + unique_name;
                if matches(simulation_mode, "waveform")
                    add_block('analog_soft_cells/Track and Hold', block_name);
                    set_param(block_name, 'LinkStatus', 'none');
                else
                    add_block('simulink/Discrete/Discrete Transfer Fcn', block_name);
                    set_param(block_name, 'LinkStatus', 'none');
                end
            end

            obj.chart = struct( ...
                'topology', "track and hold", ...
                'model_type', "behavioral only", ...
                'simulation_mode', simulation_mode, ...
                'Fs', clock_phase.Fs, ...
                'duty_cycle', clock_phase.duty_cycle, ...
                'phase_offset', clock_phase.phase_offset, ...
                'nonoverlap', clock_phase.nonoverlap, ...
                'Chold', Chold, ...
                'Ron', Ron, ...
                'Rsrc', Rsrc, ...
                'tau_acq', tau, ...
                'track_settling_alpha', alpha);

            obj.is_netlistable = false;
            obj.real_sizing = false;

            obj.input_type = "voltage";
            obj.output_type = "voltage";

            % Approximate upstream loading with the hold capacitor.
            obj.Rin = Inf;
            obj.Cin = Chold;
            obj.Rout = Inf;
            obj.Cout = 0;

            obj.inherent_Rin = Inf;
            obj.inherent_Cin = Chold;
            obj.inherent_Rout = Inf;
            obj.inherent_Cout = 0;

            obj.VICM = VOCM;
            obj.VOCM = VOCM;
            obj.clock_phase = clock_phase;
            obj.Chold = Chold;
            obj.Ron = Ron;
            obj.Rsrc = Rsrc;
            obj.held_IC = VOCM;
            obj.simulation_mode = simulation_mode;
            obj.acquisition_tau = tau;

            obj.local_update_block();
        end

        %% SETTERS
        function set_clock_phase(obj, clock_phase)
            TrackHoldClass.validate_clock_phase(clock_phase);
            obj.clock_phase = clock_phase;
            obj.local_update_model();
        end

        function set_simulation_mode(obj, simulation_mode)
            simulation_mode = TrackHoldClass.validate_simulation_mode(simulation_mode);

            if matches(obj.simulation_mode, simulation_mode)
                return
            end

            error("TrackHoldClass:modeSwitchNotSupported", ...
                "Switching TrackHoldClass simulation_mode after construction is not supported. Recreate the block with the requested mode.");
        end

        function set_Chold(obj, Chold)
            TrackHoldClass.validate_nonnegative_scalar(Chold, "Chold", true);
            obj.Chold = Chold;
            obj.Cin = Chold;
            obj.inherent_Cin = Chold;
            obj.local_update_model();
        end

        function set_Ron(obj, Ron)
            TrackHoldClass.validate_nonnegative_scalar(Ron, "Ron", false);
            obj.Ron = Ron;
            obj.local_update_model();
        end

        function set_Rsrc(obj, Rsrc)
            TrackHoldClass.validate_nonnegative_scalar(Rsrc, "Rsrc", false);
            obj.Rsrc = Rsrc;
            obj.local_update_model();
        end

        function set_VICM(obj, VICM, ~)
            obj.VICM = VICM;
        end

        function set_VOCM(obj, VOCM, ~)
            obj.VOCM = VOCM;
            obj.held_IC = VOCM;
        end

        function set_held_IC(obj, held_IC)
            obj.held_IC = held_IC;
        end

        %% CONVENIENCE HELPERS
        function Ts = get_sample_time(obj)
            Ts = obj.clock_phase.get_period();
        end

        function t_track = get_track_time(obj)
            t_track = obj.clock_phase.get_track_time();
        end

        function t_hold = get_hold_time(obj)
            t_hold = obj.clock_phase.get_hold_time();
        end

        function tau = get_acquisition_tau(obj)
            tau = obj.acquisition_tau;
        end

        function alpha = get_track_settling_alpha(obj)
            alpha = local_track_alpha(obj.clock_phase, obj.acquisition_tau);
        end

        function Vnext = predict_end_of_track_value(obj, Vstart, Vin_end)
            alpha = obj.get_track_settling_alpha();
            Vnext = Vin_end + alpha * (Vstart - Vin_end);
        end

        function [Vself_next, Vother_next, alpha_share, Vavg] = predict_charge_share(obj, Vself_start, other_cell, Vother_start, Ron_share, share_time)
            if ~isa(other_cell, "TrackHoldClass")
                error("TrackHoldClass:invalidOtherCell", ...
                    "other_cell must be a TrackHoldClass object.");
            end

            TrackHoldClass.validate_nonnegative_scalar(Ron_share, "Ron_share", true);
            TrackHoldClass.validate_nonnegative_scalar(share_time, "share_time", false);

            [Vself_next, Vother_next, alpha_share, Vavg] = ...
                TrackHoldClass.predict_charge_share_values( ...
                    Vself_start, obj.Chold, Vother_start, other_cell.Chold, Ron_share, share_time);
        end

        function timing = export_clock_timing(obj)
            timing = obj.clock_phase.export_timing();
        end
    end

    methods (Access = private)
        function local_update_model(obj)
            tau = local_calculate_tau(obj.Ron, obj.Rsrc, obj.Chold);
            obj.acquisition_tau = tau;
            obj.tf = local_make_track_tf(obj.unique_name, tau, obj.clock_phase, obj.simulation_mode);

            obj.chart.Fs = obj.clock_phase.Fs;
            obj.chart.duty_cycle = obj.clock_phase.duty_cycle;
            obj.chart.phase_offset = obj.clock_phase.phase_offset;
            obj.chart.nonoverlap = obj.clock_phase.nonoverlap;
            obj.chart.Chold = obj.Chold;
            obj.chart.Ron = obj.Ron;
            obj.chart.Rsrc = obj.Rsrc;
            obj.chart.tau_acq = tau;
            obj.chart.track_settling_alpha = local_track_alpha(obj.clock_phase, tau);
            obj.chart.simulation_mode = obj.simulation_mode;

            obj.local_update_block();
        end

        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            tau = obj.acquisition_tau;
            Ts = obj.clock_phase.get_period();
            alpha = local_track_alpha(obj.clock_phase, tau);

            if matches(obj.simulation_mode, "waveform")
                track_duty = 100 * obj.clock_phase.get_track_time() / Ts;
                phase_delay = obj.clock_phase.phase_offset * Ts;
                tau_inv = local_gain_from_tau(tau);

                set_param(block_name + "/TauInv", 'Gain', num2str(tau_inv));
                set_param(block_name + "/State", 'InitialCondition', num2str(obj.held_IC));
                set_param(block_name + "/Track Gate", 'Period', num2str(Ts));
                set_param(block_name + "/Track Gate", 'PulseWidth', num2str(track_duty));
                set_param(block_name + "/Track Gate", 'PhaseDelay', num2str(phase_delay));
            else
                set_param(block_name, 'Numerator', num2str(1 - alpha));
                set_param(block_name, 'Denominator', mat2str([1 -alpha]));
                set_param(block_name, 'SampleTime', num2str(Ts));
                set_param(block_name, 'InitialStates', num2str(obj.held_IC));
            end
        end
    end

    methods (Static, Access = private)
        function validate_clock_phase(clock_phase)
            if ~isa(clock_phase, "ClockPhaseClass")
                error("TrackHoldClass:invalidClockPhase", ...
                    "clock_phase must be a ClockPhaseClass object.");
            end
        end

        function validate_nonnegative_scalar(value, value_name, strictly_positive)
            if ~isscalar(value) || ~isfinite(value) || (value < 0)
                error("TrackHoldClass:invalidValue", ...
                    "%s must be a finite nonnegative scalar.", value_name);
            end

            if strictly_positive && (value <= 0)
                error("TrackHoldClass:invalidValue", ...
                    "%s must be greater than zero.", value_name);
            end
        end

        function simulation_mode = validate_simulation_mode(simulation_mode)
            simulation_mode = lower(string(simulation_mode));
            if ~(matches(simulation_mode, "event") || matches(simulation_mode, "waveform"))
                error("TrackHoldClass:invalidMode", ...
                    "simulation_mode must be either ""event"" or ""waveform"".");
            end
        end
    end

    methods (Static)
        function [V1_next, V2_next, alpha_share, Vavg] = predict_charge_share_values(V1_start, C1, V2_start, C2, Ron_share, share_time)
            TrackHoldClass.validate_nonnegative_scalar(C1, "C1", true);
            TrackHoldClass.validate_nonnegative_scalar(C2, "C2", true);
            TrackHoldClass.validate_nonnegative_scalar(Ron_share, "Ron_share", true);
            TrackHoldClass.validate_nonnegative_scalar(share_time, "share_time", false);

            Csum = C1 + C2;
            tau_share = Ron_share * (C1 * C2) / Csum;
            Vavg = (C1 * V1_start + C2 * V2_start) / Csum;

            if share_time > 0
                alpha_share = exp(-share_time / tau_share);
            else
                alpha_share = 1;
            end

            Vdiff_end = (V1_start - V2_start) * alpha_share;
            V1_next = Vavg + (C2 / Csum) * Vdiff_end;
            V2_next = Vavg - (C1 / Csum) * Vdiff_end;
        end
    end
end

function tau = local_calculate_tau(Ron, Rsrc, Chold)
    tau = (Ron + Rsrc) * Chold;
end

function gain = local_gain_from_tau(tau)
    if tau > 0
        gain = 1 / tau;
    else
        gain = 1e18;
    end
end

function alpha = local_track_alpha(clock_phase, tau)
    if tau > 0
        alpha = exp(-clock_phase.get_track_time() / tau);
    else
        alpha = 0;
    end
end

function th_tf = local_make_track_tf(unique_name, tau, clock_phase, simulation_mode)
    if matches(simulation_mode, "waveform")
        if tau > 0
            th_tf = tf(1, [tau 1]);
        else
            th_tf = tf(1);
        end
    else
        alpha = local_track_alpha(clock_phase, tau);
        Ts = clock_phase.get_period();
        th_tf = tf(1 - alpha, [1 -alpha], Ts);
    end

    th_tf.InputName = unique_name + "_in";
    th_tf.OutputName = unique_name + "_out";
end
