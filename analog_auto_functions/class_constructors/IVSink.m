classdef IVSink < SinkClass
    % This is a subclass of SinkClass for probes of current or voltage type.
    % Additionally defines:
    %   1) input impedance
    %   2) input common-mode level (if defined)
    %   3) inherent load capacitance

    properties
        Rin {mustBeNumeric} = Inf
        Cin {mustBeNumeric} = 0
        VICM {mustBeNumeric} = NaN
        CL {mustBeNumeric} = 0
    end

    methods   
        %% CLASS CONSTRUCTOR
        function obj = IVSink(unique_name, signal_type, Cload, differential, sys_path)
            % construct source cell (creates tf = 1 model)
            obj@SinkClass(unique_name, signal_type, sys_path);

            % create To Matlab block in Simulink
            block_name = sys_path + "/" + unique_name;
            add_block('analog_soft_cells/Current-Voltage Probe', block_name);  
            set_param(block_name, 'LinkStatus', 'none');
            set_param(block_name  + "/Probe", 'VariableName', unique_name);

            % can add RL as an input later to define Rin

            % set properties
            obj.Rin = Inf;
            obj.differential = differential;
            obj.Cin = Cload;
            obj.CL = Cload;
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