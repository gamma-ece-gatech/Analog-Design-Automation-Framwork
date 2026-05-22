classdef TheveninClass < SISOCellClass
    % This is a behavioral Norton-to-Thevenin conversion soft cell.
    % It accepts a current-domain input and emits a voltage-domain output.
    % The upstream stage's output resistance is treated as the Thevenin
    % resistance, so series routing can hand a Norton-like current source
    % into a voltage-output stage without introducing an extra shunt load.

    properties
        Rm {mustBeNumeric} = 1
    end

    properties (Hidden = true)
        BW {mustBeNumeric} = Inf
        Rth {mustBeNumeric} = 1
        source_Rout {mustBeNumeric} = 1
        output_load_R {mustBeNumeric} = Inf
    end

    methods
        %% CLASS CONSTRUCTOR
        function obj = TheveninClass(unique_name, path)
            base_tf = tf(1);
            base_tf.InputName = unique_name + "_in";
            base_tf.OutputName = unique_name + "_out";
            obj@SISOCellClass(unique_name, base_tf, path);

            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/TheveninClass', block_name);
            set_param(block_name, 'Av', '1');
            set_param(block_name, 'LinkStatus', 'none');

            obj.tf = base_tf;
            obj.input_type = "current";
            obj.output_type = "voltage";
            obj.queries_upstream_output_impedance = true;

            % The input is intentionally open-circuit so upstream Rout is
            % propagated into this block instead of being shunted away.
            obj.Rin = Inf;
            obj.Cin = 0;

            obj.Rout = 1;
            obj.Cout = 0;

            obj.inherent_Rin = Inf;
            obj.inherent_Cin = 0;
            obj.inherent_Rout = 1;
            obj.inherent_Cout = 0;

            obj.set_thevenin_resistance(1);
        end

        %% GET IMPEDANCES
        function loading_Rin = get_Rin(~, ~)
            % Present an open input so the preceding current-output stage
            % is not additionally loaded by the Norton-to-Thevenin adapter.
            loading_Rin = Inf;
        end

        function loading_Cin = get_Cin(~, ~)
            % The downstream pole is modeled at this block's output using
            % the next stage's Cin, so this block does not load the
            % previous stage with extra Cin.
            loading_Cin = 0;
        end

        %% LOAD NODE IMPEDANCES
        function load_Rin(obj, Rp, ~)
            if isfinite(Rp)
                obj.source_Rout = Rp;
                obj.set_thevenin_resistance(Rp);
            end
        end

        function modify_Rin(obj, Rin, ~)
            if isfinite(Rin)
                obj.source_Rout = Rin;
                obj.set_thevenin_resistance(Rin);
            end
        end

        function load_Cin(~, ~, ~)
            % Intentionally ignored; input-side capacitance remains on the
            % Norton side, while this class models the Thevenin-side pole.
        end

        function modify_Cin(~, ~, ~)
            % Intentionally ignored for the same reason as load_Cin().
        end

        function load_Rout(obj, Rp, ~)
            if isfinite(Rp)
                obj.output_load_R = eval_parallel([obj.output_load_R, Rp]);
                obj.recompute_loaded_output();
                obj.reload_Rout(obj.Rout);
            end
        end

        function modify_Rout(obj, Rout, ~)
            if isfinite(Rout)
                obj.output_load_R = Rout;
                obj.recompute_loaded_output();
            else
                obj.output_load_R = Inf;
                obj.recompute_loaded_output();
            end
        end

        function load_Cout(obj, Cp, ~)
            if (Cp > 0)
                new_Cout = obj.Cout + Cp;
                obj.modify_Cout(new_Cout);
                obj.reload_Cout(new_Cout);
            end
        end

        function unload_Cout(obj, ~)
            if isfinite(obj.BW)
                obj.clear_output_pole();
            end

            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Cout(obj, Cout, ~)
            obj.Cout = Cout;

            if Cout > 0
                obj.set_BW(1/obj.Rout/Cout/2/pi);
            else
                obj.clear_output_pole();
            end
        end

        %% SET FUNCTIONS
        function set_Rm(obj, Rm)
            if isfinite(Rm) && (Rm > 0)
                obj.tf.Numerator{1} = Rm;

                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Av', num2str(Rm));

                obj.Rm = Rm;
            else
                error("Invalid Thevenin resistance :(");
            end
        end

        function set_BW(obj, BW)
            block_name = obj.path + "/" + obj.unique_name;

            if ~isvalidpos(BW)
                error("Invalid BW :(");
            end

            s_BW = BW*2*pi;
            obj.tf.Denominator{1} = [1/s_BW 1];

            if isinf(obj.BW)
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(BW), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');

                add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                set_param(block_name + "/Output Pole", 'p', 'BW');

                delete_line(block_name, "Av/1", "out1(t)/1");
                add_line(block_name, "Av/1", "Output Pole/1");
                add_line(block_name, "Output Pole/1", "out1(t)/1");

                Simulink.BlockDiagram.arrangeSystem(block_name);
            else
                set_param(block_name, 'BW', num2str(BW));
            end

            obj.BW = BW;
        end
    end

    methods (Hidden = true)
        function set_thevenin_resistance(obj, Rth)
            obj.Rth = Rth;
            obj.recompute_loaded_output();
        end

        function recompute_loaded_output(obj)
            if isfinite(obj.output_load_R)
                obj.Rout = eval_parallel([obj.Rth, obj.output_load_R]);
            else
                obj.Rout = obj.Rth;
            end

            % The port voltage is the loaded Thevenin voltage, so the
            % current-to-voltage gain seen by downstream blocks is the
            % effective loaded output resistance rather than the internal
            % open-circuit Thevenin resistance.
            obj.set_Rm(obj.Rout);

            if obj.Cout > 0
                obj.set_BW(1/obj.Rout/obj.Cout/2/pi);
            else
                obj.clear_output_pole();
            end
        end

        function clear_output_pole(obj)
            block_name = obj.path + "/" + obj.unique_name;

            obj.tf.Denominator{1} = 1;

            if isfinite(obj.BW)
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('BW');

                delete_line(block_name, "Av/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                delete_block(block_name + "/Output Pole");
                add_line(block_name, "Av/1", "out1(t)/1");

                Simulink.BlockDiagram.arrangeSystem(block_name);
            end

            obj.BW = Inf;
        end
    end
end
