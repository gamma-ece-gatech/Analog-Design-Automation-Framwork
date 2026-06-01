classdef IdealTrackHoldClass < SISOCellClass
    % Lightweight ideal track-and-hold for behavioral-only exploration.
    % This first version is intentionally simple:
    %   - single-ended only
    %   - no sizing
    %   - no netlisting
    %   - zero-order-hold style time-domain behavior
    %
    % The associated ClockPhaseClass stores timing metadata that later
    % switched-capacitor cells can reuse for nonideal settling and charge
    % redistribution.

    properties
        held_IC {mustBeNumeric} = 0
    end

    properties (Hidden = true)
        clock_phase = []
        differential logical = 0
    end

    methods
        %% CLASS CONSTRUCTOR
        function obj = IdealTrackHoldClass(unique_name, clock_phase, VOCM, path)
            if nargin < 3 || isempty(VOCM)
                VOCM = 0;
            end

            IdealTrackHoldClass.validate_clock_phase(clock_phase);
            Ts = clock_phase.get_period();

            hold_tf = tf(1, 1, Ts);
            hold_tf.InputName = unique_name + "_in";
            hold_tf.OutputName = unique_name + "_out";

            obj@SISOCellClass(unique_name, hold_tf, path);

            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Ideal Track and Hold', block_name);
            set_param(block_name, 'SampleTime', num2str(Ts));
            set_param(block_name, 'LinkStatus', 'none');

            obj.chart = struct( ...
                'topology', "ideal track-and-hold", ...
                'model_type', "behavioral only", ...
                'Fs', clock_phase.Fs, ...
                'duty_cycle', clock_phase.duty_cycle, ...
                'phase_offset', clock_phase.phase_offset, ...
                'nonoverlap', clock_phase.nonoverlap);

            obj.is_netlistable = false;
            obj.real_sizing = false;

            obj.input_type = "voltage";
            obj.output_type = "voltage";

            % Keep the first model ideal while preserving the usual soft
            % cell impedance fields for routing compatibility.
            obj.Rin = Inf;
            obj.Cin = 0;
            obj.Rout = Inf;
            obj.Cout = 0;

            obj.inherent_Rin = Inf;
            obj.inherent_Cin = 0;
            obj.inherent_Rout = Inf;
            obj.inherent_Cout = 0;

            obj.VICM = VOCM;
            obj.VOCM = VOCM;
            obj.clock_phase = clock_phase;
            obj.held_IC = VOCM;
        end

        %% CLOCK PHASE HELPERS
        function set_clock_phase(obj, clock_phase)
            IdealTrackHoldClass.validate_clock_phase(clock_phase);

            Ts = clock_phase.get_period();
            hold_tf = tf(1, 1, Ts);
            hold_tf.InputName = obj.unique_name + "_in";
            hold_tf.OutputName = obj.unique_name + "_out";

            obj.tf = hold_tf;
            obj.clock_phase = clock_phase;

            if isfield(obj.chart, 'Fs')
                obj.chart.Fs = clock_phase.Fs;
                obj.chart.duty_cycle = clock_phase.duty_cycle;
                obj.chart.phase_offset = clock_phase.phase_offset;
                obj.chart.nonoverlap = clock_phase.nonoverlap;
            end

            set_param(obj.get_block_path(), 'SampleTime', num2str(Ts));
        end

        function set_VICM(obj, VICM, ~)
            obj.VICM = VICM;
        end

        function set_VOCM(obj, VOCM, ~)
            obj.VOCM = VOCM;
            obj.set_held_IC(VOCM);
        end

        function set_held_IC(obj, held_IC)
            obj.held_IC = held_IC;
        end

        function Ts = get_sample_time(obj)
            Ts = obj.clock_phase.get_period();
        end

        function t_track = get_track_time(obj)
            t_track = obj.clock_phase.get_track_time();
        end

        function t_hold = get_hold_time(obj)
            t_hold = obj.clock_phase.get_hold_time();
        end

        function timing = export_clock_timing(obj)
            timing = obj.clock_phase.export_timing();
        end
    end

    methods (Static, Access = private)
        function validate_clock_phase(clock_phase)
            if ~isa(clock_phase, "ClockPhaseClass")
                error("IdealTrackHoldClass:invalidClockPhase", ...
                    "clock_phase must be a ClockPhaseClass object.");
            end
        end
    end
end
