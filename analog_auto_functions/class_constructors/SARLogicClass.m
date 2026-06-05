classdef SARLogicClass < SoftCellClass
    % Three-layer behavioral SAR controller and nonoverlapping phase scheduler.
    %
    % Layer 1 creates N one-hot nonoverlapping phases at a master phase-slot
    % rate Fs. Each individual phase repeats at Fs/N.
    %
    % Layer 2 assigns phase roles:
    %   1:k                 sampling
    %   k+1                 initial all-X redistribution
    %   k+2:k+B+1           MSB-to-LSB bit trials and comparator clocks
    %   remaining phases    optional named custom phases or unused
    %
    % Layer 3 performs sign-following SAR trials, captures comparator
    % decisions, and feeds resolved states back to an
    % SCSARDACClass-compatible vector.

    properties
        B {mustBeNumeric} = 4
        N {mustBeNumeric} = 9
        Fs {mustBeNumeric} = 100e6
        sample_phase_count {mustBeNumeric} = 2
        phase_nonoverlap {mustBeNumeric} = 0.1
        custom_phases = struct()
    end

    properties (Hidden = true)
        sample_phase_indices = []
        redistribute_phase_index {mustBeNumeric} = 0
        trial_phase_indices = []
        custom_phase_names string = strings(1, 0)
        custom_phase_masks = []
        phase_clocks = {}
        chart = struct()
    end

    methods
        function obj = SARLogicClass(unique_name, B, N, Fs, sample_phase_count, ...
                custom_phases, path, phase_nonoverlap)

            if nargin < 2 || isempty(B)
                B = 4;
            end
            if nargin < 3 || isempty(N)
                N = B + 5;
            end
            if nargin < 4 || isempty(Fs)
                Fs = 100e6;
            end
            if nargin < 5 || isempty(sample_phase_count)
                sample_phase_count = 2;
            end
            if nargin < 6 || isempty(custom_phases)
                custom_phases = struct();
            end
            if nargin < 7 || isempty(path)
                path = "";
            end
            if nargin < 8 || isempty(phase_nonoverlap)
                phase_nonoverlap = 0.1;
            end

            unique_name = string(unique_name);
            path = string(path);
            SARLogicClass.validate_positive_integer(B, "B");
            SARLogicClass.validate_positive_integer(N, "N");
            SARLogicClass.validate_positive_scalar(Fs, "Fs");
            SARLogicClass.validate_positive_integer(sample_phase_count, "sample_phase_count");
            SARLogicClass.validate_fraction(phase_nonoverlap, "phase_nonoverlap");

            if N <= B + 4
                error("SARLogicClass:insufficientPhases", ...
                    "N must be greater than B + 4. Received N = %d and B = %d.", N, B);
            end

            reserved_end = sample_phase_count + B + 1;
            if reserved_end > N
                error("SARLogicClass:phaseCountMismatch", ...
                    "Sampling, redistribution, and bit trials require %d phases, but N is only %d.", ...
                    reserved_end, N);
            end

            [custom_phases, custom_names, custom_masks] = ...
                SARLogicClass.validate_custom_phases(custom_phases, N, reserved_end);

            obj@SoftCellClass(unique_name, tf(1), path);

            obj.B = B;
            obj.N = N;
            obj.Fs = Fs;
            obj.sample_phase_count = sample_phase_count;
            obj.phase_nonoverlap = phase_nonoverlap;
            obj.custom_phases = custom_phases;
            obj.sample_phase_indices = 1:sample_phase_count;
            obj.redistribute_phase_index = sample_phase_count + 1;
            obj.trial_phase_indices = (sample_phase_count + 2):reserved_end;
            obj.custom_phase_names = custom_names;
            obj.custom_phase_masks = custom_masks;
            obj.phase_clocks = obj.local_create_phase_clocks();
            obj.is_netlistable = false;
            obj.real_sizing = false;

            obj.chart = struct( ...
                'topology', "three-layer behavioral sar logic", ...
                'description', "N-phase scheduler, phase-role decoder, and SAR decision register.", ...
                'B', B, ...
                'N', N, ...
                'Fs', Fs, ...
                'frame_rate', obj.get_frame_rate(), ...
                'sample_phases', obj.sample_phase_indices, ...
                'redistribute_phase', obj.redistribute_phase_index, ...
                'trial_phases', obj.trial_phase_indices, ...
                'custom_phases', custom_phases, ...
                'unused_phases', obj.get_unused_phase_indices(), ...
                'phase_nonoverlap', phase_nonoverlap);

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/SAR Logic', block_name);
                set_param(block_name, 'LinkStatus', 'none');
                obj.local_update_block();
            end
        end

        function frame_rate = get_frame_rate(obj)
            frame_rate = obj.Fs / obj.N;
        end

        function clocks = get_phase_clocks(obj)
            clocks = obj.phase_clocks;
        end

        function names = get_custom_phase_names(obj)
            names = obj.custom_phase_names;
        end

        function indices = get_unused_phase_indices(obj)
            used = [obj.sample_phase_indices, obj.redistribute_phase_index, obj.trial_phase_indices];
            if ~isempty(obj.custom_phase_masks)
                used = [used, find(any(obj.custom_phase_masks > 0, 1))]; %#ok<AGROW>
            end
            indices = setdiff(1:obj.N, unique(used), 'stable');
        end

        function outputs = get_phase_outputs(obj, phase_index)
            SARLogicClass.validate_phase_index(phase_index, obj.N);
            phase_bank = zeros(1, obj.N);
            phase_bank(phase_index) = 1;

            custom = struct();
            for idx = 1:numel(obj.custom_phase_names)
                name = obj.custom_phase_names(idx);
                custom.(name) = logical(obj.custom_phase_masks(idx, phase_index));
            end

            trial_position = find(obj.trial_phase_indices == phase_index, 1);
            if isempty(trial_position)
                trial_bit = 0;
            else
                trial_bit = obj.B - trial_position + 1;
            end

            outputs = struct( ...
                'phase_index', phase_index, ...
                'phase_bank', phase_bank, ...
                'phi_s', ismember(phase_index, obj.sample_phase_indices), ...
                'phi_redistribute', phase_index == obj.redistribute_phase_index, ...
                'phi_comp', ~isempty(trial_position), ...
                'trial_bit', trial_bit, ...
                'custom', custom);
        end

        function frame = predict_frame(obj, comparator_decisions, trial_states)
            decisions = SARLogicClass.validate_decisions(comparator_decisions, obj.B);
            if nargin < 3 || isempty(trial_states)
                trial_states = nan(1, obj.B);
                next_trial_state = 0;
                for idx = 1:obj.B
                    trial_states(idx) = next_trial_state;
                    if idx < obj.B
                        if decisions(idx) > 0.5
                            next_trial_state = 0;
                        else
                            next_trial_state = 1;
                        end
                    end
                end
            end
            bit_states = nan(1, obj.B);
            result_code = nan(1, obj.B);
            phase_states = nan(obj.N, obj.B);
            phase_results = nan(obj.N, obj.B);

            for phase_index = 1:obj.N
                trial_position = find(obj.trial_phase_indices == phase_index, 1);
                if ~isempty(trial_position)
                    bit_states(trial_position) = trial_states(trial_position);
                    phase_states(phase_index, :) = bit_states;
                    result_code(trial_position) = trial_states(trial_position);
                    bit_states(trial_position) = trial_states(trial_position);
                    phase_results(phase_index, :) = result_code;
                elseif phase_index > obj.trial_phase_indices(end)
                    phase_states(phase_index, :) = bit_states;
                    phase_results(phase_index, :) = result_code;
                else
                    phase_states(phase_index, :) = bit_states;
                    phase_results(phase_index, :) = result_code;
                end
            end

            frame = struct( ...
                'phase_states', phase_states, ...
                'phase_results', phase_results, ...
                'final_bit_states', bit_states, ...
                'result_bits', result_code, ...
                'result_code', SARLogicClass.bits_to_code(result_code), ...
                'schedule', obj.chart);
        end
    end

    methods (Access = private)
        function clocks = local_create_phase_clocks(obj)
            clocks = cell(1, obj.N);
            frame_rate = obj.get_frame_rate();
            duty_cycle = 1 / obj.N;
            nonoverlap = obj.phase_nonoverlap / obj.N;
            for idx = 1:obj.N
                clocks{idx} = ClockPhaseClass("phi_" + string(idx), frame_rate, duty_cycle, ...
                    (idx - 1) / obj.N, nonoverlap);
            end
        end

        function local_update_block(obj)
            block_name = obj.get_block_path();
            custom_masks = obj.custom_phase_masks;
            if isempty(custom_masks)
                custom_masks = zeros(1, obj.N);
            end

            set_param(block_name + "/BitTemplate", 'Value', mat2str(zeros(1, obj.B)));
            set_param(block_name + "/PhaseTemplate", 'Value', mat2str(zeros(1, obj.N)));
            set_param(block_name + "/Fs", 'Value', num2str(obj.Fs, 16));
            set_param(block_name + "/SamplePhaseCount", 'Value', num2str(obj.sample_phase_count));
            set_param(block_name + "/PhaseNonoverlap", 'Value', num2str(obj.phase_nonoverlap, 16));
            set_param(block_name + "/Custom Phase Decode", 'Gain', mat2str(custom_masks));
        end
    end

    methods (Static, Access = private)
        function [custom_phases, names, masks] = validate_custom_phases(custom_phases, N, reserved_end)
            if ~isstruct(custom_phases) || ~isscalar(custom_phases)
                error("SARLogicClass:invalidCustomPhases", ...
                    "custom_phases must be a scalar struct of named phase-index vectors.");
            end

            names = string(fieldnames(custom_phases)).';
            masks = zeros(numel(names), N);
            assigned = [];

            for idx = 1:numel(names)
                name = names(idx);
                phases = custom_phases.(name);
                if isempty(phases) || ~isnumeric(phases)
                    error("SARLogicClass:invalidCustomPhases", ...
                        "Custom phase %s must contain at least one numeric phase index.", name);
                end
                phases = reshape(phases, 1, []);
                if any(~isfinite(phases)) || any(round(phases) ~= phases) || ...
                        any(phases < 1) || any(phases > N)
                    error("SARLogicClass:phaseCountMismatch", ...
                        "Custom phase %s contains an index outside 1:N.", name);
                end
                if any(phases <= reserved_end)
                    error("SARLogicClass:reservedPhaseConflict", ...
                        "Custom phase %s overlaps a sampling, redistribution, or trial phase.", name);
                end
                if numel(unique(phases)) ~= numel(phases) || any(ismember(phases, assigned))
                    error("SARLogicClass:duplicatePhaseAssignment", ...
                        "Each custom phase index may be assigned only once.");
                end

                custom_phases.(name) = phases;
                masks(idx, phases) = 1;
                assigned = [assigned, phases]; %#ok<AGROW>
            end
        end

        function decisions = validate_decisions(decisions, B)
            if ~isnumeric(decisions)
                error("SARLogicClass:invalidDecisions", ...
                    "comparator_decisions must be a numeric MSB-first vector.");
            end
            decisions = reshape(double(decisions), 1, []);
            if numel(decisions) ~= B || any(~(decisions == 0 | decisions == 1))
                error("SARLogicClass:invalidDecisions", ...
                    "comparator_decisions must contain exactly B binary decisions.");
            end
        end

        function code = bits_to_code(bits)
            code = sum(bits .* 2.^((numel(bits) - 1):-1:0));
        end

        function validate_phase_index(value, N)
            if ~isscalar(value) || ~isfinite(value) || round(value) ~= value || value < 1 || value > N
                error("SARLogicClass:phaseCountMismatch", ...
                    "phase_index must be an integer from 1 through N.");
            end
        end

        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || value <= 0
                error("SARLogicClass:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end

        function validate_positive_integer(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || value <= 0 || round(value) ~= value
                error("SARLogicClass:invalidValue", ...
                    "%s must be a finite positive integer.", value_name);
            end
        end

        function validate_fraction(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || value < 0 || value >= 1
                error("SARLogicClass:invalidValue", ...
                    "%s must be a finite scalar greater than or equal to zero and less than one.", value_name);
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
