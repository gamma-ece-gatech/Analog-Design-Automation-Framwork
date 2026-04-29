classdef RCnetSumFBClass < SumFBClass
    % This is a subclass of SumFBClass for an RC network adder.
    % This adder is intended to be used in direct feedback only.
    % This adder allows us to specify the parallel R & C network that
    % connects each input port to the summing node. This is for the purpose
    % of active filter synthesis. 

    % NOTE: Since this RC network is designed to be placed in direct
    % negative feedback, any parasitic RCs at the input and output of the
    % op-amp will cancel out of the closed-loop gain of ~Av1/Av2. Thus,
    % their effects are not modeled for simplicity.

    % Properties:
    %   Av [num array]: (transconductance) gain for each summation input (S)
    %   BW [num]: bandwidth/output pole (Hz)
    %   fz [num array]: feed-forward zeros associated with each input arm 
    %       (Hz)
    %   C [num array]: capacitance associated with each input arm (F)
    %   R [num array]: resistance associated with each input arm (Ohms)
    %   CL [num]: intentional output node capacitance
    %   RL [num]: intentional output node resistance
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
        RL {mustBeNumeric} = Inf
        CL {mustBeNumeric} = 0
    end

    properties (Hidden = true)
        Cin_par {mustBeNumeric} = [0, 0]
        Cout_par {mustBeNumeric} = 0
        Rin_par {mustBeNumeric} = [Inf, Inf]
        Rout_par {mustBeNumeric} = Inf
    end

    methods     
        %% CLASS CONSTRUCTOR
        function arbsum = RCnetSumFBClass(unique_name, op_array, R_array, C_array, RL, CL, output_type, differential, path)
            % check that op_array, R_array, and C_array are of the same length
            arm_num = length(op_array);
            if arm_num ~= length(R_array) || arm_num ~= length(C_array)
                error('Input arrays must all be of the same length.');
            end

            % check that output type is either current or voltage
            if ~matches(output_type, "current") && ~matches(output_type, "voltage")
                error('Output type must be current or voltage!');
            end

            % REMOVE LATER: only enable 2 inputs for now
            % remember to replace op_array{1}'s
            if arm_num > 2
                error('More than two inputs is currently not supported!')
            end
            R1 = R_array(1); R2 = R_array(2); C1 = C_array(1); C2 = C_array(2);

            % create sumblk expression
            sumblk_expression = unique_name + "_out =";
            for i = 1:1:arm_num
                sumblk_expression = sprintf("%s %s %s_in%d", sumblk_expression, op_array{i}, unique_name, i);
            end
            sum_tf = sumblk(sumblk_expression);

            % create soft cell object
            arbsum@SumFBClass(unique_name, sum_tf, op_array{2}, path);
            % arbsum.operation = op_array;

            % size RC network
            sizing_chart = evaluate_sumFB_arbRC_branch_loaded(R1, C1, R2, C2, RL, CL, op_array{2}, arbsum.PDK);

            % update properties
            arbsum.R = R_array;
            arbsum.C = C_array;
            arbsum.CL = CL;
            arbsum.RL = RL;

            % special case where VOCM is shunted to ground
            if (R1 == Inf) && (R2 == Inf) && (RL ~= Inf)
                arbsum.VOCM = 0;
            end

            % extract sizing chart parameters
            Av = [sizing_chart.Av1, sizing_chart.Av2];
            BW = sizing_chart.BW;
            fz = [sizing_chart.fz1, sizing_chart.fz2];

            rin1 = sizing_chart.Rin1;
            rin2 = sizing_chart.Rin2;
            rout = sizing_chart.Rout;
            cin1 = sizing_chart.Cin1;
            cin2 = sizing_chart.Cin2;
            cout = sizing_chart.Cout;

            % calculate transconductance
            if ~isinf(rout) && matches(output_type, "current")
                Av = Av./rout;
            % else
            %     Av = Av./cout;
            end

            % create Simulink block
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Adder', block_name);
            set_param(block_name + "/Main Sum", 'Inputs', "|" + op_array{1} + op_array{2});

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name, 'LinkStatus', 'none');
            set_param(block_name, 'gain1', num2str(abs(Av(1))));
            set_param(block_name, 'gain2', num2str(abs(Av(2))));

            % add zero & poles if necessary
            if (BW ~= Inf)
                % add BW as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(BW), 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');
                
                % add blocks model
                add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                set_param(block_name + "/Output Pole", 'p', 'BW');

                % route blocks
                delete_line(block_name, "Main Sum/1", "out1(t)/1");
                add_line(block_name, "Main Sum/1", "Output Pole/1");
                add_line(block_name, "Output Pole/1", "out1(t)/1");

                Simulink.BlockDiagram.arrangeSystem(block_name);
            end

            for i = 1:1:length(fz)
                if (fz(i) == 0) % always already has a BW
                    % add DC zero to Simulink model
    
                    % add DC zero block
                    add_block('simulink/Continuous/Derivative', sprintf("%s/Feedforward Zero %d", block_name, i));
                    
                    % route DC zero block
                    gain_block = sprintf("Gain %d/1", i);
                    FF_block = sprintf("Feedforward Zero %d/1", i);
                    sum_block = sprintf("Main Sum/%d", i);
                    delete_line(block_name, gain_block, sum_block);
                    add_line(block_name, gain_block, FF_block);
                    add_line(block_name, FF_block, sum_block);
    
                    Simulink.BlockDiagram.arrangeSystem(block_name);
    
                elseif (fz(i) ~= Inf) % also has BW
                    % add finite zero to Simulink model
    
                    % add fz as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', sprintf('fz%d', i), 'Value', num2str(fz(i)), 'Prompt', sprintf('Feedforward Zero %d (Hz)', i), 'Container', 'ParameterGroupVar');
    
                    % add finite zero block
                    add_block('analog_soft_cells/Zero', sprintf("%s/Feedforward Zero %d", block_name, i));
                    set_param(sprintf("%s/Feedforward Zero %d", block_name, i), 'z', sprintf('fz%d', i));
                    
                    % route finite zero block
                    gain_block = sprintf("Gain %d/1", i);
                    FF_block = sprintf("Feedforward Zero %d/1", i);
                    sum_block = sprintf("Main Sum/%d", i);
                    delete_line(block_name, gain_block, sum_block);
                    add_line(block_name, gain_block, FF_block);
                    add_line(block_name, FF_block, sum_block);
    
                    Simulink.BlockDiagram.arrangeSystem(block_name);
                end
            end
            
            % create class object
            arbsum.chart = sizing_chart;

            % update tf function of sumblk
            if (BW ~= Inf)
                arbsum.tf.Denominator{1} = [1/(2*pi*BW) 1];
                arbsum.tf.Denominator{2} = [1/(2*pi*BW) 1];
            end
            for i = 1:1:length(fz)
                if (fz(i) == 0)
                    arbsum.tf.Numerator{i} = [Av(i) 0];
                elseif (fz(i) == Inf)
                    arbsum.tf.Numerator{i} = Av(i);
                else
                    arbsum.tf.Numerator{i} = Av(i).*[1/(2*pi*fz(i)) 1];
                end
            end

            % set properties
            arbsum.Av = Av;
            arbsum.BW = BW;
            arbsum.fz = fz;

            arbsum.Rin = [rin1, rin2];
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
            arbsum.output_type = output_type;
            arbsum.differential = differential;
        end      

        function set_Fs(obj, Fs)
            block_name = obj.path + "/" + obj.unique_name;
            catch_flag = [0, 0];
            for i = 1:1:length(obj.Av)
                try
                    % set cutoff frequency to the nyquist rate
                    set_param(sprintf("%s/Feedforward Zero %d", block_name, i), 'CoefficientInTFapproximation', num2str(2/Fs));
                catch
                    catch_flag(i) = 1;
                end
            end
            if all(~catch_flag)
                warning('SoftCells:general', 'No feedforward zeros in %s! Nothing happened.', obj.unique_name);
            end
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
    
                    % add BW as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', '1', 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');
                    
                    % add blocks model
                    add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                    set_param(block_name + "/Output Pole", 'p', 'BW');
    
                    % route blocks
                    delete_line(block_name, "Main Sum/1", "out1(t)/1");
                    add_line(block_name, "Main Sum/1", "Output Pole/1");
                    add_line(block_name, "Output Pole/1", "out1(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name);
                
                    % by setting obj.BW ~= Inf, we let modify_Rout_par
                    % automatically calculate the new BW value
                    obj.BW = 1;
                end
    
                % if DC zeros don't exist, add them to the system
                if (obj.R(1) == Inf) && (obj.R(2) == Inf) && (obj.fz(1) == Inf)
                    % add DC zeros to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    
                    for i = 1:1:length(obj.fz)
                        if (obj.fz(i) == 0) % always already has a BW
                            % add DC zero to Simulink model
            
                            % add DC zero block
                            add_block('simulink/Continuous/Derivative', sprintf("%s/Feedforward Zero %d", block_name, i));
                            
                            % route DC zero block
                            gain_block = sprintf("Gain %d/1", i);
                            FF_block = sprintf("Feedforward Zero %d/1", i);
                            sum_block = sprintf("Main Sum/%d", i);
                            delete_line(block_name, gain_block, sum_block);
                            add_line(block_name, gain_block, FF_block);
                            add_line(block_name, FF_block, sum_block);
            
                            Simulink.BlockDiagram.arrangeSystem(block_name);
            
                        elseif (obj.fz(i) ~= Inf) % also has BW
                            % add finite zero to Simulink model
            
                            % add fz as mask parameter
                            objMask = Simulink.Mask.get(block_name);
                            objMask.addParameter('Type', 'edit', 'Name', sprintf('fz%d', i), 'Value', '1', 'Prompt', sprintf('Feedforward Zero %d (Hz)', i), 'Container', 'ParameterGroupVar');
            
                            % add finite zero block
                            add_block('analog_soft_cells/Zero', sprintf("%s/Feedforward Zero %d", block_name, i));
                            set_param(sprintf("%s/Feedforward Zero %d", block_name, i), 'z', sprintf('fz%d', i));
                            
                            % route finite zero block
                            gain_block = sprintf("Gain %d/1", i);
                            FF_block = sprintf("Feedforward Zero %d/1", i);
                            sum_block = sprintf("Main Sum/%d", i);
                            delete_line(block_name, gain_block, sum_block);
                            add_line(block_name, gain_block, FF_block);
                            add_line(block_name, FF_block, sum_block);
            
                            Simulink.BlockDiagram.arrangeSystem(block_name);
                        end
                    end
                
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
            if obj.R(in_num) == 0
                obj.load_Rout(Rp);
            else
                new_Rin_par = eval_parallel([obj.Rin_par(in_num), Rp]);
                obj.modify_Rin_par(new_Rin_par, in_num);
            end
        end

        function load_Cin(obj, Cp, in_num)
            % load parasitic Cp to input node
            if obj.R(in_num) == 0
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
    
                    % add BW as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', '1', 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');
                    
                    % add blocks model
                    add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                    set_param(block_name + "/Output Pole", 'p', 'BW');
    
                    % route blocks
                    delete_line(block_name, "Main Sum/1", "out1(t)/1");
                    add_line(block_name, "Main Sum/1", "Output Pole/1");
                    add_line(block_name, "Output Pole/1", "out1(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name);
                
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
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('BW');
                
                % reroute blocks
                delete_line(block_name, "Main Sum/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                add_line(block_name, "Main Sum/1", "out1(t)/1");

                % add blocks model
                delete_block(block_name + "/Output Pole");

                Simulink.BlockDiagram.arrangeSystem(block_name);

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
                if matches(obj.output_type, "current")
                    % calculate new Rout
                    new_Rout = eval_parallel([Rout_par, obj.R(1) + obj.Rin_par(1), obj.R(2) + obj.Rin_par(2)]);
                else
                    % calculate new Rout
                    new_Rout = eval_parallel([Rout_par, obj.inherent_Rout]);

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
    
                        % update model
                        obj.set_Av(new_Av, t);
                    end
                end
    
                % if BW exists, update its value
                if (obj.BW ~= Inf)
                    % calculate new BW
                    new_BW = 1/obj.Cout/new_Rout/2/pi;
                    obj.set_BW(new_BW);
                end

                % modify properties
                obj.Rout_par = Rout_par;
                obj.Rout = new_Rout;
            end
        end

        function modify_Rin_par(obj, Rin_par, in_num)
            if (Rin_par ~= Inf) && (Rin_par ~= obj.Rin_par(in_num))
                if matches(obj.output_type, "current")
                    % calculate new Rin
                    % NOTE: theoretically correct, but makes node impedance
                    % Rin/Rout mismatch
                    new_Rin = obj.inherent_Rin(in_num) + Rin_par;

                    % find the other input number
                    other_num = in_num*(-1) + 3;
    
                    % update Rout (but not Rout_par)
                    new_Rout = eval_parallel([obj.Rout_par, obj.R(in_num) + Rin_par, obj.R(other_num) + obj.Rin_par(other_num)]);
    
                    if (obj.BW ~= Inf)
                        % calculate new BW
                        new_BW = 1/new_Rout/obj.Cout/2/pi;
                        obj.set_BW(new_BW);
                    end
    
                    % refresh Rout node
                    obj.reload_Rout(new_Rout);

                    % modify properties
                    obj.Rout = new_Rout;
                    obj.Rin_par(in_num) = Rin_par;
                else
                    % calculate new Rin
                    new_Rin = eval_parallel([obj.inherent_Rin(in_num), Rin_par]);
                end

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
                if (obj.BW ~= Inf)
                    % calculate new BW
                    new_BW = 1/new_Cout/obj.Rout/2/pi;
                    obj.set_BW(new_BW);
                end
    
                % update Av's for all sumblk arms if we have capacitive divider
                test_array = [isinf(obj.R), isinf(obj.RL)];
                if prod(test_array, 'all')
                    for t = 1:1:length(obj.Av)
                        % calculate new Av
                        new_Av = obj.C(t)/new_Cout;
        
                        % adjust polarity of Av
                        if (obj.Av(t) < 0)
                            new_Av = -new_Av;
                        end
        
                        % update model
                        obj.set_Av(new_Av, t);
                    end
                end
    
                % modify properties
                obj.Cout_par = Cout_par;
                obj.Cout = new_Cout;
            end
        end

        %% modify VICM & VOCM
        function set_VICM(obj, VICM, in_num)
            % set the input common-mode level
            obj.VICM(in_num) = VICM;

            % if other ports are all set, make sure VICM is consistent
            % iff topology is a resistive adder!
            if all(isfinite(obj.R))
                % Vo = V1*(R2||RL)/(R1 + R2||RL) + V2*(R1||RL)/(R2 + R1||RL)
                % V1 = (Vo - V2*(R1||RL)/(R2 + R1||RL))*(R1 + R2||RL)/(R2||RL)
                other_num = in_num*(-1) + 3;
                VICM2 = obj.VICM(other_num);
                VOCM = obj.VOCM;
                if all(~isnan([VICM2, VOCM]))
                    R1 = obj.R(in_num); R2 = obj.R(other_num);
                    VICM1 = (VOCM - VICM2*eval_parallel([R1, obj.RL, obj.Rout_par])/(R2 + eval_parallel([R1, obj.RL, obj.Rout_par]))*...
                        (R1 + eval_parallel([R2, obj.RL, obj.Rout_par]))/eval_parallel([R2, obj.RL, obj.Rout_par]));
                    if (VICM1 ~= VICM)
                        error("ERROR: Setting VICM at port %d conflicts with pre-existing VICM%d and VOCM in %s resistive adder!", in_num, other_num, obj.unique_name);
                    end
                end
            end
        end

        function set_VOCM(obj, VOCM, ~)
            % set the output common-mode level
            obj.VOCM = VOCM;

            % if other ports are all set, make sure VOCM is consistent
            % iff topology is a resistive adder!
            if all(isfinite(obj.R)) && all(~isnan(obj.VICM))
                % Vo = V1*(R2||RL)/(R1 + R2||RL) + V2*(R1||RL)/(R2 + R1||RL)
                VICM1 = obj.VICM(1);
                VICM2 = obj.VICM(2);
                R1 = obj.R(1); R2 = obj.R(2);
                ideal_VOCM = VICM1*eval_parallel([R2, obj.RL, obj.Rout_par])/(R1 + eval_parallel([R2, obj.RL, obj.Rout_par])) + ...
                    VICM2*eval_parallel([R1, obj.RL, obj.Rout_par])/(R2 + eval_parallel([R1, obj.RL, obj.Rout_par]));
                if (ideal_VOCM ~= VOCM)
                    error("ERROR: Setting VOCM at conflicts with pre-existing VICM1 and VICM2 in %s resistive adder!", obj.unique_name);
                end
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
                    for loop_gain = obj.loopgain
                        loading_Rin = loading_Rin/(1 - loop_gain);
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
                    for loop_gain = obj.loopgain
                        loading_Cin = loading_Cin*(1 - loop_gain);
                    end
                end
            end
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_Av(obj, Av, in_num)
            % update tf model
            obj.tf.Numerator{in_num} = obj.tf.Numerator{in_num}.*Av./(obj.Av(in_num));

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            Av_str = "gain" + num2str(in_num);
            set_param(block_name, Av_str, num2str(abs(Av)));
            
            % modify parameters
            obj.Av(in_num) = Av;
        end

        function set_BW(obj, BW)                    
            % modify tf models
            s_BW = BW*2*pi;
            for t = 1:1:length(obj.Av)
                obj.tf.Denominator{t} = [1/s_BW 1];
            end
            
            % modify simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'BW', num2str(BW));

            % modify properties
            obj.BW = BW;
        end
    end
end