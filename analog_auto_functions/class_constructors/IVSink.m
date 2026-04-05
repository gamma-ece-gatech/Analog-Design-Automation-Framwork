classdef IVSink < SinkClass
    % This is a subclass of SinkClass for probes of current or voltage type.

    % Properties:
    %   Rin [num]: input node resistance (Ohms)
    %   Cin [num]: input node capacitance (F)
    %   VICM [num]: input common-mode level (V)
    %   RL [num]: inherent loading resistance (Ohms)
    %   CL [num]: inherent loading capacitance (F)

    properties
        RL {mustBeNumeric} = Inf
        CL {mustBeNumeric} = 0
    end

    properties (Hidden = true)
        Rin {mustBeNumeric} = Inf
        Cin {mustBeNumeric} = 0

        VICM {mustBeNumeric} = NaN
    end

    methods   
        %% CLASS CONSTRUCTOR
        function obj = IVSink(unique_name, signal_type, Rload, Cload, differential, sys_path)
            % construct source cell (creates tf = 1 model)
            obj@SinkClass(unique_name, signal_type, sys_path);

            % create To Matlab block in Simulink
            block_name = sys_path + "/" + unique_name;
            add_block('analog_soft_cells/Current-Voltage Probe', block_name);  
            set_param(block_name, 'LinkStatus', 'none');
            set_param(block_name  + "/Probe", 'VariableName', unique_name);

            % set properties
            obj.Rin = Rload;
            obj.RL = Rload;
            obj.Cin = Cload;
            obj.CL = Cload;
            obj.differential = differential;
        end

        %% SET VICM
        function set_VICM(obj, VICM, ~)
            % set the input common-mode level of the sink
            % set DC level in simulink (if not differential)
            if ~obj.differential
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'DC', num2str(VICM));
            end
        
            obj.VICM = VICM;
        end

        function load_Rin(obj, Rp, ~)
            new_Rin = 1/((1/obj.Rin) + (1/Rp));
            obj.modify_Rin(new_Rin);
        end

        function load_Cin(obj, Cp, ~)
            new_Cin = obj.Cin + Cp;
            obj.modify_Cin(new_Cin);
        end

        function modify_Rin(obj, Rin, ~)
            % % if the signal is current type, and Rin is finite, calculate
            % % output voltage
            % 
            % if matches(obj.input_type, "current") && isfinite(Rin)
            %     % modify transfer function
            %     obj.tf.Numerator{1} = Rin;
            % 
            %     % modify simulink
            %     gain_name = obj.path + "/" + obj.unique_name + "/R";
            %     set_param(gain_name, 'Gain', num2str(Rin));
            % end

            obj.Rin = Rin;
        end

        function modify_Cin(obj, Cin, ~)
            obj.Cin = Cin;
        end

        function loading_Rin = get_Rin(obj, ~)
            loading_Rin = obj.Rin;
        end

        function loading_Cin = get_Cin(obj, ~)
            loading_Cin = obj.Cin;
        end
    end
end