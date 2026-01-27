classdef integCoClass < SISOCellClass
    % This is a subclass of SISOCellClass for a integrator cell.
    % Actual zco, BW, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % This topology has voltage-type output and either current or
    % voltage-type input.

    % This is a special type of integrator with K = 1 that models a load 
    % capacitor with some ESR. This cell is intended to be the last/output 
    % cell of a system. As a result, the only output this cell accepts is 
    % an IVSink object. 

    % Properties:
    %   fo [num]: output capacitor pole / bandwidth (Hz)
    %   zco [num]: ESR zero (Hz)
    %   fld [num]: loading / non-dominant pole (Hz)
    %   Co [num]: output capacitance value (F)

    properties
        Co {mustBeNumeric}
        fo {mustBeNumeric} = Inf % dominant pole
        zco {mustBeNumeric} = Inf % ESR zero
        fld {mustBeNumeric} = Inf % non-dominant pole
    end

    properties (Hidden = true)
        Rp {mustBeNumeric} = Inf
        Cp {mustBeNumeric} = 0
        Rin_par {mustBeNumeric} = Inf
        Cin_par {mustBeNumeric} = 0
        Rout_par {mustBeNumeric} = Inf
        Cout_par {mustBeNumeric} = 0
    end

    methods    
        %% CLASS CONSTRUCTOR
        function integ = integCoClass(unique_name, Co, Resr, input_type, path)
            % user may choose minimum specifications
            integ@SISOCellClass(unique_name, tf(1), path);

            % size capacitor such to try to meet BW given Rout
            % [possible, sizing_chart] = evaluate_integCo(BW, Rout, Resr, integ.PDK);
            % if ~possible
            %     error("This combination of specifications is not possible to implement in hardware. No integCo cell generated!");
            % end

            % get tf parameters
            % Co = sizing_chart.Co;
            % zco = sizing_chart.zco;
            
            % NO SIZING:
            zco = 1/2/pi/Co/Resr;
            sizing_chart = struct('topology', 'output capacitor', 'Co', Co, 'Resr', Resr, 'VOH', Inf, 'VOL', -Inf);

            % DEFINE TRANSFER FUNCTION
            integ_tf = tf([1/(zco*2*pi) 1], 1);
            
            % name tf model input and output uniquely
            integ_tf.InputName = unique_name + "_in";
            integ_tf.OutputName = unique_name + "_out";
        
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Integrator', block_name);

            % modify block parameters
            set_param(block_name, 'K', num2str(1)); 
            set_param(block_name, 'LinkStatus','none'); 

            % add zco to integrator block
            % add zco as mask parameter
            objMask = Simulink.Mask.get(block_name);
            objMask.addParameter('Type', 'edit', 'Name', 'zco', 'Value', num2str(zco), 'Prompt', 'ESR Zero (Hz)', 'Container', 'ParameterGroupVar');

            % add zero to Simulink model
            add_block('analog_soft_cells/Zero', block_name + "/ESR Zero");
            set_param(block_name + "/ESR Zero", 'z', 'zco');
            
            % route zero block
            delete_line(block_name, "in1(t)/1", "Integ/1");
            add_line(block_name, "in1(t)/1", "ESR Zero/1");
            add_line(block_name, "ESR Zero/1", "Integ/1");

            Simulink.BlockDiagram.arrangeSystem(block_name);
           
            % set integ's parameters
            integ.chart = sizing_chart;
            integ.tf = integ_tf;
  
            integ.input_type = input_type;
            integ.output_type = "voltage";

            integ.Rin = Inf;
            integ.Rout = Inf;
            integ.Cin = Co;
            integ.Cout = Co;

            integ.inherent_Rin = Inf;
            integ.inherent_Rout = Inf;
            integ.inherent_Cin = Co;
            integ.inherent_Cout = Co;

            % set parameters
            integ.Co = Co;
            integ.zco = zco;

            % set headroom limits
            integ.VOH = sizing_chart.VOH;
            integ.VOL = sizing_chart.VOL;
        end

        %% LOAD NODE IMPEDANCES
        function load_Rin(obj, Rp, ~)
            % load parasitic Rp to output/input node
            new_Rp = eval_parallel([obj.Rp, Rp]);

            if isfinite(Rp)
                % additionally must load this Rp to any connected cells on
                % the input side, because input node == output node
                % physically

                % % update any cells connected to the output port
                % dest = obj.dst_blocks{1};
                % if ~isempty(dest.block)
                %     dest_num = length(dest.block);
                %     for g = 1:1:dest_num % immediently exit if dst_blocks is empty
                %         dest_cell = dest.block{g};
                %         dest_cell.load_Rin(Rp, dest.port(g))
                %     end
                % end

                % if there is no fo pole, add it to the system
                % create pole in simulink and then let modify_Rp calculate
                % the true values
                if isinf(obj.fo)
                    % add loading pole to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
        
                    % add BW as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'fo', 'Value', num2str(1), 'Prompt', 'Output Capacitor Pole (Hz)', 'Container', 'ParameterGroupVar');
    
                    % add pole to Simulink model
                    add_block('analog_soft_cells/Pole', block_name + "/Co Pole");
                    set_param(block_name + "/Co Pole", 'p', 'fo');
                    
                    % route pole block
                    delete_line(block_name, "ESR Zero/1", "Integ/1");
                    add_line(block_name, "Co Pole/1", "Integ/1");
                    add_line(block_name, "ESR Zero/1", "Co Pole/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name);

                    % let modify_Rp calculate fo's value
                    obj.fo = 1;
                end
    
                % modify properties
                obj.modify_Rp(new_Rp);
            end
        end

        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output/input node
            new_Rp = eval_parallel([obj.Rp, Rp]);

            if isfinite(Rp)
                % additionally must load this Rp to any connected cells on
                % the output side, because input node == output node
                % physically
    
                % modify properties
                obj.modify_Rp(new_Rp);

                % % update any cells connected to the input port
                % src = obj.src_blocks{1};
                % if ~isempty(src.block)
                %     % load sourcing cells with Rp as well
                %     src_cell = src.block{1};
                %     src_cell.load_Rout(Rp, src.port);
                % end
            end
        end

        function load_Cin(obj, Cp, ~)
            % load parasitic Cp to output/input node
            new_Cp = obj.Cp + Cp;

            if (Cp > 0)
                % additionally must load this Cp to any connected cells on
                % the output side, because input node == output node
                % physically
    
                % modify properties
                obj.modify_Cp(new_Cp);

                % % update any cells connected to the output port
                % dest = obj.dst_blocks{1};
                % if ~isempty(dest.block)
                %     dest_num = length(dest.block);
                %     for g = 1:1:dest_num % immediently exit if dst_blocks is empty
                %         dest_cell = dest.block{g};
                %         dest_cell.load_Cin(Cp, dest.port(g))
                %     end
                % end
            end
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output/input node
            new_Cp = obj.Cp + Cp;

            if (Cp > 0)
                % additionally must load this Cp to any connected cells on
                % the input side, because input node == output node
                % physically

                % % update any cells connected to the input port
                % src = obj.src_blocks{1};
                % if ~isempty(src.block)
                %     % load sourcing cells with Rp as well
                %     src_cell = src.block{1};
                %     src_cell.load_Cout(Cp, src.port);
                % end

                % if there is no fld pole, add it to the system
                % create pole in simulink and then let modify_Cp calculate
                % the true values
                if isinf(obj.fld) && (obj.Rp ~= Inf)
                    % add loading pole to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
        
                    % add BW as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'fld', 'Value', num2str(1), 'Prompt', 'Loading Pole (Hz)', 'Container', 'ParameterGroupVar');
    
                    % add pole to Simulink model
                    add_block('analog_soft_cells/Pole', block_name + "/Loading Pole");
                    set_param(block_name + "/Loading Pole", 'p', 'fld');
                    
                    % route pole block
                    delete_line(block_name, "Integ/1", "out1(t)/1");
                    add_line(block_name, "Integ/1", "Loading Pole/1");
                    add_line(block_name, "Loading Pole/1", "out1(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name);

                    % let modify_Cp calculate fo's value
                    obj.fld = 1;
                end
    
                % modify properties
                obj.modify_Cp(new_Cp);
            end
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rin_par(obj, Rp, ~)
            % update any cells connected to the output port
            dest = obj.dst_blocks{1};
            if ~isempty(dest.block)
                dest_num = length(dest.block);
                for g = 1:1:dest_num % immediently exit if dst_blocks is empty
                    % load destination cells with Rp as well
                    dest_cell = dest.block{g};
                    try
                        Rin_other = extract_parallel(obj.Rp, dest_cell.Rin(dest.port(g)));
                        new_Rin = eval_parallel([Rin_other, Rp]);
                        dest_cell.modify_Rin(new_Rin, dest.port(g));
                    catch
                        Rin_par_other = extract_parallel(obj.Rp, dest_cell.Rin_par(dest.port(g)));
                        new_Rin_par = eval_parallel([Rin_par_other, Rp]);
                        dest_cell.modify_Rin_par(new_Rin_par, dest.port(g));
                    end
                end
            end

            % modify Rp
            obj.modify_Rp(Rp);
        end
        
        function modify_Rout_par(obj, Rp, ~)
            % update any cells connected to the input port
            src = obj.src_blocks{1};
            if ~isempty(src.block)
                % load sourcing cells with Rp as well
                src_cell = src.block{1};
                try
                    Rout_other = extract_parallel(obj.Rp, dest_cell.Rout(dest.port(g)));
                    new_Rout = eval_parallel([Rout_other, Rp]);
                    src_cell.modify_Rout(new_Rout, src.port);
                catch
                    Rout_par_other = extract_parallel(obj.Rp, src_cell.Rout_par(src.port));
                    new_Rout_par = eval_parallel([Rout_par_other, Rp]);
                    src_cell.modify_Rout_par(new_Rout_par, src.port);
                end
            end

            % modify Rp
            obj.modify_Rp(Rp);
        end

        function modify_Cin_par(obj, Cp, ~)
            % update any cells connected to the output port
            dest = obj.dst_blocks{1};
            if ~isempty(dest.block)
                dest_num = length(dest.block);
                for g = 1:1:dest_num % immediently exit if dst_blocks is empty
                    % load destination cells with Cp as well
                    dest_cell = dest.block{g};
                    try
                        new_Cin_par = dest_cell.Cin_par(dest.port(g)) - obj.Cp + Cp;
                        dest_cell.modify_Cin_par(new_Cin_par, dest.port(g));
                    catch
                        new_Cin = dest_cell.Cin(dest.port(g)) - obj.Cp + Cp;
                        dest_cell.modify_Cin(new_Cin, dest.port(g));
                    end
                end
            end

            % modify Cp
            obj.modify_Cp(Cp);
        end
        
        function modify_Cout_par(obj, Cp, ~)
            % update any cells connected to the input port
            src = obj.src_blocks{1};
            if ~isempty(src.block)
                % load sourcing cells with Cp as well
                src_cell = src.block{1};
                try
                    new_Cout = src_cell.Cout(src.port) - obj.Cp + Cp;
                    src_cell.modify_Cout(new_Cout, src.port);
                catch
                    new_Cout_par = src_cell.Cout_par(src.port) - obj.Cp + Cp;
                    src_cell.modify_Cout_par(new_Cout_par, src.port);
                end
            end

            % modify Cp
            obj.modify_Cp(Cp);
        end

        function modify_Cp(obj, Cp)
            % NOTE: the loading function with ensure Cp ~= 0 and Cp ~=
            % obj.Cp

            % calculate new Cin/Cout
            ctotal= obj.Co + Cp;

            if isfinite(obj.fld)
                % calculate new fld
                s_fld = 1/Cp/obj.chart.Resr;
                new_fld = s_fld/2/pi;
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'fld', num2str(new_fld));
    
                % update tf model
                if isfinite(obj.fo)
                    % calculate new fo
                    s_fo = 1/obj.Rin/ctotal;
                    new_fo = s_fo/2/pi;
    
                    % update tf model
                    obj.tf.Denominator = [1/(s_fo*s_fld) (1/s_fld + 1/s_fo) 1];
    
                    % update simulink model
                    set_param(block_name, 'fo', num2str(new_fo));
    
                    % modify properties
                    obj.fo = new_fo;
                else
                    % update tf model
                    obj.tf.Denominator = [1/s_fld 1];
                end

                % modify property
                obj.fld = new_fld;

            elseif isfinite(obj.fo)
                % calculate new fo
                s_fo = 1/obj.Rin/ctotal;
                new_fo = s_fo/2/pi;

                % update tf model
                obj.tf.Denominator = [1/s_fo 1];

                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'fo', num2str(new_fo));

                % modify properties
                obj.fo = new_fo;
            end

            % modify property
            obj.Cp = Cp;
            obj.Cin_par = Cp;
            obj.Cout_par = Cp;
            obj.Cin = ctotal;
            obj.Cout = ctotal;
        end

        function modify_Rp(obj, Rp)
            % NOTE: the loading function with ensure Rp ~= 0 and Rp ~=
            % obj.Rp

            if matches(obj.input_type, "current")
                % update the gain, which is just Rp
                % update tf model
                obj.tf.Numerator = Rp.*[1/(obj.zco*2*pi) 1];
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'K', num2str(Rp));
            end

            if isfinite(obj.fo)
                % calculate new fo
                s_fo = 1/Rp/obj.Cout;
                new_fo = s_fo/2/pi;
                obj.set_fo(new_fo);
            end

            % modify properties
            obj.Rin = Rp;
            obj.Rout = Rp;
            obj.Rp = Rp;
            obj.Rin_par = Rp;
            obj.Rout_par = Rp;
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

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_K(obj, K)
            %% handle later
        end

        function set_fld(obj, fld)
            % update tf model
            s_fld = fld*2*pi;
            if isfinite(obj.fo)
                % update tf model
                s_fo = obj.fo*2*pi;
                obj.tf.Denominator = [1/(s_fo*s_fld) (1/s_fld + 1/s_fo) 1];
            else
                % update tf model
                obj.tf.Denominator = [1/s_fld 1];
            end

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'fld', num2str(fld));

            % modify property
            obj.fld = fld;
        end

        function set_fo(obj, fo)
            % update tf model
            s_fo = fo*2*pi;
            if isfinite(obj.fld)
                % update tf model
                s_fld = obj.fld*2*pi;
                obj.tf.Denominator = [1/(s_fo*s_fld) (1/s_fld + 1/s_fo) 1];
            else
                % update tf model
                obj.tf.Denominator = [1/s_fo 1];
            end

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'fo', num2str(fo));

            % modify property
            obj.fo = fo;
        end
    end
end