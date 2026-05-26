classdef SampleCapClass < SISOCellClass
    % Behavioral sampled capacitor state holder for switched-capacitor flows.
    %
    % This class owns the stored capacitor voltage state. In event-driven
    % Simulink realizations, external link blocks provide candidate next
    % voltages and associated phase gates, while this block latches the
    % chosen value at the end of the enabled phase.

    properties
        Csample {mustBeNumeric} = 1e-12
        initial_voltage {mustBeNumeric} = 0
    end

    methods
        function obj = SampleCapClass(unique_name, Csample, initial_voltage, path)
            if nargin < 3 || isempty(initial_voltage)
                initial_voltage = 0;
            end
            if nargin < 4 || isempty(path)
                path = "";
            end

            SampleCapClass.validate_positive_scalar(Csample, "Csample");
            SampleCapClass.validate_finite_scalar(initial_voltage, "initial_voltage");

            obj@SISOCellClass(unique_name, tf(1), path);

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/Sample Cap', block_name);
                set_param(block_name, 'LinkStatus', 'none');
            end

            obj.chart = struct( ...
                'topology', "sample capacitor", ...
                'model_type', "behavioral only", ...
                'Csample', Csample, ...
                'initial_voltage', initial_voltage);

            obj.is_netlistable = false;
            obj.real_sizing = false;

            obj.input_type = "voltage";
            obj.output_type = "voltage";
            obj.Rin = Inf;
            obj.Cin = Csample;
            obj.Rout = Inf;
            obj.Cout = Csample;
            obj.inherent_Rin = Inf;
            obj.inherent_Cin = Csample;
            obj.inherent_Rout = Inf;
            obj.inherent_Cout = Csample;

            obj.Csample = Csample;
            obj.initial_voltage = initial_voltage;
            obj.VICM = initial_voltage;
            obj.VOCM = initial_voltage;

            obj.local_update_block();
        end

        function set_Csample(obj, Csample)
            SampleCapClass.validate_positive_scalar(Csample, "Csample");
            obj.Csample = Csample;
            obj.Cin = Csample;
            obj.Cout = Csample;
            obj.inherent_Cin = Csample;
            obj.inherent_Cout = Csample;
            obj.chart.Csample = Csample;
        end

        function set_initial_voltage(obj, initial_voltage)
            SampleCapClass.validate_finite_scalar(initial_voltage, "initial_voltage");
            obj.initial_voltage = initial_voltage;
            obj.chart.initial_voltage = initial_voltage;
            obj.VICM = initial_voltage;
            obj.VOCM = initial_voltage;
            obj.local_update_block();
        end
    end

    methods (Access = private)
        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            set_param(block_name + "/IC", 'Value', num2str(obj.initial_voltage));
        end
    end

    methods (Static, Access = private)
        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0)
                error("SampleCapClass:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end

        function validate_finite_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value)
                error("SampleCapClass:invalidValue", ...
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
