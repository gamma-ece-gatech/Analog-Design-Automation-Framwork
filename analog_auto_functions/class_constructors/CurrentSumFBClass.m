classdef CurrentSumFBClass < SumFBClass
    % This is a subclass of SumFBClass for a current sum or difference cell.
    % This adder is intended to be used in feedback.

    % NOTE: Designed for direct feedback usage (output port --> 2nd input
    % port).
    
    % Properties:
    %   Ai [num array]: current gain for each summation input
    %   R [num array]: resistance associated with each input arm (Ohms)
    %   Rin_par [num array]: externally loaded shunt resistance at each
    %       input node (Ohms)
    %   Rout_par [num]: externally loaded shunt resistance at output node
    %       (Ohms)

    properties
        Ai {mustBeNumeric} = [0, 0]
        R {mustBeNumeric} = [Inf, Inf]
    end

    properties (Hidden = true)
        Rin_par {mustBeNumeric} = [Inf, Inf]
        Rout_par {mustBeNumeric} = Inf
    end

    methods     
        %% CLASS CONSTRUCTOR
        function currsum = CurrentSumFBClass(unique_name, sum_tf, operation, Rweight, path)
            % size current adder
            currsum@SumFBClass(unique_name, sum_tf, operation, path);
            [possible, sizing_chart] = evaluate_sumFB_I_R_adder(Rweight, currsum.PDK);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No current sum cell generated!\n");
            end
            currsum.chart = sizing_chart;

            % extract parameters from sizing chart
            R1 = sizing_chart.R1; R2 = sizing_chart.R2;
            rin1 = R1;
            rin2 = R2;
            rout = 1/(1/R1 + 1/R2);
            cin1 = 0;
            cin2 = 0;
            cout = 0;
            Ai1 = sizing_chart.Ai1;
            Ai2 = sizing_chart.Ai2;

            if matches(operation, "-")
                Ai2 = -Ai2;
                rin2 = rin1;
            end

            % create Simulink block
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Adder', block_name);
            set_param(block_name + "/Main Sum", 'Inputs', "|+" + operation);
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

            % always default value
            % voltsum.VOH = sizing_chart.VOH;
            % voltsum.VOL = sizing_chart.VOL;

            currsum.input_type = "current";
            currsum.output_type = "current";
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

            obj.modify_Cout(new_Cout);
        end

        function unload_Cout(obj, ~)
            % unload output load
            % do nothing, no BW right now

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout_par(obj, Rout_par, ~)
            % NOTE: Rout_par refers to the parasitic capacitance not
            % contributed by R1 & R2
            
            if (Rout_par ~= obj.Rout_par)
                % calculate new Rout
                new_Rout = eval_parallel([Rout_par, obj.inherent_Rout]);

                % modify properties
                obj.Rout_par = Rout_par;
                obj.Rout = new_Rout;
            end
        end

        function modify_Rin_par(obj, Rin_par, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            if (Rin_par ~= Inf) && (Rin_par ~= obj.Rin_par(in_num))

                % calculate new Rin
                new_Rin = eval_parallel([Rin_par, obj.inherent_Rin(in_num)]);

                % modify properties
                obj.Rin_par(in_num) = Rin_par;
                obj.Rin(in_num) = new_Rin;
            end
        end

        function modify_Cin(obj, Cin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Cin(in_num) = Cin;
        end

        function modify_Cout(obj, Cout, ~)
            % ignore output pole for now
            
            obj.Cout = Cout;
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

            % if 2 out of 3 port common modes are set, set the last one
            other_num = in_num*(-1) + 3;
            other_VICM = obj.VICM(other_num);
            VOCM = obj.VOCM;

            % we can only set another VICM/VOCM if exactly (2/3) ports are
            % already set
            if ~isnan(VOCM) 
                if isnan(other_VICM)
                    % other_VICM unset, VOCM set
                    other_VICM = obj.R(other_num)*(VOCM/obj.Rout - VICM/obj.R(in_num));
                    set_VICM@SumClass(obj, other_VICM, other_num);
                else
                    % both other_VICM and VOCM set. check that all
                    % common-mode levels are consistent with gains

                    % calculate expected this_VICM
                    this_VICM = obj.R(in_num)*(VOCM/obj.Rout - other_VICM/obj.R(other_num));

                    if (this_VICM ~= VICM)
                        warning('SoftCells:general', "WARNING: Setting VICM at port %d conflicts with existing VICM at port %d and VOCM in %s CurrentSumFBClass cell!", ...
                            in_num, other_num, obj.unique_name);
                    end
                end
            elseif ~isnan(other_VICM)
                % VOCM unset and other_VICM set
                VOCM = obj.Rout*(VICM/obj.R(in_num) + other_VICM/obj.R(other_num));
                obj.set_VOCM(VOCM);
            end
        end

        function set_VOCM(obj, VOCM, ~)
            % set the output common-mode level

            % if one of the VICMs is unset, set the other one using VOCM
            obj.VOCM = VOCM;

            % if 2 out of 3 port common modes are set, set the last one
            VICM1 = obj.VICM(1);
            VICM2 = obj.VICM(2);

            % we can only set one VICM if the other one is already set
            if ~isnan(VICM1)
                if isnan(VICM2)
                    % VICM1 is set and VICM2 is not set
                    VICM2 = obj.R(2)*(VOCM/obj.Rout - VICM1/obj.R(1));
                    obj.set_VICM(VICM2, 2);
                else
                    % VICM at both ports are set. check that all
                    % common-mode levels are consistent with gains

                    % calculate expected VOCM
                    expected_VOCM = obj.Rout*(VICM1/obj.R(1) + VICM2/obj.R(2));

                    if (expected_VOCM ~= VOCM)
                        warning('SoftCells:general', "WARNING: Setting VOCM conflicts with existing VICM's at input ports 1 and 2 in %s CurrentSumFBClass cell!", ...
                            obj.unique_name);
                    end
                end
            elseif ~isnan(VICM2)
                % VICM1 is unset and VICM2 is set
                VICM1 = obj.R(1)*(VOCM/obj.Rout - VICM2/obj.R(2));
                obj.set_VICM(VICM1, 1);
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
    end
end