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

        %% IMPEDANCE LOADING FUNCTIONS
        function load_Rin(obj, Rp, ~)
            if isfinite(Rp)
                % calculate new Rin
                new_Rin = 1/((1/obj.Rin) + (1/Rp));
    
                % update Rin
                obj.modify_Rin(new_Rin);
            end
        end

        function load_Cin(obj, Cp, ~)
            if (Cp > 0)
                % calculate new Cin
                new_Cin = obj.Cin + Cp;
    
                % update Cin
                obj.modify_Cin(new_Cin);
            end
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

        % reloading functions
        function reload_Rin(obj, new_Rin)
            % after updating the soft cell's input impedance
            % now, reload output of all cells that this cell feeds to keep
            % node impedances consistent
            src = obj.src_blocks{1};
            if ~isempty(src.block)
                src_cell = src.block{1};
                try
                    src_cell.modify_Rout(new_Rin, src.port);
                catch
                    % calculate new Rout_par from new_Rin
                    new_Rout_par = extract_parallel(src_cell.inherent_Rout(src.port), new_Rin);
                    src_cell.modify_Rout_par(new_Rout_par, src.port);
                end
            end
        end

        function reload_Cin(obj, new_Cin)
            % after updating the soft cell's input impedance
            % now, reload output of all cells that this cell feeds to keep
            % node impedances consistent
            src = obj.src_blocks{1};
            if ~isempty(src.block)
                src_cell = src.block{1};
                try
                    src_cell.modify_Cout(new_Cin, src.port);
                catch
                    new_Cout_par = new_Cin - obj.inherent_Cin(src.port);
                    src_cell.modify_Cout_par(new_Cout_par, src.port);
                end
            end
        end
    end
end