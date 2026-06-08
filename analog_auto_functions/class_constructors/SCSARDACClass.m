classdef SCSARDACClass < SCDacClass
    % SAR-oriented sampled-capacitor DAC with independent three-state bits.
    %
    % Bit states are ordered MSB first and may be supplied as:
    %   - a character or string code such as "10x1"
    %   - a string vector such as ["1", "0", "x", "1"]
    %   - a numeric vector using 1 = VrefP, NaN = VCM, and 0 = VrefN

    properties
        unit_cap {mustBeNumeric} = 1e-12
        bit_weights {mustBeNumeric} = 1
    end

    properties (Hidden = true)
        dummy_tracks_unit_cap logical = false
    end

    methods
        function obj = SCSARDACClass(unique_name, nbits, unit_cap, sample_phase, redistribute_phase, ...
                vrefp, vrefn, vcm, dummy_cap, parasitic_cap, initial_sampled_input, path, ...
                simulation_mode, bit_weights)

            if nargin < 2 || isempty(nbits)
                nbits = 4;
            end
            if nargin < 3 || isempty(unit_cap)
                unit_cap = 1e-12;
            end
            if nargin < 6 || isempty(vrefp)
                vrefp = 1;
            end
            if nargin < 7 || isempty(vrefn)
                vrefn = -1;
            end
            if nargin < 8 || isempty(vcm)
                vcm = 0;
            end
            dummy_tracks_unit_cap = (nargin < 9) || isempty(dummy_cap);
            if dummy_tracks_unit_cap
                dummy_cap = unit_cap;
            end
            if nargin < 10 || isempty(parasitic_cap)
                parasitic_cap = 0;
            end
            if nargin < 11 || isempty(initial_sampled_input)
                initial_sampled_input = 0;
            end
            if nargin < 12 || isempty(path)
                path = "";
            end
            if nargin < 13 || isempty(simulation_mode)
                simulation_mode = "event";
            end
            if nargin < 14 || isempty(bit_weights)
                bit_weights = SCSARDACClass.binary_weights(nbits);
            end

            SCSARDACClass.validate_positive_integer(nbits, "nbits");
            SCSARDACClass.validate_positive_scalar(unit_cap, "unit_cap");
            bit_weights = SCSARDACClass.validate_bit_weights(bit_weights, nbits);
            bit_caps = unit_cap * bit_weights;

            obj@SCDacClass(unique_name, bit_caps, sample_phase, redistribute_phase, ...
                vrefp, vrefn, vcm, dummy_cap, parasitic_cap, initial_sampled_input, "", simulation_mode);

            obj.unit_cap = unit_cap;
            obj.bit_weights = bit_weights;
            obj.dummy_tracks_unit_cap = dummy_tracks_unit_cap;
            obj.path = string(path);

            if strlength(obj.path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = obj.path + "/" + unique_name;
                add_block('analog_soft_cells/SC SAR DAC', block_name);
                set_param(block_name, 'LinkStatus', 'none');
                obj.set_bit_weights(bit_weights);
            end

            obj.chart.topology = "sar switched capacitor dac";
            obj.chart.description = ...
                "Independent MSB-first bit states select VrefP, VCM, or VrefN.";
            obj.chart.unit_cap = unit_cap;
            obj.chart.bit_weights = bit_weights;
            obj.chart.default_dummy_cap = unit_cap;
            obj.chart.physical_cap_array = obj.get_physical_cap_array();
            obj.chart.simulink_state_encoding = "1 = VrefP, NaN = VCM, 0 = VrefN";
        end

        function set_bit_weights(obj, bit_weights)
            bit_weights = SCSARDACClass.validate_bit_weights(bit_weights, obj.get_nbits());
            obj.bit_weights = bit_weights;
            obj.set_bit_caps(obj.unit_cap * bit_weights);
            obj.chart.bit_weights = bit_weights;
            obj.chart.unit_cap = obj.unit_cap;
            obj.chart.physical_cap_array = obj.get_physical_cap_array();
        end

        function set_unit_cap(obj, unit_cap)
            SCSARDACClass.validate_positive_scalar(unit_cap, "unit_cap");
            obj.unit_cap = unit_cap;
            obj.set_bit_caps(unit_cap * obj.bit_weights);
            if obj.dummy_tracks_unit_cap
                obj.set_dummy_cap(unit_cap);
            end
            obj.chart.unit_cap = unit_cap;
            obj.chart.physical_cap_array = obj.get_physical_cap_array();
        end

        function bottom_voltages = decode_bit_states(obj, bit_states)
            states = SCSARDACClass.normalize_bit_states(bit_states, obj.get_nbits());
            bottom_voltages = obj.vcm * ones(1, obj.get_nbits());
            bottom_voltages(states == 1) = obj.vrefp;
            bottom_voltages(states == 0) = obj.vrefn;
        end

        function sampled = predict_sampled_input(obj, vin)
            sampled = (2 * obj.vcm) - vin;
        end

        function vout = predict_output(obj, vin_sampled, bit_states)
            vout = vin_sampled + obj.predict_reference_shift(bit_states);
        end

        function delta_v = predict_reference_shift(obj, bit_states)
            bottom_voltages = obj.decode_bit_states(bit_states);
            delta_v = sum(obj.bit_caps .* (bottom_voltages - obj.vcm)) / obj.get_total_cap();
        end
    end

    methods (Static)
        function weights = binary_weights(nbits)
            SCSARDACClass.validate_positive_integer(nbits, "nbits");
            weights = 2.^((nbits - 1):-1:0);
        end

        function states = simulink_states(bit_states, nbits)
            % Return the numeric vector accepted by the SC SAR DAC block.
            states = SCSARDACClass.normalize_bit_states(bit_states, nbits);
        end
    end

    methods (Static, Access = private)
        function bit_weights = validate_bit_weights(bit_weights, nbits)
            if isempty(bit_weights) || ~isnumeric(bit_weights)
                error("SCSARDACClass:invalidBitWeights", ...
                    "bit_weights must be a nonempty numeric vector.");
            end
            bit_weights = reshape(bit_weights, 1, []);
            if numel(bit_weights) ~= nbits
                error("SCSARDACClass:invalidBitWeights", ...
                    "bit_weights must contain one MSB-first weight per bit.");
            end
            if any(~isfinite(bit_weights)) || any(bit_weights <= 0)
                error("SCSARDACClass:invalidBitWeights", ...
                    "All bit_weights entries must be finite positive values.");
            end
        end

        function states = normalize_bit_states(bit_states, nbits)
            if ischar(bit_states)
                tokens = string(cellstr(reshape(bit_states, [], 1))).';
            elseif isstring(bit_states)
                if isscalar(bit_states) && strlength(bit_states) == nbits
                    tokens = string(cellstr(reshape(char(bit_states), [], 1))).';
                else
                    tokens = reshape(bit_states, 1, []);
                end
            elseif isnumeric(bit_states)
                states = reshape(double(bit_states), 1, []);
                if numel(states) ~= nbits || any(~(states == 0 | states == 1 | isnan(states)))
                    error("SCSARDACClass:invalidBitStates", ...
                        "Numeric bit states must use one MSB-first 1, NaN, or 0 entry per bit.");
                end
                return
            else
                error("SCSARDACClass:invalidBitStates", ...
                    "bit_states must be a character, string, or numeric vector.");
            end

            if numel(tokens) ~= nbits
                error("SCSARDACClass:invalidBitStates", ...
                    "bit_states must contain one MSB-first state per bit.");
            end

            tokens = lower(tokens);
            if any(~ismember(tokens, ["1", "x", "0"]))
                error("SCSARDACClass:invalidBitStates", ...
                    "String bit states must contain only ""1"", ""x"", or ""0"".");
            end

            states = nan(1, nbits);
            states(tokens == "1") = 1;
            states(tokens == "0") = 0;
        end

        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0)
                error("SCSARDACClass:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end

        function validate_positive_integer(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0) || (round(value) ~= value)
                error("SCSARDACClass:invalidValue", ...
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
