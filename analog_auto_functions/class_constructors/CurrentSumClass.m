classdef CurrentSumClass < SumClass
    % This is a subclass of SumClass for a current sum or difference cell.

    % Properties:
    %   Ai [num array]: current gain for each summation input
    %   R [num array]: resistance associated with each input arm (Ohms)
    %   BW [num]: bandwidth/output pole (Hz)
    %   Rin_par [num array]: externally loaded shunt resistance at each
    %       input node (Ohms)
    %   Rout_par [num]: externally loaded shunt resistance at output node
    %       (Ohms)

    properties
        Ai {mustBeNumeric} = [0, 0]
        R {mustBeNumeric} = [Inf, Inf]
        BW {mustBeNumeric} = Inf
    end

    properties (Hidden = true)
        Rin_par {mustBeNumeric} = [Inf, Inf]
        Rout_par {mustBeNumeric} = Inf
    end

    methods     
        %% CLASS CONSTRUCTOR
        function currsum = CurrentSumClass(unique_name, R1, R2, differential, path)
            % % check sign; right now currently only supports addition
            % if ~matches(operation, "+")
            %     error("Can only add currents in shunt. No current sum cell generated!\n");
            % end

            % NOTE: Currently only supports a gain of 1 in each branch!

            % create sumblk expression
            in1_route = unique_name + "_in1";
            in2_route = unique_name + "_in2";
            out_route = unique_name + "_out";
            sumblk_expression = out_route + " = " + in1_route + " + " + in2_route;
            sum_tf = sumblk(sumblk_expression);

            currsum@SumClass(unique_name, sum_tf, "+", path);

            % size current adder
            sizing_chart = evaluate_sum_I_R_adder(R1, R2, currsum.PDK);
            currsum.chart = sizing_chart;

            % extract parameters from sizing chart
            Ai1 = sizing_chart.Ai1;
            Ai2 = sizing_chart.Ai2;
            R1 = sizing_chart.R1;
            R2 = sizing_chart.R2;

            rin1 = R1;
            rin2 = R2;
            rout = Inf;
            cin1 = 0;
            cin2 = 0;
            cout = 0;

            % create Simulink block
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Adder', block_name);
            set_param(block_name + "/Main Sum", 'Inputs', "|++");
            set_param(block_name, 'gain1', num2str(Ai1));
            set_param(block_name, 'gain2', num2str(abs(Ai2)));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name, 'LinkStatus', 'none');

            % update tf function of sumblk
            currsum.tf.Numerator{1} = Ai1;
            currsum.tf.Numerator{2} = Ai2;

            % set properties
            currsum.Ai(1) = Ai1;
            currsum.Ai(2) = Ai2;
            currsum.R(1) = R1;
            currsum.R(2) = R2;

            currsum.Rin(1) = rin1;
            currsum.Rin(2) = rin2;
            currsum.Rout = rout;

            currsum.Cin(1) = cin1;
            currsum.Cin(2) = cin2;
            currsum.Cout = cout;

            currsum.inherent_Cin = [cin1, cin2];
            currsum.inherent_Cout = cout;
            currsum.inherent_Rin = [rin1, rin2];
            currsum.inherent_Rout = rout;

            currsum.input_type = "current";
            currsum.output_type = "current";
            currsum.differential = differential;
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            new_Rout_par = eval_parallel([obj.Rout_par, Rp]);

            obj.modify_Rout_par(new_Rout_par);
        end

        function load_Rin(obj, Rp, in_num)
            % load parasitic Rp to input node
            new_Rin_par = eval_parallel([obj.Rin_par(in_num), Rp]);

            obj.modify_Rin_par(new_Rin_par, in_num);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            new_Cout = obj.Cout + Cp;

            % load output pole
            if (obj.Rout > 0) && (obj.BW == Inf) && ~obj.unload_flag && (new_Cout > 0)
                % calculate new BW
                s_BW = 1/obj.Rout/new_Cout;
                new_BW = s_BW/2/pi;

                % modify tf models
                obj.tf.Denominator{1} = [(1/s_BW) 1];
                obj.tf.Denominator{2} = [(1/s_BW) 1];

                % add loading pole to Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % add BW as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(new_BW), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');
                
                % add pole before output of curr_sum block
                add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                set_param(block_name + "/Output Pole", 'p', 'BW');
                delete_line(block_name, "Main Sum/1", "out1(t)/1");
                add_line(block_name, "Output Pole/1", "out1(t)/1");
                add_line(block_name, "Main Sum/1", "Output Pole/1");
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % modify properties
                obj.BW = new_BW;
                obj.Cout = new_Cout;
            else
                obj.modify_Cout(new_Cout);
            end
        end

        function unload_Cout(obj, ~)
            % unload output load

            % removes BW from response
            if (obj.BW ~= Inf)
                % modify tf models
                obj.tf.Denominator{1} = 1;
                obj.tf.Denominator{2} = 1;

                % modify the simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('BW');

                % remove pole before output of curr_sum block                
                delete_line(block_name, "Main Sum/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                delete_block(block_name + "/Output Pole");
                add_line(block_name, "Main Sum/1", "out1(t)/1");
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % reset properties
                obj.BW = Inf;
            end

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout_par(obj, Rout_par, ~)
            % NOTE: assume summation point is virtual gnd node
            
            if (Rout_par ~= obj.Rout_par) && (Rout_par ~= Inf)
                % calculate new Rout
                new_Rout = eval_parallel([Rout_par, obj.R(1) + obj.Rin_par(1), obj.R(2) + obj.Rin_par(2)]);

                if (obj.BW ~= Inf)
                    % calculate new BW
                    new_BW = 1/new_Rout/obj.Cout/2/pi;
                    obj.set_BW(new_BW);
                end

                % NOTE: assume output node is virtual gnd node!
                % scale Ai by Rin/Rout
                % current --> voltage (x Ri) --> current (1/Rout)
                for i = 1:1:length(obj.Ai)
                    obj.set_Ai(obj.Rin(i)/new_Rout, i);
                end

                % modify properties
                obj.Rout = new_Rout;
                obj.Rout_par = obj.Rout_par;
            end
        end

        function modify_Rin_par(obj, Rin_par, in_num)
            % NOTE: assume summation point is virtual gnd node
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            if (Rin_par ~= obj.Rin_par(in_num)) && (Rin_par ~= Inf)
                % find the other input number
                other_num = in_num*(-1) + 3;
    
                % update Rout (but not Rout_par)
                new_Rout = eval_parallel([obj.Rout_par, obj.R(in_num) + Rin_par, obj.R(other_num) + obj.Rin_par(other_num)]);

                if (obj.BW ~= Inf) && (new_Rout ~= Inf)
                    % calculate new BW
                    new_BW = 1/new_Rout/obj.Cout/2/pi;
                    obj.set_BW(new_BW);
                end

                % refresh Rout node
                obj.reload_Rout(new_Rout);
    
                % calculate new Rin
                % NOTE: theoretically correct, but makes node impedance
                % Rin/Rout mismatch
                new_Rin_this = obj.R(in_num) + Rin_par;

                % modify properties
                obj.Rout = new_Rout;
                obj.Rin(in_num) = new_Rin_this;
                obj.Rin_par(in_num) = Rin_par;

                % scale Ai by Rin/Rout
                for i = 1:1:length(obj.Ai)
                    obj.set_Ai(obj.Rin(i)/new_Rout, i);
                end
            end
        end

        function modify_Cout(obj, Cout, ~)
            if (Cout ~= obj.Cout)
                
                if (obj.BW ~= Inf) && (obj.Rout > 0)
                    % recalculate BW
                    new_BW = 1/obj.Rout/Cout/2/pi;
                    obj.set_BW(new_BW);
                end
               
                % modify property
                obj.Cout = Cout;
            end
        end

        %% modify VICM & VOCM
        function set_VICM(obj, VICM, in_num)
            % set the input common-mode level
            obj.VICM(in_num) = VICM;

            % if other ports are all set, make sure VICM is consistent
            other_num = in_num*(-1) + 3;
            VICM2 = obj.VICM(other_num);
            VOCM = obj.VOCM;
            if all(~isnan([VICM2, VOCM]))
                % Vo = V1*(R2||RL)/(R1 + R2||RL) + V2*(R1||RL)/(R2 + R1||RL)
                % V1 = (Vo - V2*(R1||RL)/(R2 + R1||RL))*(R1 + R2||RL)/(R2||RL)
                R1 = obj.R(in_num); R2 = obj.R(other_num);
                RL = obj.Rout_par;
                VICM1 = (VOCM - VICM2*eval_parallel([R1, RL])/(R2 + eval_parallel([R1, RL]))*(R1 + eval_parallel([R2, RL]))/eval_parallel([R2, RL]));
                if (VICM1 ~= VICM)
                    error("ERROR: Setting VICM at port %d conflicts with pre-existing VICM%d and VOCM in %s current adder!", in_num, other_num, obj.unique_name);
                end
            end
        end

        function set_VOCM(obj, VOCM, ~)
            % set the output common-mode level
            obj.VOCM = VOCM;

            % if other ports are all set, make sure VOCM is consistent
            if all(~isnan(obj.VICM))
                % Vo = V1*(R2||RL)/(R1 + R2||RL) + V2*(R1||RL)/(R2 + R1||RL)
                VICM1 = obj.VICM(1);
                VICM2 = obj.VICM(2);
                R1 = obj.R(1); R2 = obj.R(2);
                RL = obj.Rout_par;
                ideal_VOCM = VICM1*eval_parallel([R2, RL])/(R1 + eval_parallel([R2, RL])) + VICM2*eval_parallel([R1, RL])/(R2 + eval_parallel([R1, RL]));
                if (ideal_VOCM ~= VOCM)
                    error("ERROR: Setting VOCM at conflicts with pre-existing VICM1 and VICM2 in %s current adder!", obj.unique_name);
                end
            end
        end

        function loading_Rin = get_Rin(obj, in_num)
            % for now, assume output node is ac gnd when probing Zin
            loading_Rin = eval_parallel([obj.R(in_num), obj.Rin_par(in_num)]);
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_Ai(obj, Ai, in_num)
            % update tf model
            obj.tf.Numerator{in_num} = Ai; 

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            Ai_str = "gain" + num2str(in_num);
            set_param(block_name, Ai_str, num2str(abs(Ai)));
            
            % modify parameters
            obj.Ai(in_num) = Ai;
        end

        function set_BW(obj, BW)
            % update tf model
            s_BW = BW*2*pi;
            obj.tf.Denominator{1} = [1/s_BW 1];
            obj.tf.Denominator{2} = [1/s_BW 1];

            % update simulink models
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'BW', num2str(BW));

            % modify properties
            obj.BW = BW;
        end
    end
end