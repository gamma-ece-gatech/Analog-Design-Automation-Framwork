classdef IdealAvClass < AvClass
    % Lightweight ideal voltage-gain cell for behavioral-only modeling.
    % This class is intentionally not tied to synthesis or netlisting.

    properties
        Rout_ideal {mustBeNumeric} = Inf
        CL {mustBeNumeric} = 0
    end

    methods
        %% CLASS CONSTRUCTOR
        function Av = IdealAvClass(unique_name, gain, Rout, CL, differential, path)
            Av@AvClass(unique_name, path);

            % DEFINE TRANSFER FUNCTION
            Av_tf = tf(gain);
            Av_tf.InputName = unique_name + "_in";
            Av_tf.OutputName = unique_name + "_out";

            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Voltage Gain', block_name);
            set_param(block_name, 'Av', num2str(gain));
            set_param(block_name, 'LinkStatus', 'none');

            % set parameters
            Av.chart = struct('topology', "ideal voltage gain");
            Av.tf = Av_tf;
            Av.is_netlistable = false;
            Av.real_sizing = false;

            % modify properties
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
        end

        %% keep convenience load properties in sync with SISO impedance state
        function modify_Rout(obj, Rout, varargin)
            modify_Rout@SISOCellClass(obj, Rout, varargin{:});
            obj.Rout_ideal = Rout;
        end

        function modify_Cout(obj, Cout, varargin)
            modify_Cout@SISOCellClass(obj, Cout, varargin{:});
            obj.CL = Cout;
        end
    end
end
