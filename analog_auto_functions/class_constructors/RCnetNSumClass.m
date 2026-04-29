classdef RCnetNSumClass < NSumClass
    % This is a subclass of NSumClass for an RC network adder.
    % This adder is intended to be used in direct feedback only.
    % This adder allows us to specify the parallel R & C network that
    % connects each input port to the summing node. Supports 2 or more
    % input arms.

    % NOTE: Since this RC network is designed to be placed in direct
    % negative feedback, any parasitic RCs at the input and output of the
    % op-amp will cancel out of the closed-loop gain of ~Av1/Av2. Thus,
    % their effects are not modeled for simplicity.

    % Properties:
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
        function arbsum = RCnetNSumClass(unique_name, op_array, R_array, C_array, output_type, differential, path)
            % check that op_array, R_array, and C_array are of the same length
            arm_num = length(op_array);
            if arm_num ~= length(R_array) || arm_num ~= length(C_array)
                error('Input arrays must all be of the same length.');
            end

            % check that output type is either current or voltage
            if ~matches(output_type, "current") && ~matches(output_type, "voltage")
                error('Output type must be current or voltage!');
            end

            % create sumblk expression
            sumblk_expression = unique_name + "_out =";
            for i = 1:1:arm_num
                sumblk_expression = sprintf("%s %s %s_in%d", sumblk_expression, op_array{i}, unique_name, i);
            end
            sum_tf = sumblk(sumblk_expression);

            % create soft cell object
            arbsum@NSumClass(unique_name, arm_num, path);
            arbsum.tf = sum_tf;
            arbsum.operation = op_array;

            % size RC network
            sizing_chart = evaluate_Nsum_arbRC_branch(R_array, C_array, arbsum.PDK);

            % update properties
            arbsum.R = R_array;
            arbsum.C = C_array;

            % special case where VOCM is shunted to ground
            if all(R_array == Inf) && (RL ~= Inf)
                arbsum.VOCM = 0;
            end

            % extract sizing chart parameters
            Av = sizing_chart.Av;
            BW = sizing_chart.BW;
            fz = sizing_chart.fz;

            rin = sizing_chart.Rin;
            cin = sizing_chart.Cin;
            rout = sizing_chart.Rout;
            cout = sizing_chart.Cout;

            % adjust gain polarity
            for i = 1:1:arm_num
                if matches(op_array{i}, '-')
                    Av(i) = -Av(i);
                end
            end

            % calculate transconductance
            if ~isinf(rout) && matches(output_type, "current")
                Av = Av./rout;
            % else
            %     Av = Av./cout;
            end

            % modify mask
            block_name = path + "/" + unique_name;
            main_sum = block_name + "/Main Sum";
            objMask = Simulink.Mask.get(block_name);
            op_string = strjoin(cellstr(op_array), '');
            set_param(main_sum, 'Inputs', "|" + op_string); % first + is for offset

            % change mask icon to that of Main Sum's instead of a DAC icon
            objMask.BlockDVGIcon = ''; % remove icon image
            objMask.Display = "block_icon('Main Sum')"; % set icon to Main Sum's
            
            % rescale mask icon to the same size as Main Sum & copy port
            % positions too 
            sum_dim = get_param(main_sum, 'Position');
            set_param(block_name, 'Position', sum_dim);

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name, 'LinkStatus', 'none');

            % add zero & poles if necessary
            if (BW ~= Inf)
                % update tf model
                for i = 1:1:arm_num
                    arbsum.tf.Denominator{i} = [1/(2*pi*BW) 1];
                end
    
                % add BW as mask parameter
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

            for i = 1:1:arm_num
                if (fz(i) == 0) % always already has a BW
                    % update tf model
                    arbsum.tf.Numerator{i} = [Av(i) 0];
    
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
                    % update tf model
                    arbsum.tf.Numerator{i} = Av(i).*[1/(2*pi*fz(i)) 1];
    
                    % add fz as mask parameter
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
                else
                    % update tf model
                    arbsum.tf.Numerator{i} = Av(i);
                end

                % update simulink model for gain
                set_param(block_name, sprintf('gain%d', i), num2str(abs(Av(i))));
            end

            % set sizing chart
            arbsum.chart = sizing_chart;

            % set properties
            arbsum.Av = Av;
            arbsum.BW = BW;
            arbsum.fz = fz;

            arbsum.Rin = rin;
            arbsum.Rout = rout;
            arbsum.Cin = cin;
            arbsum.Cout = cout;

            arbsum.inherent_Cin = cin;
            arbsum.inherent_Cout = cout;
            arbsum.inherent_Rin = rin;
            arbsum.inherent_Rout = rout;

            arbsum.Rin_par = Inf(1, arm_num);
            arbsum.Cin_par = zeros(1, arm_num);

            arbsum.input_type = "voltage";
            arbsum.output_type = output_type;
            arbsum.differential = differential;
        end      

        function set_Fs(obj, Fs)
            block_name = obj.path + "/" + obj.unique_name;
            catch_flag = zeros(1, obj.N);
            for i = 1:1:obj.N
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
    
                % if zeros don't exist, add them to the system
                % this can only happen for the case of the cap divider
                if all(isinf(obj.R)) && any(isinf(obj.fz))
                    % add DC zeros to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    
                    for i = 1:1:obj.N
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
                
                    % by setting obj.fz == 0, we let modify_Rout_par
                    % automatically calculate the new gain values
                    obj.fz = zeros(1, obj.N);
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
                for i = 1:1:obj.N
                    obj.tf.Denominator{i} = 1;
                end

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
            if (obj.Rout_par ~= Rout_par) && (Rout_par ~= Inf)
                if matches(obj.output_type, "current")
                    % calculate new Rout
                    new_Rout = eval_parallel([Rout_par, obj.R + obj.Rin_par]);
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

                    % modify properties
                    obj.Rin_par(in_num) = Rin_par;
                    obj.Rin(in_num) = new_Rin;
    
                    % update Rout (but not Rout_par)
                    new_Rout = eval_parallel([obj.Rout_par, obj.R + obj.Rin_par]);
    
                    if (obj.BW ~= Inf)
                        % calculate new BW
                        new_BW = 1/new_Rout/obj.Cout/2/pi;
                        obj.set_BW(new_BW);
                    end
    
                    % refresh Rout node
                    obj.reload_Rout(new_Rout);
                    obj.Rout = new_Rout;
                else
                    % calculate new Rin
                    new_Rin = eval_parallel([obj.inherent_Rin(in_num), Rin_par]);

                    % modify properties
                    obj.Rin_par(in_num) = Rin_par;
                    obj.Rin(in_num) = new_Rin;
                end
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
                test_array = isinf(obj.R);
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
                other_VICM = obj.VICM;
                other_VICM(in_num) = [];
                if all(~isnan([other_VICM, obj.VOCM]))
                    ideal_VICM = obj.VOCM;
                    otherN = 1:1:obj.N;
                    otherN(in_num) = [];
                    for i = otherN
                        otherRs = obj.R;
                        otherRs(i) = [];
                        ideal_VICM = ideal_VICM - obj.VICM(i)*eval_parallel([otherRs, obj.Rout_par])/(obj.R(i) + eval_parallel([otherRs, obj.Rout_par]));
                    end
                    otherRs = obj.R;
                    otherRs(in_num) = [];
                    ideal_VICM = ideal_VICM*(obj.R(in_num) + eval_parallel([otherRs, obj.Rout_par]))/eval_parallel([otherRs, obj.Rout_par]);
                    if (ideal_VICM ~= VICM)
                        error("ERROR: Setting VICM at port %d conflicts with pre-existing VICMs and VOCM in %s resistive adder!", in_num, obj.unique_name);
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
                ideal_VOCM = 0;
                for i = 1:1:obj.N
                    otherRs = obj.R;
                    otherRs(i) = [];
                    ideal_VOCM = ideal_VOCM + obj.VICM(i)*eval_parallel([otherRs, obj.Rout_par])/(obj.R(i) + eval_parallel([otherRs, obj.Rout_par]));
                end
                if (ideal_VOCM ~= VOCM)
                    error("ERROR: Setting VOCM at conflicts with pre-existing VICMs in %s resistive adder!", obj.unique_name);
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
            set_Av@NSumClass(obj, Av, in_num);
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