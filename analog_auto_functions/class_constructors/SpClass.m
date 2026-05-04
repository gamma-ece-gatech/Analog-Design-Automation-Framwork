classdef SpClass < SumFBClass
    % This is a subclass of SumFBClass for a tunable conductance or voltage 
    % divider cell. Output type may be either current or voltage. 
    %
    % Actual parameters are determined by sizing possibilities using
    % Cadence design charts. The smallest device that meets specifications
    % is chosen for the design.

    % Properties:
    %   gain [num array]: DC gain for each input path
    %   BW [num]: bandwidth / output pole (Hz)
    %   zby [num]: bypass zero (Hz)
    %   Gpo [num]: device transconductance (S)
    %   Rpo [num]: device inherent output resistance / rds (Ohms)

    properties
        gain {mustBeNumeric} = [0, 0]
        BW {mustBeNumeric} = Inf % output pole / bandwidth
        zby {mustBeNumeric} = Inf % bypass zero from cgd
        Gpo {mustBeNumeric} = 0 % gm
        Rpo {mustBeNumeric} = Inf % rds
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Sp = SpClass(unique_name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, path)

            Sp@SumFBClass(unique_name, sum_tf, {"-", "+"}, path);

            % size like a two-stage op-amp
            sizing_chart = evaluate_Sp_PMOS(vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, Sp.PDK);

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

            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Tunable Conductance', block_name);
            % set_param(block_name, 'BW', num2str(BW));
            set_param(block_name, 'zby', num2str(zby));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');
            
            % set Sp's parameters
            Sp.chart = sizing_chart;
        
            % modify properties
            Sp.input_type = "voltage";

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
            obj.reload_Cout(new_Cout);

            % update properties
            obj.inherent_Cout = new_inherent_Cout;
        end

        %% LOAD NODE IMPEDANCES
        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node

            if (Cp > 0)
                % calculate new Cout
                new_Cout = obj.Cout + Cp;

                % calculate output pole
                s_BW = 1/obj.Rout/new_Cout; 
                new_BW = s_BW/2/pi; % calculate output pole in Hz/s
    
                if isvalidpos(new_BW) && isinf(obj.BW) && ~obj.unload_flag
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
                
                % ensure all other dst blocks receive updated Cout
                obj.reload_Cout(new_Cout);
            end
        end

        function unload_Cout(obj, ~)
            % remove output pole if we are following this stage with
            % integrator cell

            % remove BW if it exists
            if isfinite(obj.BW)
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
            % calculate new output pole
            new_BW = 1/Rout/obj.Cout/2/pi;
            obj.set_BW(new_BW);

            % modify properties
            obj.Rout = Rout;
        end

        function modify_Cout(obj, Cout, ~)
            % calculate output pole
            new_BW = 1/obj.Rout/Cout;
            obj.set_BW(new_BW);

            % modify properties
            obj.Cout = Cout;
        end

        %% modify set_VICM to finish calculating other VICM
        function set_VICM(obj, VICM, in_num)
            % set the input common-mode level
            set_VICM@SumClass(obj, VICM, in_num);
            if in_num == 1
                other_VICM = VICM + obj.chart.VGS;
                if isnan(obj.VICM(2))
                    set_VICM@SumClass(obj, other_VICM, 2);
                elseif (obj.VICM(2) ~= other_VICM)
                    error("ERROR: Setting VICM at port 1 conflicts with existing VICM at port 2 in %s %s!", obj.unique_name, obj.chart.topology);
                end
            elseif in_num == 2
                other_VICM = VICM - obj.chart.VGS;
                if isnan(obj.VICM(1))
                    set_VICM@SumClass(obj, other_VICM, 1);
                elseif (obj.VICM(1) ~= other_VICM)
                    error("ERROR: Setting VICM at port 2 conflicts with existing VICM at port 1 in %s %s!", obj.unique_name, obj.chart.topology);
                end
            end
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_BW(obj, BW)
            if isfinite(obj.BW)
                if isvalidpos(BW)
                    % update tf model
                    s_BW = BW*2*pi;
                    obj.tf.Denominator{1} = [1/s_BW 1];
                    obj.tf.Denominator{2} = [1/s_BW 1];
        
                    % update simulink models
                    set_param(block_name, 'BW', num2str(BW));
        
                    % modify properties
                    obj.BW = BW;
                else
                    error("Invalid BW :(");
                end
            end
        end

        function set_zby(obj, zby)
            if isvalidpos(zby)
                % update tf model
                s_zby = zby*2*pi;
                obj.tf.Numerator{1} = obj.gain(1).*[1/(s_zby) 1];
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'zby', num2str(zby));
                
                % modify parameters
                obj.zby = zby;
            else
                error("Invalid zby :(");
            end
        end

        function set_gain(obj, gain, in_num)
            if isvalid(gain)
                % update tf model
                if in_num == 1
                    obj.tf.Numerator{1} = gain.*[1/(obj.zby*2*pi) 1];
                elseif in_num == 2 
                    obj.tf.Numerator{2} = gain; 
                end
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                gain_str = "gain" + num2str(in_num);
                set_param(block_name, gain_str, num2str(abs(gain)));
                
                % modify parameters
                obj.gain(in_num) = gain;
            else
                error("Invalid gain%d :(", in_num);
            end
        end
    end
end