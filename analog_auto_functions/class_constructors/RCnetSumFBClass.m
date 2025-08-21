classdef RCnetSumFBClass < SumFBClass
    % This is a subclass of SumFBClass for a voltage difference cell.
    % This adder is intended to be used in direct feedback only.
    % This adder allows us to specify the parallel R & C network that
    % connects each input port to the summing node. This is for the purpose
    % of active filter synthesis. 

    % NOTE: Since this RC network is designed to be placed in direct
    % negative feedback, any parasitic RCs at the input and output of the
    % op-amp will cancel out of the closed-loop gain of ~Av1/Av2. Thus,
    % their effects are not modeled for simplicity.

    % Properties:
    %   Av [num array]: voltage gain for each summation input
    %   BW [num]: bandwidth/output pole (Hz)
    %   fz [num array]: feed-forward zeros associated with each input arm 
    %       (Hz)
    %   C [num array]: capacitance associated with each input arm (F)
    %   R [num array]: resistance associated with each input arm (Ohms)
    %   Cin_par [num array]: externally loaded shunt capacitance at each
    %       input node (F)
    %   Cout_par [num]: externally loaded shunt capacitance at output node
    %       (F)
    %   Rin_par [num array]: externally loaded shunt resistance at each
    %       input node (Ohms)
    %   Rout_par [num]: externally loaded shunt resistance at output node
    %       (Ohms)

    properties
        Av {mustBeNumeric} = [0, 0]
        BW {mustBeNumeric} = Inf
        fz {mustBeNumeric} = [Inf, Inf]
        R {mustBeNumeric} = [Inf, Inf]
        C {mustBeNumeric} = [0, 0]
    end

    properties (Hidden = true)
        Cin_par {mustBeNumeric} = [0, 0]
        Cout_par {mustBeNumeric} = 0
        Rin_par {mustBeNumeric} = [Inf, Inf]
        Rout_par {mustBeNumeric} = Inf
    end

    methods     
        %% CLASS CONSTRUCTOR
        function arbsum = RCnetSumFBClass(unique_name, sum_tf, operation, sizing_chart, path)
            % Will be instantiated by a higher-level call to
            % UnloadedRCnetSumFBClass or LoadedRCnetSumFBClass, which
            % produces the necessary sizing chart.

            % extract sizing chart parameters
            Av1 = sizing_chart.Av1;
            Av2 = sizing_chart.Av2;
            BW = sizing_chart.BW;
            fz1 = sizing_chart.fz1;
            fz2 = sizing_chart.fz2;

            rin1 = sizing_chart.Rin1;
            rin2 = sizing_chart.Rin2;
            rout = sizing_chart.Rout;
            cin1 = sizing_chart.Cin1;
            cin2 = sizing_chart.Cin2;
            cout = sizing_chart.Cout;

            % create Simulink block
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Voltage Adder', block_name);
            set_param(block_name + "/Main Sum", 'Inputs', "|+" + operation);

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name, 'LinkStatus', 'none');
            set_param(block_name, 'Av1', num2str(Av1));
            set_param(block_name, 'Av2', num2str(abs(Av2)));

            % add zero & poles if necessary
            if (BW ~= Inf)
                % add poles to Simulink model
                block_name_1 = block_name + "/Av1";
                block_name_2 = block_name + "/Av2";

                % add BW as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(BW), 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');
                
                % add blocks to Av1 model
                add_block('analog_soft_cells/Pole', block_name_1 + "/Output Pole");
                set_param(block_name_1 + "/Output Pole", 'p', 'BW');

                % route blocks in Av1
                delete_line(block_name_1, "Gain 1/1", "Vout(t)/1");
                add_line(block_name_1, "Gain 1/1", "Output Pole/1");
                add_line(block_name_1, "Output Pole/1", "Vout(t)/1");

                Simulink.BlockDiagram.arrangeSystem(block_name_1);

                % add blocks to Av2 model
                add_block('analog_soft_cells/Pole', block_name_2 + "/Output Pole");
                set_param(block_name_2 + "/Output Pole", 'p', 'BW');
                
                % route blocks in Av2
                delete_line(block_name_2, "Gain 2/1", "Vout(t)/1");
                add_line(block_name_2, "Gain 2/1", "Output Pole/1");
                add_line(block_name_2, "Output Pole/1", "Vout(t)/1");

                Simulink.BlockDiagram.arrangeSystem(block_name_2);
            end

            if (fz1 == 0) % always already has a BW
                % add DC zero to Simulink model

                % add block to Av1 model
                add_block('simulink/Continuous/Derivative', block_name_1 + "/Feedforward Zero");
                
                % route blocks in Av1
                delete_line(block_name_1, "Gain 1/1", "Output Pole/1");
                add_line(block_name_1, "Gain 1/1", "Feedforward Zero/1");
                add_line(block_name_1, "Feedforward Zero/1", "Output Pole/1");

                Simulink.BlockDiagram.arrangeSystem(block_name_1);

            elseif (fz1 ~= Inf) % also has BW
                % add finite zero to Simulink model

                % add fz1 as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'fz1', 'Value', num2str(fz1), 'Prompt', 'Feedforward Zero (Hz)', 'Container', 'ParameterGroupVar');

                % add blocks to Av2 model
                add_block('analog_soft_cells/Zero', block_name_1 + "/Feedforward Zero");
                set_param(block_name_1 + "/Feedforward Zero", 'z', 'fz1');
                
                % route blocks in Av1
                delete_line(block_name_1, "Gain 1/1", "Output Pole/1");
                add_line(block_name_1, "Gain 1/1", "Feedforward Zero/1");
                add_line(block_name_1, "Feedforward Zero/1", "Output Pole/1");

                Simulink.BlockDiagram.arrangeSystem(block_name_1);
            end
        
            if (fz2 == 0) % always already has a BW
                % add DC zero to Simulink model

                % add block to Av2 model
                add_block('simulink/Continuous/Derivative', block_name_2 + "/Feedback Zero");
                
                % route blocks in Av2
                delete_line(block_name_2, "Gain 2/1", "Output Pole/1");
                add_line(block_name_2, "Gain 2/1", "Feedback Zero/1");
                add_line(block_name_2, "Feedback Zero/1", "Output Pole/1");

                Simulink.BlockDiagram.arrangeSystem(block_name_2);

            elseif (fz2 ~= Inf) % also has BW
                % add finite zero to Simulink model

                % add fz2 as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'fz2', 'Value', num2str(fz2), 'Prompt', 'Feedback Zero (Hz)', 'Container', 'ParameterGroupVar');

                % add blocks to Av2 model
                add_block('analog_soft_cells/Zero', block_name_2 + "/Feedback Zero");
                set_param(block_name_2 + "/Feedback Zero", 'z', 'fz2');
                
                % route blocks in Av2
                delete_line(block_name_2, "Gain 2/1", "Output Pole/1");
                add_line(block_name_2, "Gain 2/1", "Feedback Zero/1");
                add_line(block_name_2, "Feedback Zero/1", "Output Pole/1");

                Simulink.BlockDiagram.arrangeSystem(block_name_2);
            end
            
            % create class object
            arbsum@SumFBClass(unique_name, sum_tf, operation, path);
            arbsum.chart = sizing_chart;

            % update tf function of sumblk
            if (BW ~= Inf)
                arbsum.tf.Denominator{1} = [1/(2*pi*BW) 1];
                arbsum.tf.Denominator{2} = [1/(2*pi*BW) 1];
            end
            if (fz1 == 0)
                arbsum.tf.Numerator{1} = [Av1 0];
            elseif (fz1 == Inf)
                arbsum.tf.Numerator{1} = Av1;
            else
                arbsum.tf.Numerator{1} = Av1.*[1/(2*pi*fz1) 1];
            end
            if (fz2 == 0)
                arbsum.tf.Numerator{2} = [Av2 0];
            elseif (fz2 == Inf)
                arbsum.tf.Numerator{2} = Av2;
            else
                arbsum.tf.Numerator{2} = Av2.*[1/(2*pi*fz2) 1];
            end

            % set properties
            arbsum.Av(1) = Av1;
            arbsum.Av(2) = Av2;
            arbsum.BW = BW;
            arbsum.fz = [fz1, fz2];

            arbsum.Rin(1) = rin1;
            arbsum.Rin(2) = rin2;
            arbsum.Rout = rout;

            arbsum.Cin(1) = cin1;
            arbsum.Cin(2) = cin2;
            arbsum.Cout = cout;

            arbsum.inherent_Cin = [cin1, cin2];
            arbsum.inherent_Cout = cout;
            arbsum.inherent_Rin = [rin1, rin2];
            arbsum.inherent_Rout = rout;

            % always default value
            % voltsum.VOH = sizing_chart.VOH;
            % voltsum.VOL = sizing_chart.VOL;

            arbsum.input_type = "voltage";
            arbsum.output_type = "voltage";
        end      

        function add_arm(obj, operation, R3, C3, in, in_num, loop_cells)
            % wrapper for feedback_route_RC_add_arm
            % using this sumblk as the summation object to modify

            % add additional input to summation operation
            feedback_route_RC_add_arm(obj, operation, R3, C3, in, in_num, loop_cells);
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            if (Rp ~= Inf)
                % load parasitic Rp to output node
                new_Rout_par = eval_parallel([obj.Rout_par, Rp]);

                % if BW doesn't exist, add it to the system
                if (obj.BW == Inf) && (~obj.unload_flag) && (obj.Cout ~= 0)
                    % add poles to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    block_name_1 = block_name + "/Av1";
                    block_name_2 = block_name + "/Av2";
    
                    % add BW as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(1), 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');
                    
                    % add blocks to Av1 model
                    add_block('analog_soft_cells/Pole', block_name_1 + "/Output Pole");
                    set_param(block_name_1 + "/Output Pole", 'p', 'BW');
    
                    % route blocks in Av1
                    delete_line(block_name_1, "Gain 1/1", "Vout(t)/1");
                    add_line(block_name_1, "Gain 1/1", "Output Pole/1");
                    add_line(block_name_1, "Output Pole/1", "Vout(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name_1);
    
                    % add blocks to Av2 model
                    add_block('analog_soft_cells/Pole', block_name_2 + "/Output Pole");
                    set_param(block_name_2 + "/Output Pole", 'p', 'BW');
                    
                    % route blocks in Av2
                    delete_line(block_name_2, "Gain 2/1", "Vout(t)/1");
                    add_line(block_name_2, "Gain 2/1", "Output Pole/1");
                    add_line(block_name_2, "Output Pole/1", "Vout(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name_2);
                
                    % by setting obj.BW ~= Inf, we let modify_Rout_par
                    % automatically calculate the new BW value
                    obj.BW = 1;
                end
    
                % if DC zeros don't exist, add them to the system
                if (obj.R(1) == Inf) && (obj.R(2) == Inf) && (obj.fz(1) == Inf)
                    % add DC zeros to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    block_name_1 = block_name + "/Av1";
                    block_name_2 = block_name + "/Av2";
    
                    % add blocks to Av1 model
                    add_block('simulink/Continuous/Derivative', block_name_1 + "/Feedforward Zero");
    
                    % route blocks in Av1
                    if obj.BW == Inf
                        delete_line(block_name_1, "Gain 1/1", "Vout(t)/1");
                        add_line(block_name_1, "Gain 1/1", "Feedforward Zero/1");
                        add_line(block_name_1, "Feedforward Zero/1", "Vout(t)/1");
                    else
                        delete_line(block_name_1, "Gain 1/1", "Output Pole/1");
                        add_line(block_name_1, "Gain 1/1", "Feedforward Zero/1");
                        add_line(block_name_1, "Feedforward Zero/1", "Output Pole/1");
                    end
                    Simulink.BlockDiagram.arrangeSystem(block_name_1);
    
                    % add blocks to Av2 model
                    add_block('simulink/Continuous/Derivative', block_name_2 + "/Feedback Zero");
    
                    % route blocks in Av2
                    if obj.BW == Inf
                        delete_line(block_name_2, "Gain 2/1", "Vout(t)/1");
                        add_line(block_name_2, "Gain 2/1", "Feedback Zero/1");
                        add_line(block_name_2, "Feedback Zero/1", "Vout(t)/1");
                    else
                        delete_line(block_name_2, "Gain 2/1", "Output Pole/1");
                        add_line(block_name_2, "Gain 2/1", "Feedback Zero/1");
                        add_line(block_name_2, "Feedback Zero/1", "Output Pole/1");
                    end
                    Simulink.BlockDiagram.arrangeSystem(block_name_2);
                
                    % by setting obj.fz == [0, 0], we let modify_Rout_par
                    % automatically calculate the new gain values
                    obj.fz = [0, 0];
                end

                % modify properties
                obj.modify_Rout_par(new_Rout_par);
            end
        end

        function load_Rin(obj, Rp, in_num)
            % load parasitic Rp to input node
            if (obj.R(1) == 0) && (in_num == 1)
                obj.load_Rout(Rp);
            else
                new_Rin_par = eval_parallel([obj.Rin_par(in_num), Rp]);
                obj.modify_Rin_par(new_Rin_par, in_num);
            end
        end

        function load_Cin(obj, Cp, in_num)
            % load parasitic Cp to input node
            if (obj.R(1) == 0) && (in_num == 1)
                obj.load_Cout(Cp);
            else
                new_Cin_par = obj.Cin_par(in_num) + Cp;
                obj.modify_Cin_par(new_Cin_par, in_num);
            end
        end

        function load_Cout(obj, Cp, ~)
            if (Cp ~= 0) 
                % load parasitic Cp to output node
                new_Cout_par = obj.Cout_par + Cp;

                % if BW doesn't exist, add it to the system
                if (obj.BW == Inf) && (~obj.unload_flag) && (obj.Rout ~= Inf)
                    % add poles to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    block_name_1 = block_name + "/Av1";
                    block_name_2 = block_name + "/Av2";
    
                    % add BW as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(1), 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');
                    
                    % add blocks to Av1 model
                    add_block('analog_soft_cells/Pole', block_name_1 + "/Output Pole");
                    set_param(block_name_1 + "/Output Pole", 'p', 'BW');
    
                    % route blocks in Av1
                    delete_line(block_name_1, "Gain 1/1", "Vout(t)/1");
                    add_line(block_name_1, "Gain 1/1", "Output Pole/1");
                    add_line(block_name_1, "Output Pole/1", "Vout(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name_1);
    
                    % add blocks to Av2 model
                    add_block('analog_soft_cells/Pole', block_name_2 + "/Output Pole");
                    set_param(block_name_2 + "/Output Pole", 'p', 'BW');
                    
                    % route blocks in Av2
                    delete_line(block_name_2, "Gain 2/1", "Vout(t)/1");
                    add_line(block_name_2, "Gain 2/1", "Output Pole/1");
                    add_line(block_name_2, "Output Pole/1", "Vout(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name_2);
                
                    % by setting obj.BW ~= Inf, we let modify_Cout_par calculate
                    % the new BW value!
                    obj.BW = 1;
                end

                % modify properties
                obj.modify_Cout_par(new_Cout_par);
            end
        end

        function unload_Cout(obj, ~)
            % unload output load
            % one-branch type will unload output pole of 2nd branch type!

            % remove BW if it exists
            if obj.BW ~= Inf
                % return tf model to original form
                obj.tf.Denominator{1} = 1;
                obj.tf.Denominator{2} = 1;

                % remove loading poles from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
                block_name_1 = block_name + "/Av1";
                block_name_2 = block_name + "/Av2";
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('BW');

                % remove pole block from Av1
                if obj.fz(1) == Inf
                    delete_line(block_name_1, "Gain 1/1", "Output Pole/1");
                    delete_line(block_name_1, "Output Pole/1", "Vout(t)/1");
                    delete_block(block_name_1 + "/Output Pole");
                    add_line(block_name_1, "Gain 1/1", "Vout(t)/1");
                else
                    delete_line(block_name_1, "Feedforward Zero/1", "Output Pole/1");
                    delete_line(block_name_1, "Output Pole/1", "Vout(t)/1");
                    delete_block(block_name_1 + "/Output Pole");
                    add_line(block_name_1, "Feedforward Zero/1", "Vout(t)/1");
                end
                Simulink.BlockDiagram.arrangeSystem(block_name_1);

                % remove pole block from Av2
                if obj.fz(2) == Inf
                    delete_line(block_name_2, "Gain 2/1", "Output Pole/1");
                    delete_line(block_name_2, "Output Pole/1", "Vout(t)/1");
                    delete_block(block_name_2 + "/Output Pole");
                    add_line(block_name_2, "Gain 2/1", "Vout(t)/1");
                else
                    delete_line(block_name_2, "Feedback Zero/1", "Output Pole/1");
                    delete_line(block_name_2, "Output Pole/1", "Vout(t)/1");
                    delete_block(block_name_2 + "/Output Pole");
                    add_line(block_name_2, "Feedback Zero/1", "Vout(t)/1");
                end
                Simulink.BlockDiagram.arrangeSystem(block_name_2);

                % reset property
                obj.BW = Inf;
            end

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout_par(obj, Rout_par, ~)
            % NOTE: removed obsolete single-branch case

            if (obj.Rout_par ~= Rout_par) && (Rout_par ~= Inf)
    
                % calculate new Rout
                new_Rout = eval_parallel([Rout_par, obj.inherent_Rout]);
    
                % if BW exists, update its value
                block_name = obj.path + "/" + obj.unique_name;
                if (obj.BW ~= Inf)
                    % calculate new BW
                    new_BW = 1/obj.Cout/new_Rout/2/pi;
    
                    % update tf model
                    for t = 1:1:length(obj.Av)
                        obj.tf.Denominator{t} = [1/(2*pi*new_BW) 1];
                    end
    
                    % update simulink model
                    set_param(block_name, 'BW', num2str(new_BW));
    
                    % update properties
                    obj.BW = new_BW;
                end
    
                % update Av's (for each sum branch arm)
                for t = 1:1:length(obj.Av)
                    % calculate new Av
                    if (obj.R(t) ~= Inf)
                        new_Av = new_Rout/obj.R(t);
                    elseif (obj.fz(t) == 0)
                        new_Av = obj.C(t)*new_Rout;
                    end
    
                    % correct gain polarity
                    if (obj.Av(t) < 0)
                        new_Av = -new_Av;
                    end
    
                    % update tf model
                    obj.tf.Numerator{t} = obj.tf.Numerator{t}.*new_Av./(obj.Av(t));
    
                    % update simulink model
                    set_param(block_name, "Av" + num2str(t), num2str(abs(new_Av)));
    
                    % update properties
                    obj.Av(t) = new_Av;
                end
               
                % modify properties
                obj.Rout_par = Rout_par;
                obj.Rout = new_Rout;
            end
        end

        function modify_Rin_par(obj, Rin_par, in_num)
            if (Rin_par ~= Inf) && (Rin_par ~= obj.Rin_par(in_num))
                % calculate new Rin
                new_Rin = eval_parallel([Rin_par, obj.inherent_Rin(in_num)]);

                % modify properties
                obj.Rin_par(in_num) = Rin_par;
                obj.Rin(in_num) = new_Rin;
            end
        end

        function modify_Cin_par(obj, Cin_par, in_num)
            if (Cin_par ~= obj.Cin_par(in_num)) && (Cin_par > 0)
                % find new Cin
                new_Cin = obj.inherent_Cin(in_num) + Cin_par;
    
                % modify properties
                obj.Cin_par(in_num) = Cin_par;
                obj.Cin(in_num) = new_Cin;
            end
        end

        function modify_Cout_par(obj, Cout_par, ~)
            % NOTE: Cout_par refers to the parasitic capacitance not
            % contributed by C1 & C2

            if (Cout_par ~= obj.Cout_par) && (Cout_par > 0)
                % find new Cout
                new_Cout = obj.inherent_Cout + Cout_par;
    
                % if BW exists, update its value
                block_name = obj.path + "/" + obj.unique_name;
                if (obj.BW ~= Inf)
                    % calculate new BW
                    new_BW = 1/new_Cout/obj.Rout/2/pi;
    
                    % update tf model
                    for t = 1:1:length(obj.Av)
                        obj.tf.Denominator{t} = [1/(2*pi*new_BW) 1];
                    end
    
                    % update simulink model
                    set_param(block_name, 'BW', num2str(new_BW));
    
                    % update properties
                    obj.BW = new_BW;
                end
    
                % update Av's for all sumblk arms if we have capacitive divider
                test_array = isinf(obj.R);
                if isa(obj, 'LoadedRCnetSumFBClass')
                    test_array = [test_array, isinf(obj.RL)];
                end
                if prod(test_array, 'all')
                    for t = 1:1:length(obj.Av)
                        % calculate new Av
                        new_Av = obj.C(t)/new_Cout;
        
                        % adjust polarity of Av
                        if (obj.Av(t) < 0)
                            new_Av = -new_Av;
                        end
        
                        % update tf model
                        obj.tf.Numerator{t} = obj.tf.Numerator{t}.*new_Av./(obj.Av(t));
        
                        % update simulink model
                        set_param(block_name, "Av" + num2str(t), num2str(abs(new_Av)));
        
                        % update properties
                        obj.Av(t) = new_Av;
                    end
                end
    
                % modify properties
                obj.Cout_par = Cout_par;
                obj.Cout = new_Cout;
            end
        end

        %% modify VICM & VOCM if the other one is set
        % NOTE: Loading more Rout_par after setting VICM will change the
        % voltage levels. However, this is difficult to model, as when we
        % update VICM/VOCM etc. we have no way of knowing which port is the
        % anchor point. We would have to add some flag to VICM/VOCM for
        % each port that is truly fixed (i.e. active integrator VICM).
        % Therefore, this model is currently only true for a cell with one
        % destination. 

        function set_VICM(obj, VICM, in_num)
            % set the input common-mode level
            obj.VICM(in_num) = VICM;

            % if this input is only joined to the other ports by a
            % capacitor, no other common-mode levels will be set
            if ~isfinite(obj.R(in_num))
                return
            end

            arm_count = length(obj.R);
            switch arm_count
                case 2
                    % check common-mode levels at other ports
                    other_num = in_num*(-1) + 3;
                    other_VICM = obj.VICM(other_num);
                    VOCM = obj.VOCM;
        
                    if obj.R(in_num) == Inf
                        % if the other branch has no R, then this VICM = VOCM
                        obj.set_VOCM(VICM);
                        if isnan(obj.VOCM)
                            obj.set_VOCM(VICM);
                        elseif (obj.VOCM ~= VOCM)
                            error("ERROR: Setting VICM at port %d conflicts with existing VOCM in %s RCnetSumFBClass cell!\n", ...
                                in_num, obj.unique_name);
                        end
                    else
                        % if (2/3) ports are set, set the last port
                        if ~isnan(VOCM)
                            if isnan(other_VICM)
                                other_VICM = obj.R(other_num)*(VOCM/obj.Rout - VICM/obj.R(in_num));
                                set_VICM@SumClass(obj, other_VICM, other_num);
                            else
                                % both other_VICM and VOCM set. check that all
                                % common-mode levels are consistent with gains
            
                                % calculate expected this_VICM
                                this_VICM = obj.R(in_num)*(VOCM/obj.Rout - other_VICM/obj.R(other_num));
            
                                if (this_VICM ~= VICM)
                                    error("ERROR: Setting VICM at port %d conflicts with existing VICM at port %d and VOCM in %s RCnetSumFBClass cell!\n", ...
                                        in_num, other_num, obj.unique_name);
                                end
                            end
                        elseif ~isnan(other_VICM)
                            VOCM = obj.Rout*(VICM/obj.R(in_num) + other_VICM/obj.R(other_num));
                            obj.set_VOCM(VOCM);
                        end
                    end
                case 3
                    other_num1 = mod(in_num + 3, 3) + 1;
                    other_num2 = mod(in_num + 1, 3) + 1;
                    VOCM = obj.VOCM;
    
                    % count how many other input branches have finite R
                    % and tabulate which branch in particular if only one of
                    % the other two branches has finite R
                    fin_count = 0;
                    finite_num1 = 0;
                    if ~isinf(obj.R(other_num1))
                        fin_count = fin_count + 1;
                        finite_num1 = other_num1;
                    end
                    if ~isinf(obj.R(other_num2))
                        fin_count = fin_count + 1;
                        if ~finite_num1
                            finite_num1 = other_num2;
                        end
                    end
    
                    switch fin_count
                        case 0
                            % case where only input branch has finite R
                            if isnan(VOCM)
                                obj.set_VOCM(VICM);
                            elseif (VOCM ~= VICM)
                                error("ERROR: Setting VICM at port %d conflicts with existing VOCM in %s RCnetSumFBClass cell!\n", ...
                                    in_num, obj.unique_name);
                            end
                        case 1
                            % case where one other input branch has finite R
                            % if (2/3) ports are set, set the last port
                            other_VICM = obj.VICM(finite_num1);
    
                            % find which port has finite R
                            if ~isnan(VOCM)
                                if isnan(other_VICM)
                                    other_VICM = obj.R(finite_num1)*(VOCM/obj.Rout - VICM/obj.R(in_num));
                                    set_VICM@SumClass(obj, other_VICM, finite_num1);
                                else
                                    % both other_VICM and VOCM set. check that all
                                    % common-mode levels are consistent with gains
                
                                    % calculate expected this_VICM
                                    this_VICM = obj.R(in_num)*(VOCM/obj.Rout - other_VICM/obj.R(finite_num1));
                
                                    if (this_VICM ~= VICM)
                                        error("ERROR: Setting VICM at port %d conflicts with existing VICM at port %d and VOCM in %s RCnetSumFBClass cell!\n", ...
                                            in_num, finite_num1, obj.unique_name);
                                    end
                                end
                            elseif ~isnan(other_VICM)
                                VOCM = obj.Rout*(VICM/obj.R(in_num) + other_VICM/obj.R(finite_num1));
                                obj.set_VOCM(VOCM);
                            end
                        case 2
                            % case where all input branches have finite R
                            % all three branches' VICM affect VOCM
                            other_VICM1 = obj.VICM(other_num1);
                            other_VICM2 = obj.VICM(other_num2);
    
                            if ~isnan(VOCM)
                                if ~isnan(other_VICM1)
                                    if isnan(other_VICM2) 
                                        other_VICM2 = obj.R(other_num2)*(VOCM/obj.Rout - VICM/obj.R(in_num) - other_VICM1/obj.R(other_num1));
                                        set_VICM@SumClass(obj, other_VICM2, other_num2);
                                    else
                                        % all ports' common-mode levels set
                                        
                                        % calculate expected this_VICM
                                        this_VICM = obj.R(in_num)*(VOCM/obj.Rout - other_VICM1/obj.R(other_num1) - other_VICM2/obj.R(other_num2));
                    
                                        if (this_VICM ~= VICM)
                                            error("ERROR: Setting VICM at port %d conflicts with existing VICM at ports 1 and 2 and VOCM in %s RCnetSumFBClass cell!\n", ...
                                                in_num, obj.unique_name);
                                        end
                                    end
                                else
                                    % case where only other_VICM1 is not set
                                    if ~isnan(other_VICM2)
                                        other_VICM1 = obj.R(other_num1)*(VOCM/obj.Rout - VICM/obj.R(in_num) - other_VICM2/obj.R(other_num2));
                                        set_VICM@SumClass(obj, other_VICM1, other_num1);
                                    end
                                end
                            else
                                % case where only VOCM is not set
                                if ~isnan(other_VICM1) && ~isnan(other_VICM2)
                                    VOCM = obj.Rout*(VICM/obj.R(in_num) + other_VICM1/obj.R(other_num1) + other_VICM2/obj.R(other_num2));
                                    obj.set_VOCM(VOCM);
                                end
                            end
                        % end of switch case
                    end
                otherwise
                    error("ERROR: set_VICM not supported for more than three input branches!\n");

                % end switch case
            end
        end

        function set_VOCM(obj, VOCM, ~)
            % set the output common-mode level
            obj.VOCM = VOCM;

            arm_count = length(obj.R);

            % count how many other input branches have finite R
            % and tabulate which branch in particular if only one of
            % the two branches has finite R
            fin_count = 0; 
            finite_num1 = 0; finite_num2 = 0;
            if ~isinf(obj.R(1))
                fin_count = 1;
                finite_num1 = 1;
            end
            if ~isinf(obj.R(2))
                fin_count = fin_count + 1;
                if finite_num1
                    finite_num2 = 2;
                else
                    finite_num1 = 2;
                end
            end
            if (arm_count == 3)
                if ~isinf(obj.R(3))
                    if finite_num1
                        if ~finite_num2
                            finite_num2 = 3;
                        end
                    else
                        finite_num1 = 3;
                    end
                end
            end

            switch fin_count
                case 1
                    % case where only one input port is DC-connected to
                    % output port
                    VICM = obj.VICM(finite_num1);
                    if isnan(VICM)
                        obj.set_VICM(VOCM);
                    elseif (VOCM ~= VICM)
                        error("ERROR: Setting VOCM conflicts with existing VICM at port %d in %s RCnetSumFBClass cell!\n", ...
                            finite_num1, obj.unique_name);
                    end
                case 2
                    % case where both input ports are DC-connected to
                    % the output port
                    VICM1 = obj.VICM(finite_num1);
                    VICM2 = obj.VICM(finite_num2);
        
                    % we can only set one VICM if the other one is already set
                    if ~isnan(VICM1)
                        if isnan(VICM2)
                            % VICM1 is set and VICM2 is not set
                            VICM2 = obj.R(finite_num2)*(VOCM/obj.Rout - VICM1/obj.R(finite_num1));
                            obj.set_VICM(VICM2, finite_num2);
                        else
                            % VICM at both ports are set. check that all
                            % common-mode levels are consistent with gains
        
                            % calculate expected VOCM
                            expected_VOCM = obj.Rout*(VICM1/obj.R(finite_num1) + VICM2/obj.R(finite_num2));
        
                            if (expected_VOCM ~= VOCM)
                                error("ERROR: Setting VOCM conflicts with existing VICM's at input ports %d and %d in %s RCnetSumFBClass cell!\n", ...
                                    finite_num1, finite_num2, obj.unique_name);
                            end
                        end
                    elseif ~isnan(VICM2)
                        % VICM1 is unset and VICM2 is set
                        VICM1 = obj.R(finite_num1)*(VOCM/obj.Rout - VICM2/obj.R(finite_num2));
                        obj.set_VICM(VICM1, finite_num1);
                    end
                case 3
                    % all three branches' VICM affect VOCM
                    VICM1 = obj.VICM(1);
                    VICM2 = obj.VICM(2);
                    VICM3 = obj.VICM(3);

                    if ~isnan(VICM1)
                        if ~isnan(VICM2) 
                            if isnan(VICM3)
                                % only VICM3 unset
                                VICM3 = obj.R(3)*(VOCM/obj.Rout - VICM1/obj.R(1) - VICM2/obj.R(2));
                                obj.set_VICM(VICM3, 3);
                            else
                                % case where all ports' common modes set

                                % calculate expected VOCM
                                expected_VOCM = obj.Rout*(VICM1/obj.R(1) + VICM2/obj.R(2) + VICM3/obj.R(3));
            
                                if (expected_VOCM ~= VOCM)
                                    error("ERROR: Setting VOCM conflicts with existing VICM's input ports 1, 2, and 3 in %s RCnetSumFBClass cell!\n", ...
                                        obj.unique_name);
                                end
                            end
                        elseif ~isnan(VICM3)
                            % only VICM2 is unset
                            VICM2 = obj.R(2)*(VOCM/obj.Rout - VICM1/obj.R(1) - VICM2/obj.R(3));
                            obj.set_VICM(VICM2, 2);
                        end
                    else
                        if ~isnan(VICM2) && ~isnan(VICM3)
                            % only VICM1 is unset
                            VICM1 = obj.R(1)*(VOCM/obj.Rout - VICM2/obj.R(2) - VICM3/obj.R(3));
                            obj.set_VICM(VICM1, 1);
                        end
                    end
                % end switch case
            end
        end

        %% GET IMPEDANCES --> only input port 2 is part of the loop!
        function loading_Rin = get_Rin(obj, in_num)
            % get Rin from the input node of this cell

            % for now, assume output node is ac gnd when probing Zin1
            if (in_num == 1)
                loading_Rin = obj.Rin(in_num);
            else
                % consider the impedance transformation due to other FB loops
                loading_Rin = get_Rin@SumFBClass(obj, in_num);
    
                % Rin1 is not part of this sumblk's loop, but Rin2 is
                if ~isempty(obj.loopgain)               
                    % consider this sumblk's FB impedance transformation
                    for i = 1:1:length(obj.loopgain)
                        loading_Rin = loading_Rin/(1 - obj.loopgain(i));
                    end
                end
            end
        end

        function loading_Cin = get_Cin(obj, in_num)
            % get Cin from the input node of this cell

            % for now, assume output node is ac gnd when probing Zin1
            if (in_num == 1)
                loading_Cin = obj.Cin(in_num);
            else
                % consider the impedance transformation due to other FB loops
                loading_Cin = get_Cin@SumFBClass(obj, in_num);
    
                % Cin1 is not part of this sumblk's loop, but Cin2 is
                if ~isempty(obj.loopgain)               
                    % consider this sumblk's FB impedance transformation
                    for i = 1:1:length(obj.loopgain)
                        loading_Cin = loading_Cin*(1 - obj.loopgain(i));
                    end
                end
            end
        end
    end
end