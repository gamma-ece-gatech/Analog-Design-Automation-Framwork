classdef SCSARAdcClass < SoftCellClass
    % Complete single-ended behavioral SAR ADC using SARLogicClass and SCSARDACClass.
    %
    % This class ties together:
    %   - N-phase SAR timing and bit trial scheduling
    %   - a three-state sampled-capacitor SAR DAC
    %   - an ideal comparator that resolves 1 when vtop >= vcm + offset

    properties
        nbits {mustBeNumeric} = 4
        comparator_offset {mustBeNumeric} = 0
    end

    properties (Hidden = true)
        logic
        dac
        chart = struct()
    end

    methods
        function obj = SCSARAdcClass(unique_name, nbits, unit_cap, Fs, sample_phase_count, ...
                N, vrefp, vrefn, vcm, dummy_cap, parasitic_cap, custom_phases, ...
                phase_nonoverlap, comparator_offset, path)

            if nargin < 2 || isempty(nbits)
                nbits = 4;
            end
            if nargin < 3 || isempty(unit_cap)
                unit_cap = 1e-12;
            end
            if nargin < 4 || isempty(Fs)
                Fs = 120e6;
            end
            if nargin < 5 || isempty(sample_phase_count)
                sample_phase_count = 2;
            end
            if nargin < 6 || isempty(N)
                N = nbits + 5;
            end
            if nargin < 7 || isempty(vrefp)
                vrefp = 1;
            end
            if nargin < 8 || isempty(vrefn)
                vrefn = -1;
            end
            if nargin < 9 || isempty(vcm)
                vcm = 0;
            end
            if nargin < 10 || isempty(dummy_cap)
                dummy_cap = unit_cap;
            end
            if nargin < 11 || isempty(parasitic_cap)
                parasitic_cap = 0;
            end
            if nargin < 12 || isempty(custom_phases)
                custom_phases = struct();
            end
            if nargin < 13 || isempty(phase_nonoverlap)
                phase_nonoverlap = 0.1;
            end
            if nargin < 14 || isempty(comparator_offset)
                comparator_offset = 0;
            end
            if nargin < 15 || isempty(path)
                path = "";
            end

            unique_name = string(unique_name);
            path = string(path);
            SCSARAdcClass.validate_positive_integer(nbits, "nbits");
            SCSARAdcClass.validate_positive_scalar(unit_cap, "unit_cap");
            SCSARAdcClass.validate_positive_scalar(Fs, "Fs");
            SCSARAdcClass.validate_finite_scalar(comparator_offset, "comparator_offset");

            obj@SoftCellClass(unique_name, tf(1), path);
            obj.nbits = nbits;
            obj.comparator_offset = comparator_offset;
            obj.is_netlistable = false;
            obj.real_sizing = false;

            logic_name = unique_name + "_logic";
            dac_name = unique_name + "_dac";
            obj.logic = SARLogicClass(logic_name, nbits, N, Fs, sample_phase_count, ...
                custom_phases, "", phase_nonoverlap);
            obj.dac = SCSARDACClass(dac_name, nbits, unit_cap, ...
                obj.logic.phase_clocks{1}, obj.logic.phase_clocks{obj.logic.redistribute_phase_index}, ...
                vrefp, vrefn, vcm, dummy_cap, parasitic_cap, 0, "", "event");

            obj.chart = struct( ...
                'topology', "complete single-ended behavioral sar adc", ...
                'description', "SAR logic, SAR DAC, and ideal comparator closed into one model.", ...
                'nbits', nbits, ...
                'Fs', Fs, ...
                'frame_rate', obj.logic.get_frame_rate(), ...
                'vrefp', vrefp, ...
                'vrefn', vrefn, ...
                'vcm', vcm, ...
                'comparator_offset', comparator_offset, ...
                'logic', obj.logic.chart, ...
                'dac', obj.dac.chart);
        end

        function cmp = compare(obj, vtop)
            SCSARAdcClass.validate_finite_scalar(vtop, "vtop");
            cmp = double(vtop > (obj.dac.vcm + obj.comparator_offset));
        end

        function result = predict_conversion(obj, vin)
            SCSARAdcClass.validate_finite_scalar(vin, "vin");

            vin_sampled = obj.dac.predict_sampled_input(vin);
            bit_states = nan(1, obj.nbits);
            trial_vtop = nan(1, obj.nbits);
            comparator_decisions = zeros(1, obj.nbits);
            vtop_before_first_compare = obj.dac.predict_output(vin_sampled, bit_states);
            trial_states = nan(1, obj.nbits);
            next_trial_state = double(vtop_before_first_compare <= (obj.dac.vcm + obj.comparator_offset));

            for idx = 1:obj.nbits
                trial_states(idx) = next_trial_state;
                bit_states(idx) = next_trial_state;
                trial_vtop(idx) = obj.dac.predict_output(vin_sampled, bit_states);
                comparator_decisions(idx) = obj.compare(trial_vtop(idx));
                if idx < obj.nbits
                    if comparator_decisions(idx) > 0.5
                        next_trial_state = 0;
                    else
                        next_trial_state = 1;
                    end
                end
            end

            schedule = obj.logic.predict_frame(comparator_decisions, trial_states);
            result = struct( ...
                'vin', vin, ...
                'vin_sampled', vin_sampled, ...
                'vtop_before_first_compare', vtop_before_first_compare, ...
                'trial_vtop', trial_vtop, ...
                'trial_states', trial_states, ...
                'comparator_decisions', comparator_decisions, ...
                'final_bit_states', schedule.final_bit_states, ...
                'result_bits', schedule.result_bits, ...
                'result_code', schedule.result_code, ...
                'phase_states', schedule.phase_states, ...
                'phase_results', schedule.phase_results);
        end

        function codes = predict_codes(obj, vin_values)
            if isempty(vin_values) || ~isnumeric(vin_values)
                error("SCSARAdcClass:invalidInput", ...
                    "vin_values must be a nonempty numeric vector.");
            end
            vin_values = reshape(vin_values, 1, []);
            if any(~isfinite(vin_values))
                error("SCSARAdcClass:invalidInput", ...
                    "All vin_values entries must be finite.");
            end

            codes = zeros(size(vin_values));
            for idx = 1:numel(vin_values)
                codes(idx) = obj.predict_conversion(vin_values(idx)).result_code;
            end
        end
    end

    methods (Static, Access = private)
        function validate_positive_integer(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || value <= 0 || round(value) ~= value
                error("SCSARAdcClass:invalidValue", ...
                    "%s must be a finite positive integer.", value_name);
            end
        end

        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || value <= 0
                error("SCSARAdcClass:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end

        function validate_finite_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value)
                error("SCSARAdcClass:invalidValue", ...
                    "%s must be a finite scalar.", value_name);
            end
        end
    end
end
