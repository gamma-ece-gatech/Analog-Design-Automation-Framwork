classdef RzClass < SISOCellClass
    % This is a subclass of SISOCellClass for a resistance cell.
    % Input and output type are restricted.
    % It directly converts a current to a voltage using one node. As a
    % result, this cell has no output pole, which will be modeled instead
    % by its preceeding stage.

    % Additionally defines:
    %   1) Rz: impedance
    %   2) Rp: parasitic resistance at its single node
    %   3) Cp: parasitic capacitance at its single node

    properties
        Rz {mustBeNumeric} = Inf
        Rz_intentional {mustBeNumeric} = Inf
    end

    properties (Hidden = true)
        Rp {mustBeNumeric} = Inf
        Cp {mustBeNumeric} = 0
    end

    methods     
        %% CLASS CONSTRUCTOR
        function Rz = RzClass(unique_name, desired_Rz, expected_RL, differential, path)
            % user may choose minimum (magnitude) specifications
            % the expected load is used to calculate Rz from the desired
            % impedance

            % note: Gm & Av must be of the same polarity if both are defined!
            [possible, sizing_chart] = evaluate_Rz_resistor(desired_Rz, expected_RL);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No Rz cell generated!\n");
            end
            
            % get transfer function parameters
            R = sizing_chart.Rz;

            % DEFINE TRANSFER FUNCTION:
            Rz_tf = tf(R);

            % generate simulink model
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Impedance', block_name);

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none'); 
            set_param(block_name, 'Rz', num2str(R));
       
            % name tf model input and output uniquely
            Rz_tf.InputName = unique_name + "_in";
            Rz_tf.OutputName = unique_name + "_out";       
            
            % set Rz properties
            Rz@SISOCellClass(unique_name, Rz_tf, path);
            Rz.chart = sizing_chart;
    
            % set properties
            Rz.Rz = R;
            Rz.Rz_intentional = R;
            Rz.input_type = "current";
            Rz.output_type = "voltage";
            Rz.differential = differential;

            Rz.Rin = R;
            Rz.Rout = R;
            Rz.Cin = 0;
            Rz.Cout = 0;

            Rz.inherent_Rin = R;
            Rz.inherent_Rout = R;
            Rz.inherent_Cin = 0;
            Rz.inherent_Cout = 0;
        end
    end

    methods (Hidden = true)
        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output/input node
            new_Rp = eval_parallel([obj.Rp, Rp]);

            obj.modify_Rout_par(new_Rp);
        end

        function load_Rin(obj, Rp, ~)
            % load parasitic Rp to output/input node
            new_Rp = eval_parallel([obj.Rp, Rp]);

            obj.modify_Rin_par(new_Rp);
        end

        function load_Cin(obj, Cp, ~)
            % load parasitic Cp to output/input node
            new_Cp = obj.Cp + Cp;

            obj.modify_Cin_par(new_Cp);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output/input node
            new_Cp = obj.Cp + Cp;

            obj.modify_Cout_par(new_Cp);
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout_par(obj, Rp, ~)
            
            if (Rp ~= Inf) && (Rp ~= obj.Rp)
                % Rp modifies total Rz value
                new_Rz = eval_parallel([obj.Rz_intentional, Rp]);

                % update tf model
                obj.tf.Numerator{1} = new_Rz;

                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Rz', num2str(new_Rz));

                % update any cells connected to the input port
                src = obj.src_blocks{1};
                if ~isempty(src.block)
                    src_cell = src.block{1};
                    if ismethod(src_cell, "modify_Rout_par")
                        % find Rout_par for the src_cell without src_cell's
                        % inherent Rout
                        Rout_par_minus_src_intentional = extract_parallel(src_cell.inherent_Rout(src.port), new_Rz);
                        src_cell.modify_Rout_par(Rout_par_minus_src_intentional, src.port);
                    else
                        src_cell.modify_Rout(new_Rz, src.port);
                    end
                end

                % modify property
                obj.Rout = new_Rz;
                obj.Rin = new_Rz;
                obj.Rz = new_Rz;
                obj.Rp = Rp;
            end
        end

        function modify_Rin_par(obj, Rp, ~)
            
            if (Rp ~= Inf) && (Rp ~= obj.Rp)
                % Rp modifies total Rz value
                new_Rz = eval_parallel([obj.Rz_intentional, Rp]);

                % update tf model
                obj.tf.Numerator = new_Rz;

                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Rz', num2str(new_Rz));

                % update any cells connected to the output port
                dest = obj.dst_blocks{1};
                if ~isempty(dest.block)
                    dest_num = length(dest.block);
                    for g = 1:1:dest_num % immediently exit if dst_blocks is empty
                        dest_cell = dest.block{g};
                        if ismethod(dest_cell, "modify_Rin_par")
                            % find Rin_par for the dest_cell without dest_cell's
                            % inherent Rin
                            Rin_par_minus_dest_intentional = extract_parallel(dest_cell.inherent_Rin(dest.port(g)), new_Rz);
                            dest_cell.modify_Rin_par(Rin_par_minus_dest_intentional, dest.port(g));
                        else
                            dest_cell.modify_Rin(new_Rz, dest.port(g));
                        end
                    end
                end

                % modify property
                obj.Rout = new_Rz;
                obj.Rin = new_Rz;
                obj.Rz = new_Rz;
                obj.Rp = Rp;
            end
        end

        function modify_Cout_par(obj, Cp, ~)
            
            if (Cp ~= 0) && (Cp ~= obj.Cp)
                % update any cells connected to the input port
                src = obj.src_blocks{1};
                if ~isempty(src.block)
                    src_cell = src.block{1};
                    if ismethod(src_cell, "modify_Cout_par")
                        % find Cout_par for the src_cell without src_cell's
                        % inherent Cout
                        Cout_par_minus_src_intentional = Cp - src_cell.inherent_Cout(src.port);
                        src_cell.modify_Cout_par(Cout_par_minus_src_intentional, src.port);
                    else
                        src_cell.modify_Cout(Cp, src.port);
                    end
                end

                % modify property
                obj.Cout = Cp;
                obj.Cin = Cp;
                obj.Cp = Cp;
            end
        end

        function modify_Cin_par(obj, Cp, ~)
            
            if (Cp ~= 0) && (Cp ~= obj.Cp)
                % update any cells connected to the output port
                dest = obj.dst_blocks{1};
                if ~isempty(dest.block)
                    dest_num = length(dest.block);
                    for g = 1:1:dest_num % immediently exit if dst_blocks is empty
                        dest_cell = dest.block{g};
                        if ismethod(dest_cell, "modify_Cin_par")
                            % find Cin_par for the dest_cell without dest_cell's
                            % inherent Cin
                            Cin_par_minus_dest_intentional = Cp - dest_cell.inherent_Cin(dest.port(g));
                            dest_cell.modify_Cin_par(Cin_par_minus_dest_intentional, dest.port(g));
                        else
                            dest_cell.modify_Cin(Cp, dest.port(g));
                        end
                    end
                end

                % modify property
                obj.Cout = Cp;
                obj.Cin = Cp;
                obj.Cp = Cp;
            end
        end

        %% modify set_VICM & set_VOCM to account for shared node
        function set_VICM(obj, VICM, ~)
            % VICM = VOCM for this cell
            
            if isnan(obj.VICM)
                set_VICM@SISOCellClass(obj, VICM);

                % VICM and VOCM are actually the same node
                if isnan(obj.VOCM)
                    obj.set_VOCM(VICM);
                elseif (obj.VOCM ~= VICM)
                    error("ERROR: Setting VICM conflicts with existing VOCM in %s RzClass cell!\n", obj.unique_name);
                end   
            end
        end

        function set_VOCM(obj, VOCM, ~)
            % VICM = VOCM for this cell

            if isnan(obj.VOCM)
                set_VOCM@SISOCellClass(obj, VOCM);
                
                % VICM and VOCM are actually the same node
                if isnan(obj.VICM)
                    obj.set_VICM(VOCM);
                elseif (obj.VICM ~= VOCM)
                    error("ERROR: Setting VOCM conflicts with existing VICM in %s RzClass cell!\n", obj.unique_name);
                end  
            end
        end
    end
end