classdef NortonClass < SISOCellClass
    % This is a behavioral Thevenin-to-Norton conversion soft cell.
    % It accepts a voltage-domain input and emits a current-domain output.
    % The upstream stage's output resistance is treated as the Norton
    % resistance, and the output current gain is the reciprocal of that
    % resistance.

    properties
        Gm {mustBeNumeric} = 1
    end

    properties (Hidden = true)
        Rn {mustBeNumeric} = 1
        source_Rout {mustBeNumeric} = 1
    end

    methods
        %% CLASS CONSTRUCTOR
        function obj = NortonClass(unique_name, path)
            base_tf = tf(1);
            base_tf.InputName = unique_name + "_in";
            base_tf.OutputName = unique_name + "_out";
            obj@SISOCellClass(unique_name, base_tf, path);

            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/NortonClass', block_name);
            set_param(block_name, 'Gm', '1');
            set_param(block_name, 'LinkStatus', 'none');

            obj.tf = base_tf;
            obj.input_type = "voltage";
            obj.output_type = "current";
            obj.queries_upstream_output_impedance = true;

            % Voltage-node loading should be handled in the upstream block,
            % so this adapter presents an open input.
            obj.Rin = Inf;
            obj.Cin = 0;

            % Current-side loading should be handled in the downstream
            % block, so Rout is the propagated Norton resistance rather
            % than a loaded equivalent.
            obj.Rout = 1;
            obj.Cout = 0;

            obj.inherent_Rin = Inf;
            obj.inherent_Cin = 0;
            obj.inherent_Rout = 1;
            obj.inherent_Cout = 0;

            obj.set_norton_resistance(1);
        end

        %% GET IMPEDANCES
        function loading_Rin = get_Rin(~, ~)
            loading_Rin = Inf;
        end

        function loading_Cin = get_Cin(~, ~)
            loading_Cin = 0;
        end

        %% LOAD NODE IMPEDANCES
        function load_Rin(obj, Rp, ~)
            if isfinite(Rp)
                obj.source_Rout = Rp;
                obj.set_norton_resistance(Rp);
            end
        end

        function modify_Rin(obj, Rin, ~)
            if isfinite(Rin)
                obj.source_Rout = Rin;
                obj.set_norton_resistance(Rin);
            end
        end

        function load_Cin(~, ~, ~)
            % Intentionally ignored; voltage-node loading is modeled in the
            % upstream block.
        end

        function modify_Cin(~, ~, ~)
            % Intentionally ignored for the same reason as load_Cin().
        end

        function load_Rout(~, ~, ~)
            % Intentionally ignored; current-type loading effects belong in
            % the downstream receiving block.
        end

        function modify_Rout(~, ~, ~)
            % Intentionally ignored for the same reason as load_Rout().
        end

        function load_Cout(~, ~, ~)
            % Intentionally ignored; any current-output loading convention
            % should be handled by the downstream block.
        end

        function modify_Cout(~, ~, ~)
            % Intentionally ignored for the same reason as load_Cout().
        end

        %% SET FUNCTIONS
        function set_Gm(obj, Gm)
            if isfinite(Gm) && (Gm > 0)
                obj.tf.Numerator{1} = Gm;

                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Gm', num2str(Gm));

                obj.Gm = Gm;
            else
                error("Invalid Norton transconductance :(");
            end
        end
    end

    methods (Hidden = true)
        function set_norton_resistance(obj, Rn)
            obj.Rn = Rn;
            obj.Rout = Rn;
            obj.set_Gm(1/Rn);
        end
    end
end
