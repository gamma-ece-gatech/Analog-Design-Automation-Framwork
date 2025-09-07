classdef RpvClass < SumFBClass
    % This is a subclass of SumFBClass for a tunable impedance divider
    % cell. Actual parameters are determined by sizing possibilities using
    % Cadence design charts. The smallest device that meets specifications
    % is chosen for the design.

    % Properties:
    %   Av [num array]: DC voltage gain from each input to the system output
    %   BW [num]: bandwidth / output pole (Hz)
    %   zby [num]: bypass zero (Hz)
    %   Gpo [num]: device transconductance (S)
    %   Rpo [num]: device inherent output resistance / rds (Ohms)
    %   Rout_par [num]: externally loaded shunt resistance at output node
    %       (Ohms)

    properties
        Av {mustBeNumeric} = [0, 0] % voltage gain
        BW {mustBeNumeric} = Inf % output pole / bandwidth
        zby {mustBeNumeric} = Inf % bypass zero from cgd
    end

    properties (Hidden = true)
        Gpo {mustBeNumeric} = 0 % gm
        Rpo {mustBeNumeric} = Inf % rds

        % for passive impedance divider loading
        Rout_par {mustBeNumeric} = Inf
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Rpv = RpvClass(unique_name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, path)
            % create sumblk expression
            in1_route = unique_name + "_in1";
            in2_route = unique_name + "_in2";
            out_route = unique_name + "_out";
            sumblk_expression = out_route + " = " + in1_route + " - " + in2_route;
            sum_tf = sumblk(sumblk_expression);

            Rpv@SumFBClass(unique_name, sum_tf, "-", path);
            Rpv.expression = sumblk_expression;

            % size like a two-stage op-amp
            [possible, sizing_chart] = evaluate_Gp_PMOS_Sp(vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, Rpv.PDK);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No Rpv cell generated!");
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
            Av1 = -Gpo*Rpo;
            Av2 = 1 + Gpo*Rpo;

            % DEFINE TRANSFER FUNCTION
            Rpv.tf.Numerator{1} = Av1.*[1/(zby*2*pi) 1];
            Rpv.tf.Numerator{2} = Av2;
            % Rpv.tf.Denominator{1} = [1/(BW*2*pi) 1];
            % Rpv.tf.Denominator{2} = [1/(BW*2*pi) 1];
        
            % name tf model input and output uniquely
            Rpv.tf.InputName{1} = char(in1_route);
            Rpv.tf.InputName{2} = char(in2_route);
            Rpv.tf.OutputName = char(out_route);          
            
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Tunable Impedance Divider', block_name);
            set_param(block_name, 'Av1', num2str(Av1));
            set_param(block_name, 'Av2', num2str(Av2));
            % set_param(block_name, 'BW', num2str(BW));
            set_param(block_name, 'zby', num2str(zby));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');

            % set Av's parameters
            Rpv.chart = sizing_chart;
        
            % modify properties
            Rpv.input_type =  "voltage";
            Rpv.output_type = "voltage";
            Rpv.operation{1} = "-"; % always subtraction

            Rpv.Rin = [rin1, rin2];
            Rpv.Rout = rout;
            Rpv.Cin = [cin1, cin2];
            Rpv.Cout = cout;

            Rpv.inherent_Rin = [rin1, rin2];
            Rpv.inherent_Rout = rout;
            Rpv.inherent_Cin = [cin1, cin2];
            Rpv.inherent_Cout = cout;

            Rpv.Av = [Av1, Av2];
            % Rpv.BW = BW;
            Rpv.zby = zby;
            Rpv.Gpo = Gpo;
            Rpv.Rpo = Rpo;

            % set headroom limits
            Rpv.VOH = sizing_chart.VOH;
            Rpv.VOL = sizing_chart.VOL;
        end

        %% BACK-ANNOTATION
        function backannotate_Gpo(obj, Gpo)
            % modify Gpo post-simulation
            if Gpo < 0
                error('ERROR: Gpo must be positive! No back-annotation performed.');
            end

            % calculate new Av
            new_Av1 = -Gpo*obj.Rout;
            if isfinite(obj.Rout_par)
                new_Av2 = (1 + Gpo*obj.Rpo)*obj.Rout_par/(obj.Rpo + obj.Rout_par);
            else
                new_Av2 = (1 + Gpo*obj.Rpo);
            end

            % calculate zby (RHP)
            new_zby = obj.zby*Gpo/obj.Gpo;

            % update tf model
            obj.tf.Numerator{1} = new_Av1.*[1/(new_zby*2*pi) 1];
            obj.tf.Numerator{2} = new_Av2; 

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Av1', num2str(new_Av1));
            set_param(block_name, 'Av2', num2str(new_Av2));
            set_param(block_name, 'zby', num2str(new_zby));
            
            % modify parameters
            obj.Av = [new_Av1, new_Av2];
            obj.zby = new_zby;
            obj.Gpo = Gpo;
        end

        function backannotate_Rpo(obj, Rpo)
            % modify Rpo after all routing & initial simulation is
            % completed in order to improve model
            

            % all changes will be handled in modify_Rout
            Rout = eval_parallel([Rpo, obj.Rout_par]);

            if (Rout ~= Inf)
                % change soft cell's output impedance
                % calculate new Rout
                % calculate new Av
                new_Av1 = -obj.Gpo*Rout;
                if isinf(obj.Rout_par)
                    new_Av2 = (1 + obj.Gpo*Rpo);
                else
                    new_Av2 = (1 + obj.Gpo*Rpo)*obj.Rout_par/(Rpo + obj.Rout_par);
                end

                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Av1', num2str(new_Av1));
                set_param(block_name, 'Av2', num2str(new_Av2));

                % update tf function
                obj.tf.Numerator{1} = new_Av1.*[1/(obj.zby*2*pi) 1];
                obj.tf.Numerator{2} = new_Av2;
          
                % update BW
                if obj.BW ~= Inf
                    % calculate new output pole
                    s_BW = 1/Rout/obj.Cout;
                    new_BW = s_BW/2/pi;

                    % update simulink model
                    set_param(block_name, 'BW', num2str(new_BW));

                    % update tf function
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
                    obj.tf.Denominator{2} = [(1/s_BW) 1];

                    % modify property
                    obj.BW = new_BW;
                end

                % modify properties
                obj.Av = [new_Av1, new_Av2];
                obj.Rout = Rout;

                % update node impedance of connecting cells
                obj.reload_Rout(Rout);
            end

            % modify properties
            obj.Rpo = Rpo;
        end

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

            % update tf model
            obj.tf.Numerator{1} = obj.Av(1).*[1/(new_zby*2*pi) 1];

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'zby', num2str(new_zby));
            
            % modify parameters
            obj.zby = new_zby;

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
            new_Rout_par = eval_parallel([obj.Rout_par, Rp]);
            obj.modify_Rout_par(new_Rout_par);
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
        function modify_Rout_par(obj, Rout_par, ~)
            if (Rout_par ~= Inf)
                % calculate new Rout
                Rout = eval_parallel([obj.Rpo, Rout_par]);

                % calculate new Av
                new_Av1 = -obj.Gpo*Rout;
                new_Av2 = (1 + obj.Gpo*obj.Rpo)*Rout_par/(obj.Rpo + Rout_par);

                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Av1', num2str(new_Av1));
                set_param(block_name, 'Av2', num2str(new_Av2));

                % update tf function
                obj.tf.Numerator{1} = new_Av1.*[1/(obj.zby*2*pi) 1];
                obj.tf.Numerator{2} = new_Av2;
          
                % update BW
                if obj.BW ~= Inf
                    % calculate new output pole
                    s_BW = 1/Rout/obj.Cout;
                    new_BW = s_BW/2/pi;

                    % update simulink model
                    set_param(block_name, 'BW', num2str(new_BW));

                    % update tf function
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
                    obj.tf.Denominator{2} = [(1/s_BW) 1];

                    % modify property
                    obj.BW = new_BW;
                end

                % % calculate new VOCM due to new Rout
                % new_VOCM = obj.chart.io*Rout_par;
                % 
                % % update all VICM of any cell connected to obj's output
                % dest = obj.dst_blocks{1}; % SISO block --> 1 dest cell
                % if ~isempty(dest)
                %     dest_num = length(dest.block);
                %     for i = 1:1:dest_num
                %         dest_cell = dest.block{i};
                % 
                %         % update VICM
                %         dest_cell.set_VICM(new_VOCM, dest.port(i));
                %     end
                % end

                % modify properties
                obj.Av = [new_Av1, new_Av2];
                obj.Rout = Rout;
                obj.Rout_par = Rout_par;
                % obj.VOCM = new_VOCM;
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