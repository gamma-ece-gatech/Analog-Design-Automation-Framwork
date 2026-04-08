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
            [possible, sizing_chart] = evaluate_sum_I_R_adder(R1, R2, currsum.PDK);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No current sum cell generated!\n");
            end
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

        function load_Cin(obj, Cp, in_num)
            % load parasitic Cp to input node
            new_Cin = obj.Cin(in_num) + Cp;

            obj.modify_Cin(new_Cin, in_num);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            new_Cout = obj.Cout + Cp;

            % load output pole
            if (obj.Rout > 0) && (obj.BW == Inf) && ~obj.unload_flag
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

                % scale Ai by 1/Rout
                for i = 1:1:length(obj.Ai)
                    obj.set_Ai(1/new_Rout, i);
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

                if (obj.BW ~= Inf)
                    % calculate new BW
                    new_BW = 1/new_Rout/obj.Cout/2/pi;
                    obj.set_BW(new_BW);
                end

                % scale Ai by 1/Rout
                for i = 1:1:length(obj.Ai)
                    obj.set_Ai(1/new_Rout, i);
                end
    
                % calculate new Rin
                % NOTE: theoretically correct, but makes node impedance
                % Rin/Rout mismatch
                new_Rin_this = obj.R(in_num) + Rin_par;

                % modify properties
                obj.Rout = new_Rout;
                obj.Rin(in_num) = new_Rin_this;
                obj.Rin_par(in_num) = Rin_par;
            end
        end

        function modify_Cin(obj, Cin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Cin(in_num) = Cin;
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

            % if VOCM is unset, use VICM to calculate VOCM
            obj.VICM(in_num) = VICM;

            % % if 2 out of 3 port common modes are set, set the last one
            % other_num = in_num*(-1) + 3;
            % other_VICM = obj.VICM(other_num);
            % VOCM = obj.VOCM;
            % 
            % % we can only set another VICM/VOCM if exactly (2/3) ports are
            % % already set
            % if ~isnan(VOCM)
            %     if isnan(other_VICM)
            %         % other_VICM unset, VOCM set
            %         other_VICM = obj.R(other_num)*(VOCM/obj.Rout - VICM/obj.R(in_num));
            %         set_VICM@SumClass(obj, other_VICM, other_num);
            %     else
            %         % both other_VICM and VOCM set. check that all
            %         % common-mode levels are consistent with gains
            % 
            %         % calculate expected this_VICM
            %         this_VICM = obj.R(in_num)*(VOCM/obj.Rout - other_VICM/obj.R(other_num));
            % 
            %         if (this_VICM ~= VICM)
            %             warning('SoftCells:general', "WARNING: Setting VICM at port %d conflicts with existing VICM at port %d and VOCM in %s CurrentSumClass cell!", ...
            %                 in_num, other_num, obj.unique_name);
            %         end
            %     end
            % elseif ~isnan(other_VICM)
            %     % VOCM unset and other_VICM set
            %     VOCM = obj.Rout*(VICM/obj.R(in_num) + other_VICM/obj.R(other_num));
            %     obj.set_VOCM(VOCM);
            % end
        end

        function set_VOCM(obj, VOCM, ~)
            % set the output common-mode level

            % if one of the VICMs is unset, set the other one using VOCM
            obj.VOCM = VOCM;

            % % if 2 out of 3 port common modes are set, set the last one
            % VICM1 = obj.VICM(1);
            % VICM2 = obj.VICM(2);
            % 
            % % we can only set one VICM if the other one is already set
            % if ~isnan(VICM1)
            %     if isnan(VICM2)
            %         % VICM1 is set and VICM2 is not set
            %         VICM2 = obj.R(2)*(VOCM/obj.Rout - VICM1/obj.R(1));
            %         obj.set_VICM(VICM2, 2);
            %     else
            %         % VICM at both ports are set. check that all
            %         % common-mode levels are consistent with gains
            % 
            %         % calculate expected VOCM
            %         expected_VOCM = obj.Rout*(VICM1/obj.R(1) + VICM2/obj.R(2));
            % 
            %         if (expected_VOCM ~= VOCM)
            %             warning('SoftCells:general', "WARNING: Setting VOCM conflicts with existing VICM's at input ports 1 and 2 in %s CurrentSumClass cell!\n", ...
            %                 obj.unique_name);
            %         end
            %     end
            % elseif ~isnan(VICM2)
            %     % VICM1 is unset and VICM2 is set
            %     VICM1 = obj.R(1)*(VOCM/obj.Rout - VICM2/obj.R(2));
            %     obj.set_VICM(VICM1, 1);
            % end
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