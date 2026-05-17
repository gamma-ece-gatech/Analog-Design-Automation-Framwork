classdef IdealintegIVClass < integIVClass
    % Lightweight ideal current-input integrator for behavioral-only modeling.
    % This class is intentionally not tied to synthesis or netlisting.

    properties
        Cint {mustBeNumeric} = 0
        Rout_ideal {mustBeNumeric} = Inf
        CL {mustBeNumeric} = 0
    end

    methods
        %% CLASS CONSTRUCTOR
        function obj = IdealintegIVClass(unique_name, Cint, Rout, CL, differential, path)
            if ~(isfinite(Cint) && (Cint > 0))
                error("Invalid Cint :(");
            end

            K = 1 / Cint;
            obj@integIVClass(unique_name, K, path);

            fnd = local_calculate_fnd(Rout, CL);

            % DEFINE TRANSFER FUNCTION
            if isfinite(fnd)
                s_fnd = fnd * 2 * pi;
                integ_tf = tf(K, [1 / s_fnd 1 0]);
            else
                integ_tf = tf(K, [1 0]);
            end
            integ_tf.InputName = unique_name + "_in";
            integ_tf.OutputName = unique_name + "_out";

            if isfinite(fnd)
                block_name = path + "/" + unique_name;
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'fnd', 'Value', num2str(fnd), 'Prompt', 'Non-dominant Pole (Hz)', 'Container', 'ParameterGroupVar');

                add_block('analog_soft_cells/Pole', block_name + "/Non-dominant Pole");
                set_param(block_name + "/Non-dominant Pole", 'p', 'fnd');
                delete_line(block_name, "Integ/1", "out1(t)/1");
                add_line(block_name, "Integ/1", "Non-dominant Pole/1");
                add_line(block_name, "Non-dominant Pole/1", "out1(t)/1");
                Simulink.BlockDiagram.arrangeSystem(block_name);
            end

            obj.chart = struct('topology', "ideal current-input integrator");
            obj.tf = integ_tf;
            obj.is_netlistable = false;
            obj.real_sizing = false;

            obj.Cint = Cint;
            obj.K = K;
            obj.Av = 1;
            obj.fnd = fnd;
            obj.differential = differential;

            obj.Rin = Inf;
            obj.Cin = 0;
            obj.Rout = Rout;
            obj.Cout = CL;

            obj.inherent_Rin = Inf;
            obj.inherent_Cin = 0;
            obj.inherent_Rout = Rout;
            obj.inherent_Cout = CL;

            obj.Rout_ideal = Rout;
            obj.CL = CL;
        end

        %% SET FUNCTIONS
        function set_Cint(obj, Cint)
            if ~(isfinite(Cint) && (Cint > 0))
                error("Invalid Cint :(");
            end

            obj.Cint = Cint;
            obj.set_K(1 / Cint);
        end

        function set_K(obj, K)
            if isvalid(K) && isfinite(K) && (K ~= 0)
                obj.tf.Numerator{1} = K;
                set_param(obj.path + "/" + obj.unique_name, 'K', num2str(K));
                obj.K = K;
                obj.Cint = 1 / K;
            else
                error("Invalid K :(");
            end
        end

        %% IDEAL INPUT: do not load upstream stages
        function load_Rin(~, ~, ~)
        end

        function load_Cin(~, ~, ~)
        end

        function modify_Rin(obj, ~, ~)
            obj.Rin = Inf;
        end

        function modify_Cin(obj, ~, ~)
            obj.Cin = 0;
        end

        %% keep convenience load properties in sync with SISO impedance state
        function modify_Rout(obj, Rout, varargin)
            modify_Rout@SISOCellClass(obj, Rout, varargin{:});
            obj.Rout_ideal = Rout;
            obj.local_update_fnd();
        end

        function modify_Cout(obj, Cout, varargin)
            modify_Cout@SISOCellClass(obj, Cout, varargin{:});
            obj.CL = Cout;
            obj.local_update_fnd();
        end

        function load_Cout(obj, Cp, varargin)
            load_Cout@SISOCellClass(obj, Cp, varargin{:});
            obj.CL = obj.Cout;
            obj.local_update_fnd();
        end
    end

    methods (Access = private)
        function local_update_fnd(obj)
            new_fnd = local_calculate_fnd(obj.Rout, obj.Cout);

            if isfinite(new_fnd)
                s_fnd = new_fnd * 2 * pi;
                obj.tf.Denominator{1} = [1 / s_fnd 1 0];
            else
                obj.tf.Denominator{1} = [1 0];
            end

            block_name = obj.path + "/" + obj.unique_name;
            if isfinite(obj.fnd)
                try
                    set_param(block_name, 'fnd', num2str(new_fnd));
                catch
                end
            end

            obj.fnd = new_fnd;
        end
    end
end

function fnd = local_calculate_fnd(Rout, CL)
    if isfinite(Rout) && (Rout > 0) && (CL > 0)
        fnd = 1 / (2 * pi * Rout * CL);
    else
        fnd = Inf;
    end
end
