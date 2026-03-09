classdef VoltageSumFBClass < SumFBClass
    % This is a subclass of SumFBClass for a voltage sum or difference cell.
    % This adder is intended to be used in feedback.

    % NOTE: Designed for direct feedback usage (output port --> 2nd input
    % port).

    % Properties:
    %   Av [num array]: voltage gain for each summation input
    %   C [num array]: capacitance associated with each input arm (F)
    %   Cin_par [num array]: externally loaded shunt capacitance at each
    %       input node (F)
    %   Cout_par [num]: externally loaded shunt capacitance at output node
    %       (F)

    properties
        Av {mustBeNumeric} = [0, 0]
        C {mustBeNumeric} = [Inf, Inf]
    end

    properties (Hidden = true)
        Cin_par {mustBeNumeric} = [0, 0]
        Cout_par {mustBeNumeric} = 0
    end

    methods     
        %% CLASS CONSTRUCTOR
        function voltsum = VoltageSumFBClass(unique_name, sum_tf, operation, weight1, weight2, Coptimal, path)
            % size voltage adder
            voltsum@SumFBClass(unique_name, sum_tf, operation, path);
            [possible, sizing_chart] = evaluate_sumFB_V_C_adder(weight1, weight2, Coptimal, voltsum.PDK);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No voltage sum cell generated!\n");
            end
            voltsum.chart = sizing_chart;

            % extract parameters from sizing chart
            C1 = sizing_chart.C1; C2 = sizing_chart.C2;
            rin1 = Inf;
            rin2 = Inf;
            rout = Inf;
            cin1 = C1;
            cin2 = C2;
            cout = C1 + C2;
            Av1 = sizing_chart.Av1;
            Av2 = sizing_chart.Av2;

            if matches(operation, "-")
                Av2 = -Av2;
                cin2 = cin1;
            end

            % create Simulink block
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Voltage Adder', block_name);
            set_param(block_name + "/Main Sum", 'Inputs', "|+" + operation);

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name, 'LinkStatus', 'none');
            set_param(block_name, 'Av1', num2str(Av1));
            set_param(block_name, 'Av2', num2str(abs(Av2)));

            % update tf function of sumblk
            voltsum.tf.Numerator{1} = Av1;
            voltsum.tf.Numerator{2} = Av2;

            % set properties
            voltsum.Av(1) = Av1;
            voltsum.Av(2) = Av2;
            voltsum.C(1) = sizing_chart.C1;
            voltsum.C(2) = sizing_chart.C2;

            voltsum.Rin(1) = rin1;
            voltsum.Rin(2) = rin2;
            voltsum.Rout = rout;

            voltsum.Cin(1) = cin1;
            voltsum.Cin(2) = cin2;
            voltsum.Cout = cout;

            voltsum.inherent_Cin = [cin1, cin2];
            voltsum.inherent_Cout = cout;
            voltsum.inherent_Rin = [rin1, rin2];
            voltsum.inherent_Rout = rout;

            % always default value
            % voltsum.VOH = sizing_chart.VOH;
            % voltsum.VOL = sizing_chart.VOL;

            voltsum.input_type = "voltage";
            voltsum.output_type = "voltage";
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
            new_Cin_par = obj.Cin_par(in_num) + Cp;

            obj.modify_Cin_par(new_Cin_par, in_num);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            new_Cout_par = obj.Cout_par + Cp;
            
            obj.modify_Cout_par(new_Cout_par);
        end

        function unload_Cout(obj, ~)
            % unload output load
            % no output pole to unload

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            obj.Rout = Rout;
        end

        function modify_Rin(obj, Rin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            % modify property
            obj.Rin(in_num) = Rin;
        end

        function modify_Cin_par(obj, Cin_par, in_num)
            % NOTE: Cin_par refers to the parasitic capacitance not
            % contributed by C1 & C2
            % Cin*Rin is modeled in the output pole of the preceeding stage already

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

            if (Cout_par ~= obj.Cout) && (Cout_par > 0)
                % find new Cout
                new_Cout = obj.inherent_Cout + Cout_par;

                % calculate new gain
                new_Av1 = obj.C(1)/new_Cout;
                new_Av2 = obj.C(2)/new_Cout;
                if matches(obj.operation{1}, "-")
                    new_Av2 = -new_Av2;
                end
    
                % update model
                obj.set_Av(new_Av1, 1);
                obj.set_Av(new_Av2, 2);
    
                % modify properties
                obj.Cout_par = Cout_par;
                obj.Cout = new_Cout;
            end
        end

        %% GET IMPEDANCES --> only input port 2 is part of the loop!
        function loading_Rin = get_Rin(obj, in_num)
            % get Rin from the input node of this cell

            % consider the impedance transformation due to other FB loops
            loading_Rin = get_Rin@SumFBClass(obj, in_num);

            % Rin1 is not part of this sumblk's loop, but Rin2 is
            if (in_num == 2) && ~isempty(obj.loopgain)               
                % consider this sumblk's FB impedance transformation
                for i = 1:1:length(obj.loopgain)
                    loading_Rin = loading_Rin/(1 - obj.loopgain(i));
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

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_Av(obj, Av, in_num)
            if (obj.fz(1) == 0) || (obj.fz(2) == 0)
                error("Cannot set %'s Av%s due to DC zero! Modify parameter 'Cz' instead.", obj.unique_name, num2str(in_num));
            end

            % update tf model
            obj.tf.Numerator{in_num} = Av;

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            Av_str = "Av" + num2str(in_num);
            set_param(block_name, Av_str, num2str(abs(Av)));
            
            % modify parameters
            obj.Av(in_num) = Av;
        end
    end
end