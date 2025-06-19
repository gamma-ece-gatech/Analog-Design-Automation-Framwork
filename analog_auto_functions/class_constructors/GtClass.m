classdef GtClass < SumFBClass
    % This is a subclass of SumFBClass for a tunable conductance cell.
    % Actual Gt, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % Additionally defines:
    %   1) Gm: (trans)conductance value
    %   2) BW: bandwidth / output pole
    %   3) zby: bypass zero (for vctrl input path only)

    properties
        Gm {mustBeNumeric} = 0
        BW {mustBeNumeric} = Inf
        zby {mustBeNumeric} = Inf % bypass zero from cgd
    end

    properties (Hidden = true)
        vdo {mustBeNumeric}
        id {mustBeNumeric}
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Gt = GtClass(unique_name, vdo, id, differential, path)
            % user may choose minimum (magnitude) specifications

            if differential
                error("ERROR: Current implementations of Gt must be single-ended! No Gt cell generated!\n");
            end

            % create sumblk expression
            in1_route = unique_name + "_in1";
            in2_route = unique_name + "_in2";
            out_route = unique_name + "_out";
            sumblk_expression = out_route + " = " + in1_route + " - " + in2_route;
            sum_tf = sumblk(sumblk_expression);

            Gt@SumFBClass(unique_name, sum_tf, "-", path);
            Gt.expression = sumblk_expression;

            % size like a two-stage op-amp
            [possible, sizing_chart] = evaluate_Gt_PMOS(vdo, id, Gt.PDK);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No Gt cell generated!\n");
            end

            % get transfer function parameters
            rin1 = sizing_chart.Rin1;
            rin2 = sizing_chart.Rin2;
            rout = sizing_chart.Rout;
            cin1 = sizing_chart.Cin1;
            cin2 = sizing_chart.Cin2;
            cout = sizing_chart.Cout;
            Gm = sizing_chart.Gm;
            zby = sizing_chart.zby;

            % DEFINE TRANSFER FUNCTION
            Gt.tf.Numerator{1} = Gm.*[1/(zby*2*pi) 1];
            Gt.tf.Numerator{2} = -Gm;
        
            % name tf model input and output uniquely
            % name tf model input and output uniquely
            Gt.tf.InputName{1} = char(in1_route);
            Gt.tf.InputName{2} = char(in2_route);
            Gt.tf.OutputName = char(out_route);          
            
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Tunable Conductance', block_name);
            set_param(block_name, 'Gm', num2str(Gm));
            set_param(block_name, 'zby', num2str(zby));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');

            % set Av's parameters
            Gt.chart = sizing_chart;
        
            % modify properties
            Gt.input_type =  "voltage";
            Gt.output_type = "current";
            Gt.operation{1} = "-"; % always subtraction

            Gt.Rin = [rin1, rin2];
            Gt.Rout = rout;
            Gt.Cin = [cin1, cin2];
            Gt.Cout = cout;

            Gt.inherent_Rin = [rin1, rin2];
            Gt.inherent_Rout = rout;
            Gt.inherent_Cin = [cin1, cin2];
            Gt.inherent_Cout = cout;

            Gt.Gm = Gm;
            Gt.zby = zby;

            Gt.vdo = vdo;
            Gt.id = id;

            % set headroom limits
            Gt.VOH = sizing_chart.VOH;
            Gt.VOL = sizing_chart.VOL;
            
            % VOCM = id*Rout
            Gt.set_VOCM(id*rout);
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
            % add output pole if one doesn't exist already

            % calculate new Cout
            new_Cout = obj.Cout + Cp;

            if (obj.BW == Inf) && ~obj.unload_flag
                % calculate output pole
                s_BW = 1/obj.Rout/new_Cout; 
                new_BW = s_BW/2/pi; % calculate output pole in Hz/s

                % modifies the transfer function
                tf_inputName1 = obj.tf.InputName{1};
                tf_inputName2 = obj.tf.InputName{2};
                obj.tf = obj.tf * tf(1, [(1/s_BW) 1]);
                obj.tf.InputName{1} = tf_inputName1;
                obj.tf.InputName{2} = tf_inputName2;

                % add loading pole to Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % add BW as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(new_BW), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');

                % add pole to Simulink model
                add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                set_param(block_name + "/Output Pole", 'p', 'BW');
                
                % route pole block
                delete_line(block_name, "Gm/1", "out1(t)/1");
                add_line(block_name, "Gm/1", "Output Pole/1");
                add_line(block_name, "Output Pole/1", "out1(t)/1");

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
                delete_line(block_name, "Gm/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                delete_block(block_name + "/Output Pole");
                add_line(block_name, "Gm/1", "out1(t)/1");
                Simulink.BlockDiagram.arrangeSystem(block_name);      

                % reset property
                obj.BW = Inf;
            end            

            % set unload_flag = 1
            obj.unload_flag = 1;
        end
            
        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % Rout = 1/(1/obj.Rout + 1/Rload);

            if (Rout ~= Inf) && (Rout ~= obj.Rout)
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

                % update VOCM
                new_VOCM = obj.id*Rout;

                % reload all dest cells of Gt
                dest = obj.dst_blocks{1};
                if ~isempty(dest)
                    dest_num = length(dest.block);
                    for i = 1:1:dest_num
                        dest_cell = dest.block{i};
        
                        % update VICM
                        dest_cell.set_VICM(new_VOCM, dest.port(i));
                    end
                end

                % modify property
                obj.Rout = Rout;
                obj.set_VOCM(new_VOCM);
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