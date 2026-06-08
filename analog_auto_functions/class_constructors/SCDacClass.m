classdef SCDacClass < SoftCellClass
    % Event-driven sampled-capacitor DAC behavioral block.
    %
    % This class represents a compact single-ended SC DAC that:
    %   1. samples with the top plate reset to vcm and all bottom plates at vin
    %   2. evaluates by reconnecting bit capacitors to vrefp/vrefn while the
    %      dummy capacitor remains tied to vcm
    %
    % The model uses event-driven top-plate charge conservation rather than
    % explicit switch-level transient waveforms.

    properties
        bit_caps {mustBeNumeric} = 1e-12
        vrefp {mustBeNumeric} = 1
        vrefn {mustBeNumeric} = -1
        vcm {mustBeNumeric} = 0
        dummy_cap {mustBeNumeric} = 0
        parasitic_cap {mustBeNumeric} = 0
        initial_sampled_input {mustBeNumeric} = 0
        simulation_mode string = "event"
        physical_cap_array {mustBeNumeric} = 1e-12
    end

    properties (Hidden = true)
        sample_phase = []
        redistribute_phase = []
        total_cap {mustBeNumeric} = 0
        normalized_weights = []
        chart = struct()
    end

    methods
        function obj = SCDacClass(unique_name, bit_caps, sample_phase, redistribute_phase, ...
                vrefp, vrefn, vcm, dummy_cap, parasitic_cap, initial_sampled_input, path, simulation_mode)

            if nargin < 5 || isempty(vrefp)
                vrefp = 1;
            end
            if nargin < 6 || isempty(vrefn)
                vrefn = -1;
            end
            if nargin < 7 || isempty(vcm)
                vcm = 0;
            end
            if nargin < 9 || isempty(parasitic_cap)
                parasitic_cap = 0;
            end
            if nargin < 10 || isempty(initial_sampled_input)
                initial_sampled_input = 0;
            end
            if nargin < 11 || isempty(path)
                path = "";
            end
            if nargin < 12 || isempty(simulation_mode)
                simulation_mode = "event";
            end

            SCDacClass.validate_clock_phase(sample_phase, "sample_phase");
            SCDacClass.validate_clock_phase(redistribute_phase, "redistribute_phase");
            bit_caps = SCDacClass.validate_bit_caps(bit_caps);
            if nargin < 8 || isempty(dummy_cap)
                dummy_cap = min(bit_caps);
            end
            SCDacClass.validate_nonnegative_scalar(dummy_cap, "dummy_cap");
            SCDacClass.validate_nonnegative_scalar(parasitic_cap, "parasitic_cap");
            simulation_mode = SCDacClass.validate_simulation_mode(simulation_mode);

            obj@SoftCellClass(unique_name, tf(1), path);

            obj.sample_phase = sample_phase;
            obj.redistribute_phase = redistribute_phase;
            obj.bit_caps = reshape(bit_caps, 1, []);
            obj.vrefp = vrefp;
            obj.vrefn = vrefn;
            obj.vcm = vcm;
            obj.dummy_cap = dummy_cap;
            obj.parasitic_cap = parasitic_cap;
            obj.initial_sampled_input = initial_sampled_input;
            obj.simulation_mode = simulation_mode;
            obj.is_netlistable = false;
            obj.real_sizing = false;

            obj.local_update_weights();

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/SC DAC', block_name);
                set_param(block_name, 'LinkStatus', 'none');
            end

            obj.chart = struct( ...
                'topology', "switched capacitor dac", ...
                'model_type', "behavioral only", ...
                'simulation_mode', simulation_mode, ...
                'bit_caps', obj.bit_caps, ...
                'physical_cap_array', obj.physical_cap_array, ...
                'normalized_weights', obj.normalized_weights, ...
                'vrefp', vrefp, ...
                'vrefn', vrefn, ...
                'vcm', vcm, ...
                'dummy_cap', dummy_cap, ...
                'parasitic_cap', parasitic_cap, ...
                'sample_phase', sample_phase.export_timing(), ...
                'redistribute_phase', redistribute_phase.export_timing());

            obj.local_update_block();
        end

        function nbits = get_nbits(obj)
            nbits = numel(obj.bit_caps);
        end

        function total_cap = get_total_cap(obj)
            total_cap = obj.total_cap;
        end

        function weights = get_normalized_weights(obj)
            weights = obj.normalized_weights;
        end

        function cap_array = get_physical_cap_array(obj)
            cap_array = obj.physical_cap_array;
        end

        function set_bit_caps(obj, bit_caps)
            obj.bit_caps = SCDacClass.validate_bit_caps(bit_caps);
            obj.local_update_weights();
            obj.chart.bit_caps = obj.bit_caps;
            obj.chart.physical_cap_array = obj.physical_cap_array;
            obj.chart.normalized_weights = obj.normalized_weights;
            obj.local_update_block();
        end

        function set_dummy_cap(obj, dummy_cap)
            SCDacClass.validate_nonnegative_scalar(dummy_cap, "dummy_cap");
            obj.dummy_cap = dummy_cap;
            obj.local_update_weights();
            obj.chart.dummy_cap = obj.dummy_cap;
            obj.chart.physical_cap_array = obj.physical_cap_array;
            obj.chart.normalized_weights = obj.normalized_weights;
            obj.local_update_block();
        end

        function sampled = predict_sampled_input(obj, vin)
            sampled = vin;
        end

        function vout = predict_output(obj, vin_sampled, code)
            bottom_voltages = obj.decode_bottom_plate_voltages(code);
            switched_charge = sum(obj.bit_caps .* bottom_voltages) + ...
                obj.dummy_cap * obj.vcm + obj.parasitic_cap * obj.vcm;
            vout = obj.vcm - vin_sampled + switched_charge / obj.total_cap;
        end

        function bottom_voltages = decode_bottom_plate_voltages(obj, code)
            nbits = obj.get_nbits();
            code_uint = uint32(max(round(code), 0));
            bottom_voltages = obj.vrefn * ones(1, nbits);

            % bit_caps(1) is treated as the MSB capacitor.
            for idx = 1:nbits
                bit_pos = nbits - idx + 1;
                if bitget(code_uint, bit_pos)
                    bottom_voltages(idx) = obj.vrefp;
                end
            end
        end
    end

    methods (Access = private)
        function local_update_weights(obj)
            obj.total_cap = sum(obj.bit_caps) + obj.dummy_cap + obj.parasitic_cap;
            if obj.total_cap <= 0
                error("SCDacClass:invalidTotalCap", ...
                    "The total DAC capacitance must be positive.");
            end
            obj.normalized_weights = obj.bit_caps / obj.total_cap;
            obj.physical_cap_array = obj.bit_caps;
            if obj.dummy_cap > 0
                obj.physical_cap_array = [obj.physical_cap_array, obj.dummy_cap];
            end
        end

        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            set_param(block_name + "/BitCaps", 'Value', mat2str(obj.bit_caps));
            set_param(block_name + "/VrefP", 'Value', num2str(obj.vrefp));
            set_param(block_name + "/VrefN", 'Value', num2str(obj.vrefn));
            set_param(block_name + "/VCM", 'Value', num2str(obj.vcm));
            set_param(block_name + "/DummyCap", 'Value', num2str(obj.dummy_cap));
            set_param(block_name + "/ParasiticCap", 'Value', num2str(obj.parasitic_cap));
            set_param(block_name + "/IC", 'Value', num2str(obj.initial_sampled_input));
        end
    end

    methods (Static)
        function bit_caps = binary_weighted_caps(nbits, unit_cap)
            SCDacClass.validate_positive_integer(nbits, "nbits");
            SCDacClass.validate_positive_scalar(unit_cap, "unit_cap");
            bit_caps = unit_cap * 2.^((nbits - 1):-1:0);
        end
    end

    methods (Static, Access = private)
        function validate_clock_phase(clock_phase, arg_name)
            if ~isa(clock_phase, "ClockPhaseClass")
                error("SCDacClass:invalidClockPhase", ...
                    "%s must be a ClockPhaseClass object.", arg_name);
            end
        end

        function simulation_mode = validate_simulation_mode(simulation_mode)
            simulation_mode = lower(string(simulation_mode));
            if ~matches(simulation_mode, "event")
                error("SCDacClass:invalidMode", ...
                    "SCDacClass currently supports only ""event"" mode.");
            end
        end

        function bit_caps = validate_bit_caps(bit_caps)
            if isempty(bit_caps) || ~isnumeric(bit_caps)
                error("SCDacClass:invalidBitCaps", ...
                    "bit_caps must be a nonempty numeric vector.");
            end
            bit_caps = reshape(bit_caps, 1, []);
            if any(~isfinite(bit_caps)) || any(bit_caps <= 0)
                error("SCDacClass:invalidBitCaps", ...
                    "All entries in bit_caps must be finite positive values.");
            end
        end

        function validate_nonnegative_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value < 0)
                error("SCDacClass:invalidValue", ...
                    "%s must be a finite nonnegative scalar.", value_name);
            end
        end

        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0)
                error("SCDacClass:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end

        function validate_positive_integer(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0) || (round(value) ~= value)
                error("SCDacClass:invalidValue", ...
                    "%s must be a finite positive integer.", value_name);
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
