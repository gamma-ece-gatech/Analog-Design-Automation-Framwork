classdef SpClass < SumFBClass
    % This is a subclass of SumFBClass for a tunable conductance or voltage 
    % divider cell. Output type may be either current or voltage. 
    %
    % Actual parameters are determined by sizing possibilities using
    % Cadence design charts. The smallest device that meets specifications
    % is chosen for the design.

    % Properties:
    %   BW [num]: bandwidth / output pole (Hz)
    %   zby [num]: bypass zero (Hz)
    %   Gpo [num]: device transconductance (S)
    %   Rpo [num]: device inherent output resistance / rds (Ohms)

    properties
        BW {mustBeNumeric} = Inf % output pole / bandwidth
        zby {mustBeNumeric} = Inf % bypass zero from cgd
        Gpo {mustBeNumeric} = 0 % gm
        Rpo {mustBeNumeric} = Inf % rds
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Sp = SpClass(unique_name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, path)
            % create sumblk expression
            in1_route = unique_name + "_in1";
            in2_route = unique_name + "_in2";
            out_route = unique_name + "_out";
            sumblk_expression = out_route + " = " + in2_route + " - " + in1_route;
            sum_tf = sumblk(sumblk_expression);

            Sp@SumFBClass(unique_name, sum_tf, "-", path);
            Sp.expression = sumblk_expression;

            % size like a two-stage op-amp
            [possible, sizing_chart] = evaluate_Sp_PMOS(vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, Sp.PDK);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No Sp cell generated!");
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
        
            % name tf model input and output uniquely
            Sp.tf.InputName{1} = char(in1_route);
            Sp.tf.InputName{2} = char(in2_route);
            Sp.tf.OutputName = char(out_route);          
            
            % set Sp's parameters
            Sp.chart = sizing_chart;
        
            % modify properties
            Sp.input_type =  "voltage";
            Sp.operation{1} = "-"; % always subtraction

            Sp.Rin = [rin1, rin2];
            Sp.Rout = rout;
            Sp.Cin = [cin1, cin2];
            Sp.Cout = cout;

            Sp.inherent_Rin = [rin1, rin2];
            Sp.inherent_Rout = rout;
            Sp.inherent_Cin = [cin1, cin2];
            Sp.inherent_Cout = cout;

            % Sp.BW = BW;
            Sp.zby = zby;
            Sp.Gpo = Gpo;
            Sp.Rpo = Rpo;

            % set headroom limits
            Sp.VOH = sizing_chart.VOH;
            Sp.VOL = sizing_chart.VOL;
            Sp.differential = 0; % not used differentially
        end

        %% BACK-ANNOTATION
        function backannotate_inherent_Cin(obj, new_inherent_Cin, in_num)
            % updates the inherent Cin of this soft cell

            % calculate parasitic capacitance
            Cin_par = obj.Cin(in_num) - obj.inherent_Cin(in_num);

            % update new Cin
            new_Cin = new_inherent_Cin + Cin_par;
            obj.modify_Cin(new_Cin, in_num);

            % reload source of this soft cell
            obj.reload_inherent_Cin(in_num, new_Cin, new_inherent_Cin);

            % update properties
            obj.inherent_Cin(in_num) = new_inherent_Cin;
        end

        function backannotate_inherent_Cout(obj, new_inherent_Cout)
            % updates the inherent Cout of this soft cell

            % calculate zby (RHP)
            % NOTE: the inherent Cout of this cell is just cgd
            new_zby = -obj.Gpo/2/pi/new_inherent_Cout;
            obj.set_zby(new_zby);            

            % calculate parasitic capacitance
            Cout_par = obj.Cout - obj.inherent_Cout;

            % update new Cout
            new_Cout = new_inherent_Cout + Cout_par;
            obj.modify_Cout(new_Cout);

            % reload any destination cells of this soft cell 
            obj.reload_inherent_Cout(new_Cout, new_inherent_Cout);

            % update properties
            obj.inherent_Cout = new_inherent_Cout;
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
                    new_BW = 1/Rout/obj.Cout/2/pi;
                    obj.set_BW(new_BW);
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
                new_BW = 1/obj.Rout/Cout;
                obj.set_BW(new_BW);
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

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_BW(obj, BW)
            % update tf model
            s_BW = BW*2*pi;
            obj.tf.Denominator{1} = [1/s_BW 1];
            obj.tf.Denominator{2} = [1/s_BW 1];

            % update simulink models
            set_param(block_name, 'BW', num2str(BW));

            % modify properties
            obj.BW = BW;
        end

        function set_zby(obj, zby)
            % update tf model
            s_zby = zby*2*pi;
            if isprop(obj, "Av")
                obj.tf.Numerator{1} = obj.Av(1).*[1/(s_zby) 1];
            else
                obj.tf.Numerator{1} = obj.Ai(1).*[1/(s_zby) 1];
            end

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'zby', num2str(zby));
            
            % modify parameters
            obj.zby = zby;
        end
    end
end