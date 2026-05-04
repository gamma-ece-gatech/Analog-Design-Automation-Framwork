classdef SISOCellClass < SoftCellClass
    % This is a subclass of SoftCellClass that describes a SISO system.

    % Properties:
    %   input_type [str]: input signal type definition
    %   output_type [str]: output signal type definition
    %   Rin [num]: input node resistance (Ohms)
    %   Rout [num]: output node resistance (Ohms)
    %   Cin [num]: input node capacitance (F)
    %   Cout [num]: output node capacitance (F)
    %   VICM [num]: input common-mode level (V)
    %   VOCM [num]: output common-mode level (V)
    %   VOH [num]: max output headroom level (V)
    %   VOL [num]: min output headroom level (V)
    %   
    %   src_blocks [cell array]: cell array of structs that contain
    %       references to all blocks that feed into this soft cell block
    %       1. block: SoftCellClass obj feeding signal to this cell 
    %       2. port [int]: output port number of 'block' that feeds this
    %           connection
    %       3. net [str]: name of net connecting this cell and 'block'
    %       *This cell array only has one entry, because we only have one
    %       input port.
    %   dst_blocks [cell array]: cell array of structs that contain
    %       references to all blocks that this soft cell block feeds into
    %       1. block: SoftCellClass obj receiving signal from this cell 
    %       2. port [int]: input port number of 'block' that receives this
    %           connection
    %       3. net [str]: name of net connecting this cell and 'block'
    %       *This cell array only has one entry, because we only have one
    %       output port.
    %
    %   chart [struct]: a struct that stores the sizing charts produced by
    %       the gmID methodology scripts
    %
    %   inherent_Rin [num]: inherent input node resistance (Ohms)
    %   inherent_Rout [num]: inherent output node resistance (Ohms)
    %   inherent_Cin [num]: inherent input node capacitance (F)
    %   inherent_Cout [num]: inherent output node capacitance (F)
    %
    %   unload_flag [bool]: if true, means that this soft cell's output
    %       pole has been unloaded by the succeeding stage, which has
    %       assumed responsibility of modeling that interstage pole

    properties
        input_type string = "none" 
        output_type string = "none";
    end

    properties (Hidden = true)
        Rin {mustBeNumeric} = Inf
        Rout {mustBeNumeric} = Inf
        Cin {mustBeNumeric} = 0
        Cout {mustBeNumeric} = 0
        
        VICM {mustBeNumeric} = NaN
        VOCM {mustBeNumeric} = NaN
        VOH {mustBeNumeric} = Inf
        VOL {mustBeNumeric} = -Inf
        
        src_blocks = {struct('block', {[]}, 'port', [], 'net', {[]})}
        dst_blocks = {struct('block', {[]}, 'port', [], 'net', {[]})}
        chart = struct()

        % inherent impedances (come from soft cell's own hardware)
        inherent_Rin {mustBeNumeric}
        inherent_Rout {mustBeNumeric}
        inherent_Cin {mustBeNumeric}
        inherent_Cout {mustBeNumeric}

        % flag to indictate that the output pole is 'unloaded'
        unload_flag logical = 0
    end

    methods (Access = protected)
        %% CLASS CONSTRUCTOR
        function gainCell = SISOCellClass(unique_name, cell_tf, path)       
            gainCell@SoftCellClass(unique_name, cell_tf, path);
        end
    end

    methods     
        %% SET VICM & VOCM
        function set_VICM(obj, VICM, ~)
            % set the input common-mode level of the sink
            obj.VICM = VICM;
        end

        function set_VOCM(obj, VOCM, ~)
            % set the input common-mode level of the sink
            obj.VOCM = VOCM;
        end

        %% BACK-ANNOTATION
        function backannotate_Rout(obj, Rout)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % Rout input here is the actual Rout of the soft cell simulated
            % in cadence. Thus it considers all impedances at that node
            % already.

            % change soft cell's output impedance
            obj.modify_Rout(Rout);

            % update node impedance of connecting cells
            obj.reload_Rout(Rout);
        end

        function backannotate_inherent_Cin(obj, new_inherent_Cin)
            % updates the inherent Cin of this soft cell

            % calculate parasitic capacitance
            Cin_par = obj.Cin - obj.inherent_Cin;

            % update new Cin
            new_Cin = new_inherent_Cin + Cin_par;
            obj.modify_Cin(new_Cin);

            % reload source of this soft cell
            obj.reload_Cin(new_Cin);

            % update properties
            obj.inherent_Cin = new_inherent_Cin;
        end

        function backannotate_inherent_Cout(obj, new_inherent_Cout)
            % updates the inherent Cout of this soft cell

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

        %% MODEL TRANSIENT DC BEHAVIOR
        function add_slewing(obj)
            % converts Simulink soft cell model into full signal version
            % with slewing
            % only affects time-domain behavior --> doesn't affect tf obj

            % to calculate IOH & IOL, we need Rload at each node & VOCM!
            warning('SoftCells:general', "WARNING: Accurate headroom models can only be accomplished after all cells are routed. Do not call before routing is complete!");

            % constant values
            VDD = obj.VDD; VSS = obj.VSS; vSR = 2/12;
            % tstep too; right now it exists in MATLAB testbench workspace

            % calculate DC model parameters
            signal_type = obj.output_type;
            if matches(signal_type, "voltage")
                rail_plus = VDD; rail_minus = VSS;
                SOH = obj.VOH; SOL = obj.VOL;
                sSR = vSR;
                SRplus = obj.chart.ID/obj.Cout;
                SRminus = -SRplus;
                SOCM = obj.VOCM;
            elseif matches(signal_type, "current")
                Rload = obj.Rout;
                IDD = VDD/Rload; ISS = VSS/Rload;
                % current polarity depends on push/pulling; therefore most
                % negative current is just the inverse of the most positive
                % current
                if abs(ISS) > IDD
                    rail_minus = ISS; rail_plus = -ISS;
                else
                    rail_plus = IDD; rail_minus = -IDD;
                end
                SOH = obj.VOH/Rload; SOL = obj.VOL/Rload;
                sSR = vSR/obj.Rin;
                SRplus = obj.chart.ID/obj.Cout/obj.Rout;
                SRminus = -SRplus;
                SOCM = obj.VOCM/Rload;
            else
                % no clipping performed yet for non-current/voltage signals
                return
            end

            % replace pure small-signal simulink model with complete signal model
            source1 = obj.src_blocks{1};
            dest1 = obj.dst_blocks{1};
            block_name = obj.path + "/" + obj.unique_name;

            if ~isempty(source1.block)
                % delete all input connections if they exist
                delete_line(obj.path, source1.block{1}.unique_name + "/" + num2str(source1.port(1)), obj.unique_name + "/1")
            end
            if ~isempty(dest1.block)
                % delete all output connections if they exist
                for i = 1:length(dest1.block)
                    delete_line(obj.path, obj.unique_name + "/1", dest1.block{i}.unique_name + "/" + num2str(dest1.port(i)));
                end
            end

            % copy original small signal response into full signal model
            temp_name = obj.path + '/temp';
            add_block('analog_soft_cells/Full Signal Block', temp_name);
            set_param(temp_name,'LinkStatus','none'); % unlink block from library
            add_block(block_name + '/Small Signal Response', temp_name + '/Small Signal Response');

            % route small signal response into full signal model
            add_line(temp_name, 'in1(t)/1', 'Small Signal Response/1');
            add_line(temp_name, 'Small Signal Response/1', 'Input Sum/1');
            add_line(temp_name, 'Small Signal Response/1', 'Input Delay/1');

            % jiggle blocks to make their wiring neat
            set_param(temp_name + '/Small Signal Response', 'Position', [635 189 735 231]);
            set_param(temp_name + '/Input Sum', 'Position', [790 300 810 320]);
            set_param(temp_name + '/Input Sum', 'Position', [790 200 810 220]);
            set_param(temp_name + '/Input Delay', 'Position', [315 308 350 342]);
            set_param(temp_name + '/Input Delay', 'Position', [215 308 250 342]);
            
            Simulink.BlockDiagram.arrangeSystem(temp_name);

            % copy old mask onto new block
            pSource = Simulink.Mask.get(block_name);
            pDest = Simulink.Mask.create(temp_name);
            pDest.copy(pSource);
            
            % rename full signal block model
            delete_block(block_name);
            set_param(temp_name, 'Name', obj.unique_name);

            if ~isempty(source1.block)
                % reroute all input connections (if any existed)
                add_line(obj.path, source1.block{1}.unique_name + "/" + num2str(source1.port(1)), obj.unique_name + "/1")
            end
            if ~isempty(dest1.block)
                % reroute all output connections (if any existed)
                for i = 1:length(dest1.block)
                    add_line(obj.path, obj.unique_name + "/1", dest1.block{i}.unique_name + "/" + num2str(dest1.port(i)));
                end
            end

            Simulink.BlockDiagram.arrangeSystem(obj.path);

            % set DC model parameters
            objMask = Simulink.Mask.get(block_name);
            objMask.addParameter('Type', 'edit', 'Name', 'SOH', 'Value', num2str(SOH), 'Prompt', 'Max Output Swing', 'Container', 'ParameterGroupVar');
            objMask.addParameter('Type', 'edit', 'Name', 'SOL', 'Value', num2str(SOL), 'Prompt', 'Min Output Swing', 'Container', 'ParameterGroupVar');
            objMask.addParameter('Type', 'edit', 'Name', 'sSR', 'Value', num2str(sSR), 'Prompt', 'Input Slewing Point', 'Container', 'ParameterGroupVar');
            objMask.addParameter('Type', 'edit', 'Name', 'SRplus', 'Value', num2str(SRplus), 'Prompt', 'Rising Slew Rate', 'Container', 'ParameterGroupVar');
            objMask.addParameter('Type', 'edit', 'Name', 'SRminus', 'Value', num2str(SRminus), 'Prompt', 'Falling Slew Rate', 'Container', 'ParameterGroupVar');
            objMask.addParameter('Type', 'edit', 'Name', 'rail_plus', 'Value', num2str(rail_plus), 'Prompt', 'Top Output Rail', 'Container', 'ParameterGroupVar');
            objMask.addParameter('Type', 'edit', 'Name', 'rail_minus', 'Value', num2str(rail_minus), 'Prompt', 'Bottom Output Rail', 'Container', 'ParameterGroupVar');
            objMask.addParameter('Type', 'edit', 'Name', 'SOCM', 'Value', num2str(SOCM), 'Prompt', 'Output Common-Mode Level', 'Container', 'ParameterGroupVar');
            
        end

        function backannotate_triode_gain(obj, p, model_gain, factor)
            % back-annotates the DC gain to account for triode regime
            % fits the DC gain into the form 1/(x^n)
            n = length(p);

            % create matlab function block in simulink
            path = obj.path + "/" + obj.unique_name;

            % if 'DC Gain' is a block inside of path
            % replace it with 'Gain (Saturation & Triode)' block to model triode regime
            gain_block = find_system(path, 'SearchDepth', 2, 'Name', 'DC Gain');
            if ~isempty(gain_block)
                gain_block = gain_block{1};

                % extract information from DC Gain block
                % param_string = get_param(gain_block, 'Gain');
                ports = get_param(gain_block, 'PortConnectivity');
                % DC Gain block should be SISO:
                gain_source = ports(1).SrcBlock;
                gain_source_block = get_param(gain_source, 'Name');
                gain_dest = ports(2).DstBlock;
                gain_dest_block = get_param(gain_dest, 'Name');
                gain_path = erase(gain_block, '/DC Gain');

                % delete DC Gain block & connections
                delete_line(gain_path, gain_source_block + "/1", 'DC Gain/1');
                delete_line(gain_path, 'DC Gain/1', gain_dest_block + "/1");
                delete_block(gain_block);

                % create new curve-fitted gain block
                var_gain_name = gain_path + "/Triode Gain";
                add_block('simulink/User-Defined Functions/MATLAB Function', var_gain_name);

                % create expression based on p
                gain = "1/(";
                for i = 1:1:n
                    if (i == n)
                        new_chunk = sprintf("(%0.3f)", p(i));
                    else
                        new_chunk = sprintf("(%0.3f)*abs(sin)^(%d) + ", p(i), n - i);
                    end

                    gain = gain + new_chunk;
                end
                gain = gain + ")";

                % set MATLAB function expression
                config = get_param(var_gain_name, "MATLABFunctionConfiguration");
                
                % we fit the triode gm to a curve that maxes at obj.Gm
                % otherwise, as sin --> 0, gain --> infty
                if model_gain < 0
                    sign = -1;
                else
                    sign = 1;
                end
                config.FunctionScript = ...
                    sprintf('function sout = triode_gain(sin)\n\n\t%% fitted gain curve from spectre simulation\n\tgain_fit = %s;\n\tgain = gain_fit*(%0.3e);\n\tgain = min(A, %0.3e);\n\tsout = A*(%d)*sin;\n\nend\n', ...
                    abs(gain), factor, model_gain, sign);

                % reroute new gain block
                add_line(gain_path, gain_source_block + "/1", 'Triode Gain/1');
                add_line(gain_path, 'Triode Gain/1', gain_dest_block + "/1");

                Simulink.BlockDiagram.arrangeSystem(gain_path);
            else
                warning('SoftCells:general', "WARNING: No DC gain block found in %s! No gain back-annotation performed.", obj.unique_name);
            end
        end
        
        %% GET IMPEDANCES --> to be used in routing functions
        function loading_Rin = get_Rin(obj, ~)
            % get Rin from the input node of this cell
            loading_Rin = obj.Rin;

            % if this cell is in a feedback loop(s), divide the impedance
            % by the feedback loop's (1 - loop_gain)
            loop_num = length(obj.feedback_sumblks.sumblk);
            for j = 1:1:loop_num
                loop_gain = obj.feedback_sumblks.loopgain(j);
                mixing_type = obj.feedback_sumblks.mixing_type{j};
                if matches(mixing_type, "series")
                    % if we are series-mixing something at this port
                    loading_Rin = loading_Rin*(1 - loop_gain);
                else
                    loading_Rin = loading_Rin/(1 - loop_gain);
                end
                if (loading_Rin < 0)
                    error('ERROR: Negative resistance! %s''s closed-loop Rin is calculated to be %0.3e ohms!\n', obj.unique_name, loading_Rin);
                end
            end
        end

        function loading_Rout = get_Rout(obj, ~)
            % get Rout from the output node of this cell
            loading_Rout = obj.Rout;

            % if this cell is in a feedback loop(s), divide the impedance
            % by the feedback loop's (1 - loop_gain)
            for loop_gain = obj.feedback_sumblks.loopgain
                loading_Rout = loading_Rout/(1 - loop_gain);
                if (loading_Rout < 0)
                    error('ERROR: Negative resistance! %s''s closed-loop Rout is calculated to be %0.3e ohms!\n', obj.unique_name, loading_Rout);
                end
            end
        end

        function loading_Cin = get_Cin(obj, ~)
            % get Cin from the input node of this cell
            loading_Cin = obj.Cin;

            % if this cell is in a feedback loop(s), divide the impedance
            % by the feedback loop's (1 - loop_gain)
            loop_num = length(obj.feedback_sumblks.sumblk);
            for j = 1:1:loop_num
                % fb_sumblk = obj.feedback_sumblks.sumblk{j};
                loop_gain = obj.feedback_sumblks.loopgain(j);
                mixing_type = obj.feedback_sumblks.mixing_type{j};
                if matches(mixing_type, "series")
                    % if we are series-mixing at this port
                    loading_Cin = loading_Cin/(1 - loop_gain);
                else
                    loading_Cin = loading_Cin*(1 - loop_gain);
                end
                if (loading_Cin < 0)
                    error('ERROR: Negative capacitance! %s''s closed-loop Cin is calculated to be %0.3e F!\n', obj.unique_name, loading_Cin);
                end
            end
        end

        function loading_Cout = get_Cout(obj, ~)
            % get Cout from the input node of this cell
            loading_Cout = obj.Cout;

            % if this cell is in a feedback loop(s), divide the impedance
            % by the feedback loop's (1 - loop_gain)
            for loop_gain = obj.feedback_sumblks.loopgain
                loading_Cout = loading_Cout*(1 - loop_gain);
                if (loading_Cout < 0)
                    error('ERROR: Negative capacitance! %s''s closed-loop Cout is calculated to be %0.3e F!\n', obj.unique_name, loading_Cout);
                end
            end
        end

        %% impedance loading functions
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            new_Rout = eval_parallel([obj.Rout, Rp]);

            if (obj.Rout ~= new_Rout)
                obj.modify_Rout(new_Rout);
    
                % ensure all other dst blocks receive updated Rout
                obj.reload_Rout(new_Rout);
            end
        end

        function load_Rin(obj, Rp, ~)
            % load parasitic Rp to input node
            new_Rin = eval_parallel([obj.Rin, Rp]);

            obj.modify_Rin(new_Rin);
        end

        function load_Cin(obj, Cp, ~)
            % load parasitic Cp to input node
            new_Cin = obj.Cin + Cp;

            obj.modify_Cin(new_Cin);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            new_Cout = obj.Cout + Cp;

            if (obj.Cout ~= new_Cout)
                obj.modify_Cout(new_Cout);
    
                % ensure all other dst blocks receive updated Cout
                obj.reload_Cout(new_Cout);
            end
        end

        function unload_Cout(obj, ~)
            % do nothing
            
            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% modify impedance functions
        function modify_Rout(obj, Rout, ~)
            % Rout = 1/(1/obj.Rout + 1/Rload);
        
            % modify property
            obj.Rout = Rout;
        end

        function modify_Rin(obj, Rin, ~)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Rin = Rin;
        end

        function modify_Cin(obj, Cin, ~)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Cin = Cin;
        end

        function modify_Cout(obj, Cout, ~)
            % Cout = obj.Cout + Cload;

            % modify properties
            obj.Cout = Cout;   
        end

        %% reload the impedances of adjacent cells
        % NOTE: series_route() adds a loading src/dst cell to
        % src_blocks/dst_blocks AFTER the RC loading operations, which mean
        % that we are not reloading the new load port here
        function reload_Rin(obj, new_Rin)
            % after updating the soft cell's input impedance
            % now, reload output of all cells that this cell feeds to keep
            % node impedances consistent
            
            src = obj.src_blocks{1};
            if ~isempty(src.block)
                src_cell = src.block{1};
                fprintf("%s: Reloading Rout at %s's port %d...\tnew_Rout = %sOhms\tRout_dst = %sOhms\n", ...
                    obj.unique_name, src_cell.unique_name, src.port, num2spectre(new_Rin), num2spectre(src_cell.Rout(src.port)));
                try
                    src_cell.modify_Rout(new_Rin, src.port);
                catch
                    % calculate new Rout_par from new_Rin
                    new_Rout_par = extract_parallel(src_cell.inherent_Rout(src.port), new_Rin);
                    src_cell.modify_Rout_par(new_Rout_par, src.port);
                end
            end
        end

        function reload_Cin(obj, new_Cin)
            % after updating the soft cell's input impedance
            % now, reload output of all cells that this cell feeds to keep
            % node impedances consistent
            src = obj.src_blocks{1};
            if ~isempty(src.block)
                src_cell = src.block{1};
                fprintf("%s: Reloading Cout at %s's port %d...\tnew_Cout = %sF\tCout_dst = %sF\n", ...
                    obj.unique_name, src_cell.unique_name, src.port, num2spectre(new_Cin), num2spectre(src_cell.Cout(src.port)));
                try
                    src_cell.modify_Cout(new_Cin, src.port);
                catch
                    new_Cout_par = new_Cin - obj.inherent_Cin(src.port);
                    src_cell.modify_Cout_par(new_Cout_par, src.port);
                end
            end
        end

        function reload_Rout(obj, new_Rout)
            % after updating the soft cell's output impedance
            % now, reload input of all cells that this cell feeds to keep
            % node impedances consistent
            dest = obj.dst_blocks{1};
            if ~isempty(dest)
                dest_num = length(dest.block);
                for i = 1:1:dest_num
                    dest_cell = dest.block{i};
                    fprintf("%s: Reloading Rin at %s's port %d...\tnew_Rin = %sOhms\tRin_dst = %sOhms\n", ...
                        obj.unique_name, dest_cell.unique_name, dest.port(i), num2spectre(new_Rout), num2spectre(dest_cell.Rin(dest.port(i))));
                    try
                        dest_cell.modify_Rin(new_Rout, dest.port(i));
                    catch
                        % calculate new Rin_par from new_Rout
                        new_Rin_par = extract_parallel(dest_cell.inherent_Rin(dest.port(i)), new_Rout);
                        dest_cell.modify_Rin_par(new_Rin_par, dest.port(i));
                    end
                end
            end
        end

        function reload_Cout(obj, new_Cout)
            % after updating the soft cell's output impedance
            % now, reload input of all cells that this cell feeds to keep
            % node impedances consistent
            dest = obj.dst_blocks{1};
            if ~isempty(dest)
                dest_num = length(dest.block);
                for i = 1:1:dest_num
                    dest_cell = dest.block{i};
                    fprintf("%s: Reloading Cin at %s's port %d...\tnew_Cin = %sF\tCin_dst = %sF\n", ...
                        obj.unique_name, dest_cell.unique_name, dest.port(i), num2spectre(new_Cout), num2spectre(dest_cell.Cin(dest.port(i))));
                    try
                        dest_cell.modify_Cin(new_Cout, dest.port(i));
                    catch
                        % calculate new Cin_par from new_Cout
                        new_Cin_par = new_Cout - dest_cell.inherent_Cin(dest.port(i));
                        dest_cell.modify_Cin_par(new_Cin_par, dest.port(i));
                    end
                end
            end
        end
        
        function reload_inherent_Cin(obj, new_Cin, new_inherent_Cin)
            % when obj updates its inherent Cin, we need to update the Cout
            % of all cells connect to the source of obj
            src = obj.src_blocks{1};
            if ~isempty(src.block)
                src_cell = src.block{1};
                try
                    src_cell.modify_Cout(new_Cin, src.port);
                catch
                    new_Cout_par = src_cell.Cout_par(src.port) - obj.inherent_Cin(src.port) + new_inherent_Cin;
                    src_cell.modify_Cout_par(new_Cout_par, src.port);
                end
            end
        end

        function reload_inherent_Cout(obj, new_Cout, new_inherent_Cout)
            % when obj updates its inherent Cout, we need to update the Cin
            % of all cells connect to the destination of obj
            dest = obj.dst_blocks{1};
            if ~isempty(dest)
                dest_num = length(dest.block);
                for i = 1:1:dest_num
                    dest_cell = dest.block{i};
                    try
                        dest_cell.modify_Cin(new_Cout, dest.port(i));
                    catch
                        new_Cin_par = dest_cell.Cin_par(dest.port(i)) - obj.inherent_Cout(dest.port(i)) + new_inherent_Cout;
                        dest_cell.modify_Cin_par(new_Cin_par, dest.port(i));
                    end
                end
            end
        end

        function reload_inherent_Rin(obj, new_Rin, new_inherent_Rin)
            % when obj updates its inherent Rin, we need to update the Rout
            % of all cells connect to the source of obj
            src = obj.src_blocks{1};
            if ~isempty(src.block)
                src_cell = src.block{1};
                try
                    src_cell.modify_Rout(new_Rin, src.port); 
                catch
                    % remove parallel obj.inherent_Rin & add new_inherent_Rin
                    Rout_par_other = extract_parallel(obj.inherent_Rin(src.port), src_cell.Rout_par(src.port));
                    new_Rout_par = 1/((1/Rout_par_other) + (1/new_inherent_Rin));
                    src_cell.modify_Rout_par(new_Rout_par, src.port);
                end
            end
        end

        function reload_inherent_Rout(obj, new_Rout, new_inherent_Rout)
            % when obj updates its inherent Rout, we need to update the Rin
            % of all cells connect to the destination of obj
            dest = obj.dst_blocks{1};
            if ~isempty(dest)
                dest_num = length(dest.block);
                for i = 1:1:dest_num
                    dest_cell = dest.block{i};
                    try
                        dest_cell.modify_Rin(new_Rout, dest.port(i));
                    catch
                        % remove parallel obj.inherent_Rout & add
                        % new_inherent_Rout
                        Rin_par_other = extract_parallel(obj.inherent_Rout(dest.port(i)), dest_cell.Rin_par(dest.port(i)));
                        new_Rin_par = 1/((1/Rin_par_other) + (1/new_inherent_Rout));
                        dest_cell.modify_Rin_par(new_Rin_par, dest.port(i));
                    end
                end
            end
        end

        function reload_inherent_Zin(obj, new_Rin, new_inherent_Rin, new_Cin, new_inherent_Cin)
            % when obj updates its inherent Zin, we need to update the Zout
            % of all cells connect to the source of obj
            % combines Rin & Cin reloading functions
            src = obj.src_blocks{1};
            if ~isempty(src.block)
                src_cell = src.block{1};
    
                % first, reload inherent Cin
                try
                    src_cell.modify_Cout(new_Cin, src.port);
                catch
                    new_Cout_par = src_cell.Cout_par(src.port) - obj.inherent_Cin(src.port) + new_inherent_Cin;
                    src_cell.modify_Cout_par(new_Cout_par, src.port);
                end
    
                % then, reload inherent Rin
                try
                    src_cell.modify_Rout(new_Rin, src.port);
                catch
                    % remove parallel obj.inherent_Rin & add new_inherent_Rin
                    Rout_par_other = extract_parallel(obj.inherent_Rin(src.port), src_cell.Rout_par(src.port));
                    new_Rout_par = 1/((1/Rout_par_other) + (1/new_inherent_Rin));
                    src_cell.modify_Rout_par(new_Rout_par, src.port);
                end
            end
        end

        function reload_inherent_Zout(obj, new_Rout, new_inherent_Rout, new_Cout, new_inherent_Cout)
            % when obj updates its inherent Zout, we need to update the Zin
            % of all cells connect to the destination of obj
            % combines reload Rout & Cout functions
            dest = obj.dst_blocks{1};
            if ~isempty(dest)
                dest_num = length(dest.block);
                for i = 1:1:dest_num
                    dest_cell = dest.block{i};
    
                    % reload all inherent Rout
                    try
                        dest_cell.modify_Rin(new_Rout, dest.port(i));
                    catch
                        % remove parallel obj.inherent_Rout & add
                        % new_inherent_Rout
                        Rin_par_other = extract_parallel(obj.inherent_Rout(dest.port(i)), dest_cell.Rin_par(dest.port(i)));
                        new_Rin_par = 1/((1/Rin_par_other) + (1/new_inherent_Rout));
                        dest_cell.modify_Rin_par(new_Rin_par, dest.port(i));
                    end

                    % reload all inherent Cout
                    try
                        dest_cell.modify_Cin(new_Cout, dest.port(i));
                    catch
                        new_Cin_par = dest_cell.Cin_par(dest.port(i)) - obj.inherent_Cout(dest.port(i)) + new_inherent_Cout;
                        dest_cell.modify_Cin_par(new_Cin_par, dest.port(i));
                    end
                end
            end
        end
    end
end