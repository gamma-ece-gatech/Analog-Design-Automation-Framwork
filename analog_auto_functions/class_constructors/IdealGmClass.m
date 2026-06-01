classdef IdealGmClass < SISOCellClass
    % Lightweight ideal transconductance cell for behavioral-only modeling.
    % This class is intentionally not tied to synthesis or netlisting.

    properties
        Gm {mustBeNumeric} = 0
        Rout_ideal {mustBeNumeric} = Inf
        CL {mustBeNumeric} = 0
    end

    properties (Hidden = true)
        BW {mustBeNumeric} = Inf
    end

    methods
        %% CLASS CONSTRUCTOR
        function obj = IdealGmClass(unique_name, Gm, Rout, CL, path)
            obj@SISOCellClass(unique_name, tf(1), path);

            BW = local_calculate_bw(Rout, CL);

            % DEFINE TRANSFER FUNCTION
            if isfinite(BW)
                s_BW = BW * 2 * pi;
                Gm_tf = tf(Gm, [(1 / s_BW) 1]);
            else
                Gm_tf = tf(Gm);
            end
            Gm_tf.InputName = unique_name + "_in";
            Gm_tf.OutputName = unique_name + "_out";

            % GENERATE SIMULINK MODEL
            if strlength(path) > 0
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/Transconductance', block_name);
                set_param(block_name, 'Gm', num2str(Gm));
                set_param(block_name, 'LinkStatus', 'none');

                if isfinite(BW)
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(BW), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');

                    add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                    set_param(block_name + "/Output Pole", 'p', 'BW');
                    delete_line(block_name, "Gm/1", "out1(t)/1");
                    add_line(block_name, "Gm/1", "Output Pole/1");
                    add_line(block_name, "Output Pole/1", "out1(t)/1");
                    Simulink.BlockDiagram.arrangeSystem(block_name);
                end
            end

            obj.chart = struct('topology', "ideal transconductance");
            obj.tf = Gm_tf;
            obj.is_netlistable = false;
            obj.real_sizing = false;

            obj.Gm = Gm;
            obj.Rout_ideal = Rout;
            obj.CL = CL;
            obj.BW = BW;

            obj.input_type = "voltage";
            obj.output_type = "current";

            obj.Rin = Inf;
            obj.Cin = 0;
            obj.Rout = Rout;
            obj.Cout = CL;

            obj.inherent_Rin = Inf;
            obj.inherent_Cin = 0;
            obj.inherent_Rout = Rout;
            obj.inherent_Cout = CL;
        end

        %% SET FUNCTIONS
        function set_Gm(obj, Gm)
            if isvalid(Gm)
                obj.tf.Numerator{1} = Gm;
                if strlength(obj.path) > 0
                    set_param(obj.path + "/" + obj.unique_name, 'Gm', num2str(Gm));
                end
                obj.Gm = Gm;
            else
                error("Invalid Gm :(");
            end
        end

        %% keep convenience load properties in sync with SISO impedance state
        function modify_Rout(obj, Rout, varargin)
            modify_Rout@SISOCellClass(obj, Rout, varargin{:});
            obj.Rout_ideal = Rout;
            obj.local_update_bw();
        end

        function modify_Cout(obj, Cout, varargin)
            modify_Cout@SISOCellClass(obj, Cout, varargin{:});
            obj.CL = Cout;
            obj.local_update_bw();
        end

        function load_Cout(obj, Cp, varargin)
            load_Cout@SISOCellClass(obj, Cp, varargin{:});
            obj.CL = obj.Cout;
            obj.local_update_bw();
        end
    end

    methods (Access = private)
        function local_update_bw(obj)
            new_BW = local_calculate_bw(obj.Rout, obj.Cout);

            if isfinite(new_BW)
                s_BW = new_BW * 2 * pi;
                obj.tf.Denominator{1} = [(1 / s_BW) 1];
            else
                obj.tf.Denominator{1} = 1;
            end

            block_name = obj.path + "/" + obj.unique_name;
            if strlength(obj.path) > 0 && isfinite(obj.BW)
                try
                    set_param(block_name, 'BW', num2str(new_BW));
                catch
                end
            end

            obj.BW = new_BW;
        end
    end
end

function BW = local_calculate_bw(Rout, CL)
    if isfinite(Rout) && (Rout > 0) && (CL > 0)
        BW = 1 / (2 * pi * Rout * CL);
    else
        BW = Inf;
    end
end
