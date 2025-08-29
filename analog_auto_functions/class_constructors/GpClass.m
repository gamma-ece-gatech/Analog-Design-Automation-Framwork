classdef GpClass < SumFBClass
    % This is a subclass of SumFBClass for a tunable impedance cell.
    % Actual parameters are determined by sizing possibilities using
    % Cadence design charts. The smallest device that meets specifications
    % is chosen for the design.

    % Properties:
    %   Ai [num array]: DC current gain from each input to the system output
    %   BW [num]: bandwidth / output pole (Hz)
    %   zby [num]: bypass zero (Hz)
    %   Gpo [num]: device transconductance (S)
    %   Rpo [num]: device inherent output resistance / rds (Ohms)

    properties
        Ai {mustBeNumeric} = [0, 0] % current gain
        BW {mustBeNumeric} = Inf % output pole / bandwidth
        zby {mustBeNumeric} = Inf % bypass zero from cgd
        Gpo {mustBeNumeric} = 0 % gm
        Rpo {mustBeNumeric} = Inf % rds
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Gp = GpClass(unique_name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, path)
            % create sumblk expression
            in1_route = unique_name + "_in1";
            in2_route = unique_name + "_in2";
            out_route = unique_name + "_out";
            sumblk_expression = out_route + " = " + in1_route + " - " + in2_route;
            sum_tf = sumblk(sumblk_expression);

            Gp@SumFBClass(unique_name, sum_tf, "-", path);
            Gp.expression = sumblk_expression;

            % size like a two-stage op-amp
            [possible, sizing_chart] = evaluate_Gp_PMOS_Sp(vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, Gp.PDK);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No Gp cell generated!");
            end

            % get transfer function parameters
            rin1 = sizing_chart.Rin1;
            rin2 = sizing_chart.Rin2;
            rout = sizing_chart.Rout;
            cin1 = sizing_chart.Cin1;
            cin2 = sizing_chart.Cin2;
            cout = sizing_chart.Cout;
            Gpo = sizing_chart.Gpo;
            Rpo = sizing_chart.Rpo;
            zby = sizing_chart.zby;

            % calculate BW
            % BW = 1/2/pi/cout/Rout;

            % calculate DC voltage gain
            Ai1 = -Gpo;
            Ai2 = (1 + Gpo*Rpo)/Rpo;

            % DEFINE TRANSFER FUNCTION
            Gp.tf.Numerator{1} = Ai1.*[1/(zby*2*pi) 1];
            Gp.tf.Numerator{2} = Ai2;
            % Gp.tf.Denominator{1} = [1/(BW*2*pi) 1];
            % Gp.tf.Denominator{2} = [1/(BW*2*pi) 1];
        
            % name tf model input and output uniquely
            Gp.tf.InputName{1} = char(in1_route);
            Gp.tf.InputName{2} = char(in2_route);
            Gp.tf.OutputName = char(out_route);          
            
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Tunable Transconductance', block_name);
            set_param(block_name, 'Ai1', num2str(Ai1));
            set_param(block_name, 'Ai2', num2str(Ai2));
            % set_param(block_name, 'BW', num2str(BW));
            set_param(block_name, 'zby', num2str(zby));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');

            % set Gp's parameters
            Gp.chart = sizing_chart;
        
            % modify properties
            Gp.input_type =  "voltage";
            Gp.output_type = "current";
            Gp.operation{1} = "-"; % always subtraction

            Gp.Rin = [rin1, rin2];
            Gp.Rout = rout;
            Gp.Cin = [cin1, cin2];
            Gp.Cout = cout;

            Gp.inherent_Rin = [rin1, rin2];
            Gp.inherent_Rout = rout;
            Gp.inherent_Cin = [cin1, cin2];
            Gp.inherent_Cout = cout;

            Gp.Ai = [Ai1, Ai2];
            % Gp.BW = BW;
            Gp.zby = zby;
            Gp.Gpo = Gpo;
            Gp.Rpo = Rpo;

            % set headroom limits
            Gp.VOH = sizing_chart.VOH;
            Gp.VOL = sizing_chart.VOL;
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            new_Rout = eval_parallel([obj.Rout, Rp]);
            obj.modify_Rout(new_Rout);
        end

        function load_Rin(obj, Rp, in_num)
            % load parasitic Rp to input node
            new_Rin = eval_parallel([obj.Rin(in_num), Rp]);
            obj.modify_Rin(new_Rin, in_num);
        end

        function load_Cin(obj, Cp, in_num)
            % load parasitic Cp to input node            
            new_Cin = obj.Cin(in_num) + Cp;
            obj.modify_Cin(new_Cin, in_num);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node

            % calculate new Cout
            new_Cout = obj.Cout + Cp;

            if (obj.BW == Inf) && ~obj.unload_flag
                % calculate output pole
                s_BW = 1/obj.Rout/new_Cout; 
                new_BW = s_BW/2/pi; % calculate output pole in Hz/s

                % modifies the transfer function
                obj.tf.Denominator{1} = [1/s_BW 1];
                obj.tf.Denominator{2} = [1/s_BW 1];

                % add loading pole to Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % add BW as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(new_BW), 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');

                % add pole to Simulink model
                add_block('analog_soft_cells/Pole', block_name + "/Bandwidth");
                set_param(block_name + "/Bandwidth", 'p', 'BW');
                
                % route pole block
                delete_line(block_name, "Main Sum/1", "out1(t)/1");
                add_line(block_name, "Main Sum/1", "Bandwidth/1");
                add_line(block_name, "Bandwidth/1", "out1(t)/1");

                Simulink.BlockDiagram.arrangeSystem(block_name);

                % modify property
                obj.BW = new_BW;
                obj.Cout = new_Cout;
            else
                obj.modify_Cout(new_Cout);
            end
        end

        function unload_Cout(obj, ~)
            % remove output pole if we are following this stage with
            % integrator cell

            % remove BW if it exists
            if obj.BW ~= Inf
                % return tf model to original form
                obj.tf.Denominator{1} = 1;
                obj.tf.Denominator{2} = 1;

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('BW');

                % reroute after removing pole block
                delete_line(block_name, "Main Sum/1", "Bandwidth/1");
                delete_line(block_name, "Bandwidth/1", "out1(t)/1");
                delete_block(block_name + "/Bandwidth");
                add_line(block_name, "Main Sum/1", "out1(t)/1");
                Simulink.BlockDiagram.arrangeSystem(block_name);      

                % reset property
                obj.BW = Inf;
            end            

            % set unload_flag = 1
            obj.unload_flag = 1;
        end
            
        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            if (Rout ~= Inf) && (Rout ~= obj.Rout)
          
                % update BW
                if obj.BW ~= Inf
                    % calculate new output pole
                    s_BW = 1/Rout/obj.Cout;
                    new_BW = s_BW/2/pi;

                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'BW', num2str(new_BW));

                    % update tf function
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
                    obj.tf.Denominator{2} = [(1/s_BW) 1];

                    % modify property
                    obj.BW = new_BW;
                end

                % modify properties
                obj.Rout = Rout;
            end
        end

        function modify_Rin(obj, Rin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Rin(in_num) = Rin;
        end

        function modify_Cin(obj, Cin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Cin(in_num) = Cin;
        end

        function modify_Cout(obj, Cout, ~)
            % Cout = obj.Cout + Cload;

            % modify output pole if it exists
            if obj.BW ~= Inf
                % calculate output pole
                s_BW = 1/obj.Rout/Cout; 
                new_BW = s_BW/2/pi; % calculate output pole in Hz/s

                % update tf function
                obj.tf.Denominator{1} = [(1/s_BW) 1];
                obj.tf.Denominator{2} = [(1/s_BW) 1];

                % update simulink parameter
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'BW', num2str(new_BW));

                % modify property
                obj.BW = new_BW;
            end

            % modify properties
            obj.Cout = Cout;
        end

        %% modify set_VICM to finish calculating other VICM
        function set_VICM(obj, VICM, in_num)
            % set the input common-mode level
            set_VICM@SumClass(obj, VICM, in_num);
            if in_num == 1
                set_VICM@SumClass(obj, VICM + obj.chart.VGS, 2);
            elseif in_num == 2
                set_VICM@SumClass(obj, VICM - obj.chart.VGS, 1);
            end
        end
    end
end