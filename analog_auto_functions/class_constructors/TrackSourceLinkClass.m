classdef TrackSourceLinkClass < SoftCellClass
    % Event-driven source-to-sample-cap tracking link.
    %
    % This block does not own sampled state. It predicts the end-of-track
    % capacitor voltage reached during its active phase, and the
    % SampleCapClass endpoint latches that value at phase end.

    properties
        Ron {mustBeNumeric} = 0
        Rsrc {mustBeNumeric} = 0
        Cload {mustBeNumeric} = 1e-12
        simulation_mode string = "event"
    end

    properties (Hidden = true)
        clock_phase = []
        chart = struct()
    end

    methods
        function obj = TrackSourceLinkClass(unique_name, clock_phase, Ron, Rsrc, path, simulation_mode)
            if nargin < 5 || isempty(path)
                path = "";
            end
            if nargin < 6 || isempty(simulation_mode)
                simulation_mode = "event";
            end

            TrackSourceLinkClass.validate_clock_phase(clock_phase);
            TrackSourceLinkClass.validate_nonnegative_scalar(Ron, "Ron");
            TrackSourceLinkClass.validate_nonnegative_scalar(Rsrc, "Rsrc");
            simulation_mode = TrackSourceLinkClass.validate_simulation_mode(simulation_mode);

            obj@SoftCellClass(unique_name, tf(1), path);

            obj.clock_phase = clock_phase;
            obj.Ron = Ron;
            obj.Rsrc = Rsrc;
            obj.simulation_mode = simulation_mode;
            obj.is_netlistable = false;
            obj.real_sizing = false;

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/Track Source Link', block_name);
                set_param(block_name, 'LinkStatus', 'none');
            end

            obj.chart = struct( ...
                'topology', "track source link", ...
                'model_type', "behavioral only", ...
                'simulation_mode', simulation_mode, ...
                'Fs', clock_phase.Fs, ...
                'duty_cycle', clock_phase.duty_cycle, ...
                'phase_offset', clock_phase.phase_offset, ...
                'nonoverlap', clock_phase.nonoverlap, ...
                'Ron', Ron, ...
                'Rsrc', Rsrc, ...
                'Cload', obj.Cload);

            obj.local_update_block();
        end

        function Ts = get_sample_time(obj)
            Ts = obj.clock_phase.get_period();
        end

        function t_track = get_track_time(obj)
            t_track = obj.clock_phase.get_track_time();
        end

        function timing = export_clock_timing(obj)
            timing = obj.clock_phase.export_timing();
        end

        function tau = get_acquisition_tau(obj, cap_or_cell)
            Cload = obj.extract_capacitance(cap_or_cell);
            tau = (obj.Ron + obj.Rsrc) * Cload;
        end

        function alpha = get_track_settling_alpha(obj, cap_or_cell, track_time)
            if nargin < 3 || isempty(track_time)
                track_time = obj.get_track_time();
            end

            tau = obj.get_acquisition_tau(cap_or_cell);
            if tau > 0
                alpha = exp(-track_time / tau);
            else
                alpha = 0;
            end
        end

        function Vnext = predict_track(obj, cap_or_cell, Vstart, Vin_end, track_time)
            if nargin < 5 || isempty(track_time)
                track_time = obj.get_track_time();
            end

            alpha = obj.get_track_settling_alpha(cap_or_cell, track_time);
            Vnext = Vin_end + alpha * (Vstart - Vin_end);
        end

        function configure_from_cap(obj, cap_or_cell)
            Cload = obj.extract_capacitance(cap_or_cell);
            obj.Cload = Cload;
            obj.chart.Cload = Cload;
            obj.local_update_block();
        end
    end

    methods (Access = private)
        function Cload = extract_capacitance(~, cap_or_cell)
            if isa(cap_or_cell, "SampleCapClass")
                Cload = cap_or_cell.Csample;
            elseif isnumeric(cap_or_cell) && isscalar(cap_or_cell)
                Cload = cap_or_cell;
            else
                error("TrackSourceLinkClass:invalidCapacitance", ...
                    "cap_or_cell must be a SampleCapClass or positive scalar capacitance.");
            end

            TrackSourceLinkClass.validate_positive_scalar(Cload, "Cload");
        end

        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            alpha = obj.get_track_settling_alpha(obj.Cload, obj.get_track_time());

            set_param(block_name + "/Input Weight", 'Gain', num2str(1 - alpha));
            set_param(block_name + "/State Weight", 'Gain', num2str(alpha));
        end
    end

    methods (Static, Access = private)
        function validate_clock_phase(clock_phase)
            if ~isa(clock_phase, "ClockPhaseClass")
                error("TrackSourceLinkClass:invalidClockPhase", ...
                    "clock_phase must be a ClockPhaseClass object.");
            end
        end

        function simulation_mode = validate_simulation_mode(simulation_mode)
            simulation_mode = lower(string(simulation_mode));
            if ~matches(simulation_mode, "event")
                error("TrackSourceLinkClass:invalidMode", ...
                    "TrackSourceLinkClass currently supports only ""event"" mode.");
            end
        end

        function validate_nonnegative_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value < 0)
                error("TrackSourceLinkClass:invalidValue", ...
                    "%s must be a finite nonnegative scalar.", value_name);
            end
        end

        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0)
                error("TrackSourceLinkClass:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end
    end
end

function local_ensure_soft_cell_library_loaded()
    if bdIsLoaded('analog_soft_cells')
        return
    end

    repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    lib_path = fullfile(repo_root, 'analog_soft_cell_library', 'analog_soft_cells.slx');
    load_system(lib_path);
end
