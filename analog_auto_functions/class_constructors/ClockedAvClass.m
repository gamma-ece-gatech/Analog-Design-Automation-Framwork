classdef ClockedAvClass < AvClass
    % Behavioral voltage-gain cell that updates only on a clock edge.
    % The held output breaks direct feedthrough in sampled-data feedback paths.

    properties
        Rout_ideal {mustBeNumeric} = Inf
        CL {mustBeNumeric} = 0
        initial_output {mustBeNumeric} = 0
        trigger_edge string = "falling"
    end

    properties (Hidden = true)
        clock_phase = []
    end

    methods
        function Av = ClockedAvClass(unique_name, gain, Rout, CL, differential, clock_phase, path, initial_output, trigger_edge)
            if nargin < 6
                clock_phase = [];
            end
            if nargin < 7 || isempty(path)
                path = "";
            end
            if nargin < 8 || isempty(initial_output)
                initial_output = 0;
            end
            if nargin < 9 || isempty(trigger_edge)
                trigger_edge = "falling";
            end

            ClockedAvClass.validate_finite_scalar(initial_output, "initial_output");
            ClockedAvClass.validate_finite_scalar(gain, "gain");
            trigger_edge = ClockedAvClass.validate_trigger_edge(trigger_edge);

            Av@AvClass(unique_name, path);

            Av_tf = tf(gain);
            Av_tf.InputName = unique_name + "_in";
            Av_tf.OutputName = unique_name + "_out";

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/Clocked Voltage Gain', block_name);
                set_param(block_name, 'LinkStatus', 'none');
            end

            Av.chart = struct('topology', "clocked ideal voltage gain", ...
                'model_type', "behavioral only", ...
                'gain', gain, ...
                'initial_output', initial_output, ...
                'trigger_edge', trigger_edge);
            if isa(clock_phase, "ClockPhaseClass")
                Av.chart.clock_phase = clock_phase.export_timing();
            end
            Av.tf = Av_tf;
            Av.is_netlistable = false;
            Av.real_sizing = false;

            Av.input_type = "voltage";
            Av.output_type = "voltage";

            Av.Rin = Inf;
            Av.Cin = 0;
            Av.Rout = Rout;
            Av.Cout = CL;

            Av.inherent_Rin = Inf;
            Av.inherent_Cin = 0;
            Av.inherent_Rout = Rout;
            Av.inherent_Cout = CL;

            Av.Av = gain;
            Av.Rout_ideal = Rout;
            Av.CL = CL;
            Av.differential = differential;
            Av.clock_phase = clock_phase;
            Av.initial_output = initial_output;
            Av.trigger_edge = trigger_edge;

            Av.local_update_block();
        end

        function set_Av(obj, Av)
            ClockedAvClass.validate_finite_scalar(Av, "Av");
            obj.tf.Numerator{1} = Av;
            obj.Av = Av;
            obj.chart.gain = Av;
            obj.local_update_block();
        end

        function set_initial_output(obj, initial_output)
            ClockedAvClass.validate_finite_scalar(initial_output, "initial_output");
            obj.initial_output = initial_output;
            obj.chart.initial_output = initial_output;
            obj.local_update_block();
        end

        function set_trigger_edge(obj, trigger_edge)
            trigger_edge = ClockedAvClass.validate_trigger_edge(trigger_edge);
            obj.trigger_edge = trigger_edge;
            obj.chart.trigger_edge = trigger_edge;
            obj.local_update_block();
        end

        function modify_Rout(obj, Rout, varargin)
            modify_Rout@SISOCellClass(obj, Rout, varargin{:});
            obj.Rout_ideal = Rout;
        end

        function modify_Cout(obj, Cout, varargin)
            modify_Cout@SISOCellClass(obj, Cout, varargin{:});
            obj.CL = Cout;
        end
    end

    methods (Access = private)
        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            set_param(block_name + "/Av", 'Value', num2str(obj.Av));
            set_param(block_name + "/IC", 'Value', num2str(obj.initial_output));
            set_param(block_name + "/HeldOutput", 'InitialCondition', num2str(obj.initial_output));
            set_param(block_name + "/TriggerEdgeCode", 'Value', num2str(obj.local_trigger_edge_code()));
        end

        function code = local_trigger_edge_code(obj)
            if obj.trigger_edge == "rising"
                code = 1;
            else
                code = 0;
            end
        end
    end

    methods (Static, Access = private)
        function validate_finite_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value)
                error("ClockedAvClass:invalidValue", ...
                    "%s must be a finite scalar.", value_name);
            end
        end

        function trigger_edge = validate_trigger_edge(trigger_edge)
            trigger_edge = lower(string(trigger_edge));
            if ~matches(trigger_edge, ["falling", "rising"])
                error("ClockedAvClass:invalidTriggerEdge", ...
                    "trigger_edge must be ""falling"" or ""rising"".");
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
