classdef SCLVShiftClass < SoftCellClass
    % Behavioral switched-capacitor level-shift cell.
    %
    % The cell stores a capacitor voltage during phi1 and applies that
    % stored voltage between terminal A and terminal B during phi2. It is
    % intended for event-driven modeling of auto-zeroing, correlated double
    % sampling, noise cancellation, and charge-pump style level shifting.

    properties
        Cshift {mustBeNumeric} = 1e-12
        initial_delta {mustBeNumeric} = 0
        simulation_mode string = "event"
    end

    properties (Hidden = true)
        phi1 = []
        phi2 = []
        chart = struct()
    end

    methods
        function obj = SCLVShiftClass(unique_name, Cshift, phi1, phi2, path, initial_delta, simulation_mode)
            if nargin < 5 || isempty(path)
                path = "";
            end
            if nargin < 6 || isempty(initial_delta)
                initial_delta = 0;
            end
            if nargin < 7 || isempty(simulation_mode)
                simulation_mode = "event";
            end

            SCLVShiftClass.validate_positive_scalar(Cshift, "Cshift");
            SCLVShiftClass.validate_clock_phase(phi1, "phi1");
            SCLVShiftClass.validate_clock_phase(phi2, "phi2");
            SCLVShiftClass.validate_finite_scalar(initial_delta, "initial_delta");
            simulation_mode = SCLVShiftClass.validate_simulation_mode(simulation_mode);

            obj@SoftCellClass(unique_name, tf(1), path);

            obj.Cshift = Cshift;
            obj.phi1 = phi1;
            obj.phi2 = phi2;
            obj.initial_delta = initial_delta;
            obj.simulation_mode = simulation_mode;
            obj.is_netlistable = false;
            obj.real_sizing = false;

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/SC LV Shift', block_name);
                set_param(block_name, 'LinkStatus', 'none');
            end

            obj.chart = struct( ...
                'topology', "switched-capacitor level shifter", ...
                'model_type', "behavioral only", ...
                'simulation_mode', simulation_mode, ...
                'Cshift', Cshift, ...
                'initial_delta', initial_delta, ...
                'phi1', phi1.export_timing(), ...
                'phi2', phi2.export_timing());

            obj.local_update_block();
        end

        function set_Cshift(obj, Cshift)
            SCLVShiftClass.validate_positive_scalar(Cshift, "Cshift");
            obj.Cshift = Cshift;
            obj.chart.Cshift = Cshift;
        end

        function set_initial_delta(obj, initial_delta)
            SCLVShiftClass.validate_finite_scalar(initial_delta, "initial_delta");
            obj.initial_delta = initial_delta;
            obj.chart.initial_delta = initial_delta;
            obj.local_update_block();
        end

        function delta = predict_phi1_delta(~, VA, VB_set, VA_set)
            % Return the voltage stored on the level-shift capacitor.
            %
            % If VA_set is omitted or empty, terminal A's live phi1 voltage
            % is used as the A-side set value.
            if nargin < 4 || isempty(VA_set)
                VA_set = VA;
            end

            delta = VB_set - VA_set;
        end

        function VB = predict_phi2_output(~, VA, stored_delta)
            VB = VA + stored_delta;
        end

        function [VB, stored_delta] = predict_cycle(obj, VA_phi1, VB_set, VA_phi2, VA_set)
            if nargin < 5
                VA_set = [];
            end

            stored_delta = obj.predict_phi1_delta(VA_phi1, VB_set, VA_set);
            VB = obj.predict_phi2_output(VA_phi2, stored_delta);
        end

        function timing = export_clock_timing(obj)
            timing = struct( ...
                'phi1', obj.phi1.export_timing(), ...
                'phi2', obj.phi2.export_timing());
        end
    end

    methods (Access = private)
        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            set_param(block_name + "/InitialDelta", 'Value', num2str(obj.initial_delta));
        end
    end

    methods (Static, Access = private)
        function validate_clock_phase(clock_phase, value_name)
            if ~isa(clock_phase, "ClockPhaseClass")
                error("SCLVShiftClass:invalidClockPhase", ...
                    "%s must be a ClockPhaseClass object.", value_name);
            end
        end

        function simulation_mode = validate_simulation_mode(simulation_mode)
            simulation_mode = lower(string(simulation_mode));
            if ~matches(simulation_mode, "event")
                error("SCLVShiftClass:invalidMode", ...
                    "SCLVShiftClass currently supports only ""event"" mode.");
            end
        end

        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0)
                error("SCLVShiftClass:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end

        function validate_finite_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value)
                error("SCLVShiftClass:invalidValue", ...
                    "%s must be a finite scalar.", value_name);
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
