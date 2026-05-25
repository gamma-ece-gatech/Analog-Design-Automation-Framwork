classdef SwitchedCapLinkClass < SoftCellClass
    % Compact event-driven switched-capacitor connection between two storage nodes.
    %
    % This class represents a phase-controlled capacitive connection, such as
    % the charge-sharing window between two track/hold capacitors.
    %
    % In event mode, the link does not simulate every internal waveform by
    % default. Instead, it computes the node voltages after the enabled share
    % window using charge conservation plus finite equalization through Ron.

    properties
        Ron {mustBeNumeric} = 0
        C1 {mustBeNumeric} = 1e-12
        C2 {mustBeNumeric} = 1e-12
        simulation_mode string = "event"
    end

    properties (Hidden = true)
        clock_phase = []
        chart = struct()
    end

    methods
        %% CLASS CONSTRUCTOR
        function obj = SwitchedCapLinkClass(unique_name, clock_phase, Ron, path, simulation_mode)
            if nargin < 4 || isempty(path)
                path = "";
            end
            if nargin < 5 || isempty(simulation_mode)
                simulation_mode = "event";
            end

            SwitchedCapLinkClass.validate_clock_phase(clock_phase);
            SwitchedCapLinkClass.validate_positive_scalar(Ron, "Ron");
            simulation_mode = SwitchedCapLinkClass.validate_simulation_mode(simulation_mode);

            obj@SoftCellClass(unique_name, tf(1), path);

            obj.clock_phase = clock_phase;
            obj.Ron = Ron;
            obj.simulation_mode = simulation_mode;
            obj.is_netlistable = false;
            obj.real_sizing = false;

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/Switched Cap Link', block_name);
                set_param(block_name, 'LinkStatus', 'none');
            end

            obj.chart = struct( ...
                'topology', "switched capacitor link", ...
                'model_type', "behavioral only", ...
                'simulation_mode', simulation_mode, ...
                'Fs', clock_phase.Fs, ...
                'duty_cycle', clock_phase.duty_cycle, ...
                'phase_offset', clock_phase.phase_offset, ...
                'nonoverlap', clock_phase.nonoverlap, ...
                'Ron', Ron, ...
                'C1', obj.C1, ...
                'C2', obj.C2);

            obj.local_update_block();
        end

        %% HELPERS
        function Ts = get_sample_time(obj)
            Ts = obj.clock_phase.get_period();
        end

        function t_share = get_share_time(obj)
            t_share = obj.clock_phase.get_track_time();
        end

        function timing = export_clock_timing(obj)
            timing = obj.clock_phase.export_timing();
        end

        function tau_share = get_equalization_tau(obj, cell1, cell2)
            [C1, C2] = obj.extract_capacitances(cell1, cell2);
            tau_share = obj.Ron * (C1 * C2) / (C1 + C2);
        end

        function [V1_next, V2_next, alpha_share, Vavg] = predict_share(obj, cell1, V1_start, cell2, V2_start, share_time)
            if nargin < 6 || isempty(share_time)
                share_time = obj.get_share_time();
            end

            [C1, C2] = obj.extract_capacitances(cell1, cell2);
            [V1_next, V2_next, alpha_share, Vavg] = ...
                SwitchedCapLinkClass.predict_share_values(V1_start, C1, V2_start, C2, obj.Ron, share_time);
        end

        function configure_from_cells(obj, cell1, cell2)
            [C1, C2] = obj.extract_capacitances(cell1, cell2);
            obj.C1 = C1;
            obj.C2 = C2;
            obj.chart.C1 = C1;
            obj.chart.C2 = C2;
            obj.local_update_block();
        end
    end

    methods (Access = private)
        function [C1, C2] = extract_capacitances(~, cell1, cell2)
            if ~isa(cell1, "TrackHoldClass") || ~isa(cell2, "TrackHoldClass")
                error("SwitchedCapLinkClass:invalidCells", ...
                    "SwitchedCapLinkClass currently expects TrackHoldClass endpoints.");
            end

            C1 = cell1.Chold;
            C2 = cell2.Chold;
        end

        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            Ts = obj.clock_phase.get_period();
            t_share = obj.get_share_time();
            alpha_share = exp(-t_share / obj.get_equalization_tau_from_caps(obj.C1, obj.C2));
            phase_delay = obj.clock_phase.phase_offset * Ts;
            duty_percent = 100 * t_share / Ts;

            set_param(block_name + "/Track Gate", 'Period', num2str(Ts));
            set_param(block_name + "/Track Gate", 'PulseWidth', num2str(duty_percent));
            set_param(block_name + "/Track Gate", 'PhaseDelay', num2str(phase_delay));
            set_param(block_name + "/Alpha Share", 'Value', num2str(alpha_share));
            set_param(block_name + "/Weight 1", 'Value', num2str(obj.C2 / (obj.C1 + obj.C2)));
            set_param(block_name + "/Weight 2", 'Value', num2str(obj.C1 / (obj.C1 + obj.C2)));
        end

        function tau_share = get_equalization_tau_from_caps(obj, C1, C2)
            tau_share = obj.Ron * (C1 * C2) / (C1 + C2);
        end
    end

    methods (Static)
        function [V1_next, V2_next, alpha_share, Vavg] = predict_share_values(V1_start, C1, V2_start, C2, Ron_share, share_time)
            SwitchedCapLinkClass.validate_positive_scalar(C1, "C1");
            SwitchedCapLinkClass.validate_positive_scalar(C2, "C2");
            SwitchedCapLinkClass.validate_positive_scalar(Ron_share, "Ron_share");
            SwitchedCapLinkClass.validate_nonnegative_scalar(share_time, "share_time");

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

    methods (Static, Access = private)
        function validate_clock_phase(clock_phase)
            if ~isa(clock_phase, "ClockPhaseClass")
                error("SwitchedCapLinkClass:invalidClockPhase", ...
                    "clock_phase must be a ClockPhaseClass object.");
            end
        end

        function simulation_mode = validate_simulation_mode(simulation_mode)
            simulation_mode = lower(string(simulation_mode));
            if ~(matches(simulation_mode, "event") || matches(simulation_mode, "waveform"))
                error("SwitchedCapLinkClass:invalidMode", ...
                    "simulation_mode must be either ""event"" or ""waveform"".");
            end
        end

        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0)
                error("SwitchedCapLinkClass:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end

        function validate_nonnegative_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value < 0)
                error("SwitchedCapLinkClass:invalidValue", ...
                    "%s must be a finite nonnegative scalar.", value_name);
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
