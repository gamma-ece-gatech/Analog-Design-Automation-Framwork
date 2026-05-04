classdef ClkCompClass < SumFBClass
    % This is a subclass of SumFBClass for a clocked comparator cell.
    % Actual tp, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % NOTE: Always differential-to-single ended form. The first input port
    % represents the positive side.

    % Properties:
    %   tp [num]: propagation delay in seconds of slewing response
    %   Fs [num]: sampling frequency for CLK signal
    %   Vreset [num]: output value when the comparator is resetting (V)

    properties
        tp {mustBeNumeric} = 0
        Fs {mustBeNumeric} = Inf
    end

    properties (Hidden = true)
        Vreset {mustBeNumeric} = 0
    end

    methods    
        %% CLASS CONSTRUCTOR
        function comp = ClkCompClass(unique_name, tp_min, max_offset, expected_CL, differential, path) 
            % user may choose minimum specifications

            comp@SumFBClass(unique_name, {"+", "-"}, path);
            
            % sizing algorithms
            try
                sizing_chart = evaluate_clkComp_strongarm(tp_min, max_offset, expected_CL, comp.PDK); 
            catch
                sizing_chart = evaluate_clkComp_miyahara(tp_min, max_offset, expected_CL, comp.PDK); 
            end
            
            % get transfer function parameters
            VOH = sizing_chart.VOH;
            VOL = sizing_chart.VOL;
            rin = sizing_chart.Rin;
            rout = sizing_chart.Rout;
            cin = sizing_chart.Cin;
            cout = sizing_chart.Cout;
            tp = sizing_chart.tp;
            Vreset = sizing_chart.Vreset;

            % DEFINE TRANSFER FUNCTION
            % NOTE: For CompClass, the tf is just modeled as a delay/phase
            % shift.
            comp.tf.IODelay = [tp tp]; 
            
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Clocked Comparator', block_name);
            set_param(block_name, 'tp', sprintf("%0.2e", tp));
            set_param(block_name, 'Vreset', num2str(Vreset));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');

            % set Av's parameters
            comp.chart = sizing_chart;
        
            % modify properties
            comp.input_type = "voltage";
            comp.output_type = "digital";

            comp.Rin = [rin, rin];
            comp.Rout = rout;
            comp.Cin = [cin, cin];
            comp.Cout = cout;

            comp.inherent_Rin = [rin, rin];
            comp.inherent_Rout = rout;
            comp.inherent_Cin = [cin, cin];
            comp.inherent_Cout = cout;

            comp.tp = tp;
            comp.Vreset = Vreset;
            comp.VOH = VOH;
            comp.VOL = VOL;
            comp.differential = differential;
        end

        %% set model parameters
        function set_Fs(obj, Fs)
            % set the sampling frequency
            if isvalidpos(Fs)
                % modify simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, "Fs", num2str(Fs));
    
                % modify parameters
                obj.Fs = Fs;
            else
                error("Fs must be a positive and finite value!")
            end
        end

        function set_tp(obj, tp)
            % set the comparator delay
            if isvalidpos(tp)
                % modify tf function
                obj.tf.IODelay = [tp tp];
            
                % modify simulink block
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'tp', sprintf("%0.2e", tp));
    
                % modify parameters
                obj.tp = tp;
            else
                error("tp must be a positive and finite value!")
            end
        end

        %% modify set_VICM & set_VOCM
        % % Not always true for clocked comparators! Think of a flash ADC.
        % function set_VICM(obj, VICM, in_num)
        %     % set the input common-mode level
        %     obj.VICM(in_num) = VICM;
        % 
        %     % the two VICMs of the differential inputs must match
        %     other_num = (-1)*in_num + 3;
        %     set_VICM@SumClass(obj, VICM, other_num);
        % end
    end
end