classdef IdealQuantizerClass < SISOCellClass
    % Event-driven ideal ADC / quantizer triggered by a clock phase.
    %
    % The block samples the analog input on the active clock phase and
    % updates its digital-code output only at the end of that phase.

    properties
        nbits {mustBeNumeric} = 1
        vrefp {mustBeNumeric} = 1
        vrefn {mustBeNumeric} = -1
        initial_code {mustBeNumeric} = 0
        simulation_mode string = "event"
    end

    properties (Hidden = true)
        sample_phase = []
    end

    methods
        function obj = IdealQuantizerClass(unique_name, nbits, sample_phase, ...
                vrefp, vrefn, initial_code, path, simulation_mode)

            if nargin < 4 || isempty(vrefp)
                vrefp = 1;
            end
            if nargin < 5 || isempty(vrefn)
                vrefn = -1;
            end
            if nargin < 6 || isempty(initial_code)
                initial_code = 0;
            end
            if nargin < 7 || isempty(path)
                path = "";
            end
            if nargin < 8 || isempty(simulation_mode)
                simulation_mode = "event";
            end

            nbits = IdealQuantizerClass.validate_positive_integer(nbits, "nbits");
            IdealQuantizerClass.validate_clock_phase(sample_phase, "sample_phase");
            IdealQuantizerClass.validate_ref_range(vrefp, vrefn);
            simulation_mode = IdealQuantizerClass.validate_simulation_mode(simulation_mode);
            initial_code = IdealQuantizerClass.validate_code(initial_code, nbits, "initial_code");

            obj@SISOCellClass(unique_name, tf(1), path);

            obj.nbits = nbits;
            obj.sample_phase = sample_phase;
            obj.vrefp = vrefp;
            obj.vrefn = vrefn;
            obj.initial_code = initial_code;
            obj.simulation_mode = simulation_mode;
            obj.is_netlistable = false;
            obj.real_sizing = false;

            obj.input_type = "voltage";
            obj.output_type = "digital";
            obj.Rin = Inf;
            obj.Cin = 0;
            obj.Rout = 0;
            obj.Cout = 0;
            obj.inherent_Rin = Inf;
            obj.inherent_Cin = 0;
            obj.inherent_Rout = 0;
            obj.inherent_Cout = 0;
            obj.VICM = (vrefp + vrefn) / 2;
            obj.VOCM = (2^nbits - 1) / 2;

            obj.chart = struct( ...
                'topology', "ideal quantizer", ...
                'description', "Samples an analog input on a clock edge and outputs the held ideal ADC code.", ...
                'nbits', nbits, ...
                'nlevels', obj.get_nlevels(), ...
                'lsb', obj.get_lsb(), ...
                'vrefp', vrefp, ...
                'vrefn', vrefn, ...
                'initial_code', initial_code, ...
                'simulation_mode', simulation_mode, ...
                'sample_phase', sample_phase.export_timing());

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/Ideal Quantizer', block_name);
                set_param(block_name, 'LinkStatus', 'none');
                obj.local_update_block();
            end
        end

        function nlevels = get_nlevels(obj)
            nlevels = 2^obj.nbits;
        end

        function lsb = get_lsb(obj)
            lsb = (obj.vrefp - obj.vrefn) / obj.get_nlevels();
        end

        function code = predict_code(obj, vin)
            IdealQuantizerClass.validate_finite_scalar(vin, "vin");

            normalized = (vin - obj.vrefn) / obj.get_lsb();
            code = floor(normalized);
            code = min(max(code, 0), obj.get_nlevels() - 1);
        end

        function code = predict_output(obj, vin, ~)
            code = obj.predict_code(vin);
        end
    end

    methods (Access = private)
        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            set_param(block_name + "/NBits", 'Value', num2str(obj.nbits));
            set_param(block_name + "/VrefP", 'Value', num2str(obj.vrefp));
            set_param(block_name + "/VrefN", 'Value', num2str(obj.vrefn));
            set_param(block_name + "/IC", 'Value', num2str(obj.initial_code));
        end
    end

    methods (Static, Access = private)
        function validate_clock_phase(clock_phase, arg_name)
            if ~isa(clock_phase, "ClockPhaseClass")
                error("IdealQuantizerClass:invalidClockPhase", ...
                    "%s must be a ClockPhaseClass object.", arg_name);
            end
        end

        function simulation_mode = validate_simulation_mode(simulation_mode)
            simulation_mode = lower(string(simulation_mode));
            if ~matches(simulation_mode, "event")
                error("IdealQuantizerClass:invalidMode", ...
                    "IdealQuantizerClass currently supports only ""event"" mode.");
            end
        end

        function validate_ref_range(vrefp, vrefn)
            IdealQuantizerClass.validate_finite_scalar(vrefp, "vrefp");
            IdealQuantizerClass.validate_finite_scalar(vrefn, "vrefn");
            if ~(vrefp > vrefn)
                error("IdealQuantizerClass:invalidRefs", ...
                    "vrefp must be greater than vrefn.");
            end
        end

        function value = validate_positive_integer(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0) || (round(value) ~= value)
                error("IdealQuantizerClass:invalidValue", ...
                    "%s must be a finite positive integer.", value_name);
            end
        end

        function value = validate_code(value, nbits, value_name)
            IdealQuantizerClass.validate_finite_scalar(value, value_name);
            value = round(value);
            max_code = 2^nbits - 1;
            if (value < 0) || (value > max_code)
                error("IdealQuantizerClass:invalidCode", ...
                    "%s must be between 0 and %d.", value_name, max_code);
            end
        end

        function validate_finite_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value)
                error("IdealQuantizerClass:invalidValue", ...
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
