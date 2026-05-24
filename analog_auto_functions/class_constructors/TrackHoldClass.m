classdef TrackHoldClass < SISOCellClass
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
    end

    properties (Hidden = true)
        clock_phase = []
        acquisition_tau {mustBeNumeric} = 0
        differential logical = 0
    end

    methods
        %% CLASS CONSTRUCTOR
        function obj = TrackHoldClass(unique_name, clock_phase, Chold, Ron, Rsrc, VOCM, path)
            if nargin < 6 || isempty(VOCM)
                VOCM = 0;
            end

            TrackHoldClass.validate_clock_phase(clock_phase);
            TrackHoldClass.validate_nonnegative_scalar(Chold, "Chold", true);
            TrackHoldClass.validate_nonnegative_scalar(Ron, "Ron", false);
            TrackHoldClass.validate_nonnegative_scalar(Rsrc, "Rsrc", false);

            tau = local_calculate_tau(Ron, Rsrc, Chold);
            th_tf = local_make_track_tf(unique_name, tau);

            obj@SISOCellClass(unique_name, th_tf, path);

            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Track and Hold', block_name);
            set_param(block_name, 'LinkStatus', 'none');

            obj.chart = struct( ...
                'topology', "track and hold", ...
                'model_type', "behavioral only", ...
                'Fs', clock_phase.Fs, ...
                'duty_cycle', clock_phase.duty_cycle, ...
                'phase_offset', clock_phase.phase_offset, ...
                'nonoverlap', clock_phase.nonoverlap, ...
                'Chold', Chold, ...
                'Ron', Ron, ...
                'Rsrc', Rsrc, ...
                'tau_acq', tau, ...
                'track_settling_alpha', local_track_alpha(clock_phase, tau));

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
            obj.acquisition_tau = tau;

            obj.local_update_block();
        end

        %% SETTERS
        function set_clock_phase(obj, clock_phase)
            TrackHoldClass.validate_clock_phase(clock_phase);
            obj.clock_phase = clock_phase;
            obj.local_update_model();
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

        function timing = export_clock_timing(obj)
            timing = obj.clock_phase.export_timing();
        end
    end

    methods (Access = private)
        function local_update_model(obj)
            tau = local_calculate_tau(obj.Ron, obj.Rsrc, obj.Chold);
            obj.acquisition_tau = tau;
            obj.tf = local_make_track_tf(obj.unique_name, tau);

            obj.chart.Fs = obj.clock_phase.Fs;
            obj.chart.duty_cycle = obj.clock_phase.duty_cycle;
            obj.chart.phase_offset = obj.clock_phase.phase_offset;
            obj.chart.nonoverlap = obj.clock_phase.nonoverlap;
            obj.chart.Chold = obj.Chold;
            obj.chart.Ron = obj.Ron;
            obj.chart.Rsrc = obj.Rsrc;
            obj.chart.tau_acq = tau;
            obj.chart.track_settling_alpha = local_track_alpha(obj.clock_phase, tau);

            obj.local_update_block();
        end

        function local_update_block(obj)
            block_name = obj.get_block_path();
            tau = obj.acquisition_tau;
            Ts = obj.clock_phase.get_period();
            track_duty = 100 * obj.clock_phase.get_track_time() / Ts;
            phase_delay = obj.clock_phase.phase_offset * Ts;
            tau_inv = local_gain_from_tau(tau);

            set_param(block_name + "/TauInv", 'Gain', num2str(tau_inv));
            set_param(block_name + "/State", 'InitialCondition', num2str(obj.held_IC));
            set_param(block_name + "/Track Gate", 'Period', num2str(Ts));
            set_param(block_name + "/Track Gate", 'PulseWidth', num2str(track_duty));
            set_param(block_name + "/Track Gate", 'PhaseDelay', num2str(phase_delay));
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

function th_tf = local_make_track_tf(unique_name, tau)
    if tau > 0
        th_tf = tf(1, [tau 1]);
    else
        th_tf = tf(1);
    end

    th_tf.InputName = unique_name + "_in";
    th_tf.OutputName = unique_name + "_out";
end
