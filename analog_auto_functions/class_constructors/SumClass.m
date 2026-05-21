classdef SumClass < SoftCellClass
    % This is a subclass of SoftCellClass for a sum or difference cell.
    
    % Properties:
    %   operation [cell array]: cell array containing singular string
    %       element, either "+" to indicate addition operation, or "-"
    %       to indicate subtraction for each input arm
    %   input_type [str]: input signal type definition
    %   output_type [str]: output signal type definition
    %   Rin [num array]: node resistances for each input branch (Ohms)
    %   Rout [num]: output node resistance (Ohms)
    %   Cin [num array]: node capacitances for each input branch (F)
    %   Cout [num]: output node capacitance (F)
    %   VICM [num array]: common-mode level for each input branch (V)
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
    %   dst_blocks [cell array]: cell array of structs that contain
    %       references to all blocks that this soft cell block feeds into
    %       1. block: SoftCellClass obj receiving signal from this cell 
    %       2. port [int]: input port number of 'block' that receives this
    %           connection
    %       3. net [str]: name of net connecting this cell and 'block'
    %
    %   chart [struct]: a struct that stores the sizing charts produced by
    %       the gmID methodology scripts
    %
    %   inherent_Rin [num array]: inherent node resistance for each input 
    %       branch (Ohms)
    %   inherent_Rout [num]: inherent output node resistance (Ohms)
    %   inherent_Cin [num array]: inherent node capacitance for each input
    %       branch (F)
    %   inherent_Cout [num]: inherent output node capacitance (F)
    %
    %   unload_flag [bool]: if true, means that this soft cell's output
    %       pole has been unloaded by the succeeding stage, which has
    %       assumed responsibility of modeling that interstage pole
    %   differential [bool]: if true, build this soft cell in a
    %       differential manner
    %
    %   expression [str]: stores the sumblk expression that represents the
    %       tf model

    properties
        % offset {mustBeNumeric} = 0;
        operation = {"+", "+"} % each entry must be either "+" or "-"
        input_type string = "none" 
        output_type string = "none"
    end

    properties (Hidden = true)
        Rin {mustBeNumeric} = [Inf, Inf]
        Rout {mustBeNumeric} = Inf
        Cin {mustBeNumeric} = [0, 0]
        Cout {mustBeNumeric} = 0
        
        VICM {mustBeNumeric} = [NaN, NaN]
        VOCM {mustBeNumeric} = NaN
        VOH {mustBeNumeric} = Inf
        VOL {mustBeNumeric} = -Inf
        
        src_blocks = {struct('block', {[]}, 'port', [], 'net', {[]}), struct('block', {[]}, 'port', [], 'net', {[]})}
        dst_blocks = {struct('block', {[]}, 'port', [], 'net', {[]})}
        chart = struct()
        
        % inherent impedances (come from soft cell's own hardware)
        inherent_Rin {mustBeNumeric} = [Inf, Inf]
        inherent_Rout {mustBeNumeric} = Inf
        inherent_Cin {mustBeNumeric} = [0, 0]
        inherent_Cout {mustBeNumeric} = 0

        % flag to indictate that the output pole is 'unloaded'
        unload_flag logical = 0
        differential logical = 0

        % sumblk expression used to create the tf object
        expression string = ""
    end

    methods     
        %% CLASS CONSTRUCTOR
        function sum = SumClass(unique_name, operation, sys_path)
            % create sum_tf from operation
            N = length(operation);

            % create sumblk expression & extend src_blocks
            expression = sprintf("%s_out = %s %s_in1", unique_name, operation{1}, unique_name);
            src_blocks = cell(1, N);
            src_blocks{1, 1} = struct('block', {[]}, 'port', [], 'net', {[]});
            for i = 2:1:N
                % extend expression
                expression = sprintf("%s %s %s_in%d", expression, operation{i}, unique_name, i);

                % modify input src_blocks count
                src_blocks{1, i} = src_blocks{1, 1};
            end
            sum_tf = sumblk(expression);

            % instantiate soft cell
            sum@SoftCellClass(unique_name, sum_tf, sys_path);
    
            % set property values
            sum.operation = operation;
            sum.expression = expression;
            sum.src_blocks = src_blocks;

            % based on arm_num length, adjust properties
            sum.Rin = inf(1, N);
            sum.Cin = zeros(1, N);
            sum.inherent_Rin = zeros(1, N);
            sum.inherent_Cin = zeros(1, N);
            sum.VICM = NaN(1, N);
        end

        %% SET VICM & VOCM
        function set_VICM(obj, VICM, in_num)
            % set the input common-mode level of the sink
            obj.VICM(in_num) = VICM;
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

        function backannotate_inherent_Cin(obj, new_inherent_Cin, in_num)
            % updates the inherent Cin of this soft cell

            % calculate parasitic capacitance
            Cin_par = obj.Cin(in_num) - obj.inherent_Cin(in_num);

            % update new Cin
            new_Cin = new_inherent_Cin + Cin_par;
            obj.modify_Cin(new_Cin, in_num);

            % reload source of this soft cell
            obj.reload_Cin(in_num, new_Cin);

            % update properties
            obj.inherent_Cin(in_num) = new_inherent_Cin;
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

        %% impedance loading functions
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node

            if isfinite(Rp)
                % calculate new Rout
                new_Rout = eval_parallel([obj.Rout, Rp]);

                % update Rout
                obj.modify_Rout(new_Rout);
    
                % ensure all other dst blocks receive updated Rout
                obj.reload_Rout(new_Rout);
            end
        end

        function load_Rin(obj, Rp, in_num)
            % load parasitic Rp to input node

            if isfinite(Rp)
                % calculate new Rin
                new_Rin = eval_parallel([obj.Rin(in_num), Rp]);

                % update Rin
                obj.modify_Rin(new_Rin, in_num);
            end
        end

        function load_Cin(obj, Cp, in_num)
            % load parasitic Cp to input node    

            if (Cp > 0)
                % calculate new Cin
                new_Cin = obj.Cin(in_num) + Cp;
    
                % update Cin
                obj.modify_Cin(new_Cin, in_num);
            end
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node

            if (Cp > 0)
                % calculate new Cout
                new_Cout = obj.Cout + Cp;

                % update Cout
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
            % modify property
            obj.Rout = Rout;
        end

        function modify_Rin(obj, Rin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Rin(in_num) = Rin;
        end

        function modify_Cin(obj, Cin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Cin(in_num) = Cin;
        end

        function modify_Cout(obj, Cout, ~)
            % modify properties
            obj.Cout = Cout;
        end

        %% GET IMPEDANCES --> to be used in routing functions
        % NOTE: SumClass objects that are not of subclass SumFBClass cannot
        % be used in feedback --> no special loading

        function loading_Rin = get_Rin(obj, in_num)
            % get Rin from the input node of this cell
            loading_Rin = obj.Rin(in_num);
        end

        function loading_Rout = get_Rout(obj, ~)
            % get Rout from the output node of this cell
            loading_Rout = obj.Rout;
        end

        function loading_Cin = get_Cin(obj, in_num)
            % get Cin from the input node of this cell
            loading_Cin = obj.Cin(in_num);
        end

        function loading_Cout = get_Cout(obj, ~)
            % get Cout from the input node of this cell
            loading_Cout = obj.Cout;
        end

        %% reload the impedances of adjacent cells
        % NOTE: series_route() adds a loading src/dst cell to
        % src_blocks/dst_blocks AFTER the RC loading operations, which mean
        % that we are not reloading the new load port here
        function reload_Rin(obj, new_Rin, in_num)
            % after updating the soft cell's input impedance
            % now, reload output of all cells that this cell feeds to keep
            % node impedances consistent
            src = obj.src_blocks{in_num};
            if ~isempty(src.block)
                src_cell = src.block{1};
                try
                    src_cell.modify_Rout(new_Rin, src.port);
                    fprintf("%s at port %d: Reloading Rout at %s's port %d...\tnew_Rout = %sOhms\tRout_dst = %sOhms\n", ...
                        obj.unique_name, src_cell.unique_name, src.port, num2spectre(new_Rin), num2spectre(src_cell.Rout(src.port)));
                catch
                    % calculate new Rout_par from new_Rin
                    new_Rout_par = extract_parallel(src_cell.inherent_Rout(src.port), new_Rin);
                    src_cell.modify_Rout_par(new_Rout_par, src.port);
                end
            end
        end

        function reload_Cin(obj, new_Cin, in_num)
            % after updating the soft cell's input impedance
            % now, reload output of all cells that this cell feeds to keep
            % node impedances consistent
            src = obj.src_blocks{in_num};
            if ~isempty(src.block)
                src_cell = src.block{1};
                try
                    src_cell.modify_Cout(new_Cin, src.port);
                    fprintf("%s at port %d: Reloading Cout at %s's port %d...\tnew_Cout = %sF\tCout_dst = %sF\n", ...
                        obj.unique_name, src_cell.unique_name, src.port, num2spectre(new_Cin), num2spectre(src_cell.Cout(src.port)));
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
        
        function reload_inherent_Cin(obj, in_num, new_Cin, new_inherent_Cin)
            % when obj updates its inherent Cin, we need to update the Cout
            % of all cells connect to the source of obj
            src = obj.src_blocks{in_num};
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

        function reload_inherent_Rin(obj, in_num, new_Rin, new_inherent_Rin)
            % when obj updates its inherent Rin, we need to update the Rout
            % of all cells connect to the source of obj
            src = obj.src_blocks{in_num};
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

        function reload_inherent_Zin(obj, in_num, new_Rin, new_inherent_Rin, new_Cin, new_inherent_Cin)
            % when obj updates its inherent Zin, we need to update the Zout
            % of all cells connect to the source of obj
            % combines Rin & Cin reloading functions
            src = obj.src_blocks{in_num};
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
