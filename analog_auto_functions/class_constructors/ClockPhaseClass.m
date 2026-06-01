classdef ClockPhaseClass < handle
    % Lightweight clock-phase metadata for sampled-data soft cells.
    % This class does not create a Simulink block by itself. It stores the
    % timing assumptions that clocked/discrete-time soft cells can share.

    properties
        unique_name string
        Fs {mustBeNumeric} = 1e6
        duty_cycle {mustBeNumeric} = 0.5
        phase_offset {mustBeNumeric} = 0
        nonoverlap {mustBeNumeric} = 0
    end

    methods
        %% CLASS CONSTRUCTOR
        function obj = ClockPhaseClass(unique_name, Fs, duty_cycle, phase_offset, nonoverlap)
            if nargin < 2 || isempty(Fs)
                Fs = 1e6;
            end
            if nargin < 3 || isempty(duty_cycle)
                duty_cycle = 0.5;
            end
            if nargin < 4 || isempty(phase_offset)
                phase_offset = 0;
            end
            if nargin < 5 || isempty(nonoverlap)
                nonoverlap = 0;
            end

            obj.unique_name = string(unique_name);
            obj.set_Fs(Fs);
            obj.set_duty_cycle(duty_cycle);
            obj.set_phase_offset(phase_offset);
            obj.set_nonoverlap(nonoverlap);
        end

        %% SETTERS
        function set_Fs(obj, Fs)
            if ~isscalar(Fs) || ~isfinite(Fs) || (Fs <= 0)
                error("ClockPhaseClass:invalidFs", ...
                    "Fs must be a positive finite scalar.");
            end
            obj.Fs = Fs;
        end

        function set_duty_cycle(obj, duty_cycle)
            obj.validate_fraction(duty_cycle, "duty_cycle");
            obj.duty_cycle = duty_cycle;

            if obj.nonoverlap > obj.duty_cycle
                error("ClockPhaseClass:invalidDutyCycle", ...
                    "duty_cycle must be greater than or equal to nonoverlap.");
            end
        end

        function set_phase_offset(obj, phase_offset)
            obj.validate_fraction(phase_offset, "phase_offset");
            obj.phase_offset = phase_offset;
        end

        function set_nonoverlap(obj, nonoverlap)
            obj.validate_fraction(nonoverlap, "nonoverlap");

            if nonoverlap > obj.duty_cycle
                error("ClockPhaseClass:invalidNonoverlap", ...
                    "nonoverlap must be less than or equal to duty_cycle.");
            end

            obj.nonoverlap = nonoverlap;
        end

        %% TIMING HELPERS
        function Ts = get_period(obj)
            Ts = 1/obj.Fs;
        end

        function t_track = get_track_time(obj)
            t_track = (obj.duty_cycle - obj.nonoverlap) * obj.get_period();
        end

        function t_hold = get_hold_time(obj)
            t_hold = obj.get_period() - obj.get_track_time();
        end

        function [t_start, t_stop] = get_track_window(obj)
            Ts = obj.get_period();
            t_start = (obj.phase_offset + obj.nonoverlap/2) * Ts;
            t_stop = t_start + obj.get_track_time();
        end

        function timing = export_timing(obj)
            [t_start, t_stop] = obj.get_track_window();
            timing = struct( ...
                'Fs', obj.Fs, ...
                'Ts', obj.get_period(), ...
                'duty_cycle', obj.duty_cycle, ...
                'phase_offset', obj.phase_offset, ...
                'nonoverlap', obj.nonoverlap, ...
                'track_start', t_start, ...
                'track_stop', t_stop, ...
                'track_time', obj.get_track_time(), ...
                'hold_time', obj.get_hold_time());
        end
    end

    methods (Static, Access = private)
        function validate_fraction(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value < 0) || (value > 1)
                error("ClockPhaseClass:invalidFraction", ...
                    "%s must be a finite scalar between 0 and 1.", value_name);
            end
        end
    end
end
