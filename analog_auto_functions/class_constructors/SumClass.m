classdef SumClass < SoftCellClass
    % This is a subclass of SoftCellClass for a sum or difference cell.
    % Additionally defines:
    %   1) operation: specifies whether addition or subtraction is being performed 
    %   2) input type and output type restricted
    %   3) input and output impedance
    %   4) references to all source & destination blocks routed to this block
    %   5) input and output voltage clipping levels
    %   6) input and output common-mode voltage levels
    %   7) original Zin/Zout of the block

    properties
        % offset {mustBeNumeric} = 0;
        operation = {"+"} % must be either "+" or "-"
        input_type string = "none" 
        output_type string = "none"
        Rin {mustBeNumeric} = [0,0]
        Rout {mustBeNumeric} = 0
        Cin {mustBeNumeric} = [0,0]
        Cout {mustBeNumeric} = 0
        VICM {mustBeNumeric} = [NaN, NaN]
        VOCM {mustBeNumeric} = NaN
    end

    properties (Hidden = true)
        VOH {mustBeNumeric} = Inf
        VOL {mustBeNumeric} = -Inf
        
        src_blocks = {struct('block', {[]}, 'port', [], 'net', {[]}), struct('block', {[]}, 'port', [], 'net', {[]})}
        dst_blocks = {struct('block', {[]}, 'port', [], 'net', {[]})}
        chart = struct()
        
        % inherent impedances (come from soft cell's own hardware)
        inherent_Rin {mustBeNumeric}
        inherent_Rout {mustBeNumeric}
        inherent_Cin {mustBeNumeric}
        inherent_Cout {mustBeNumeric}

        % flag to indictate that the output pole is 'unloaded'
        unload_flag = 0
    end

    methods     
        %% CLASS CONSTRUCTOR
        function sum = SumClass(unique_name, sum_tf, operation, sys_path)
            % sum_tf depends on inputs/outputs of summer block: needs to be
            % constructed in sumblk_route()
            sum@SoftCellClass(unique_name, sum_tf, sys_path);
    
            % set property values
            sum.operation{1} = operation;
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
        function reload_Rout(obj, new_Rout)
            % after updating the soft cell's output impedance
            % now, reload input of all cells that this cell feeds to keep
            % node impedances consistent
            dest = obj.dst_blocks{1};
            if ~isempty(dest)
                dest_num = length(dest.block);
                for i = 1:1:dest_num
                    dest_cell = dest.block{i};
                    if ismethod(dest_cell, "modify_Rin_par")
                        % calculate new Rin_par from new_Rout
                        new_Rin_par = extract_parallel(dest_cell.inherent_Rin(dest.port(i)), new_Rout);
                        dest_cell.modify_Rin_par(new_Rin_par, dest.port(i));
                    else
                        dest_cell.modify_Rin(new_Rout, dest.port(i));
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
                if ismethod(src_cell, "modify_Cout_par")
                    new_Cout_par = src_cell.Cout_par(src.port) - obj.inherent_Cin + new_inherent_Cin;
                    src_cell.modify_Cout_par(new_Cout_par, src.port);
                else
                    src_cell.modify_Cout(new_Cin, src.port);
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
                    if ismethod(dest_cell, "modify_Cin_par")
                        new_Cin_par = dest_cell.Cin_par(dest.port(i)) - obj.inherent_Cout + new_inherent_Cout;
                        dest_cell.modify_Cin_par(new_Cin_par, dest.port(i));
                    else
                        dest_cell.modify_Cin(new_Cout, dest.port(i));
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
                if ismethod(src_cell, "modify_Rout_par")
                    % remove parallel obj.inherent_Rin & add new_inherent_Rin
                    Rout_par_other = extract_parallel(obj.inherent_Rin, src_cell.Rout_par(src.port));
                    new_Rout_par = 1/((1/Rout_par_other) + (1/new_inherent_Rin));
                    src_cell.modify_Rout_par(new_Rout_par, src.port);
                else
                    src_cell.modify_Rout(new_Rin, src.port);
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
                    if ismethod(dest_cell, "modify_Rin_par")
                        % remove parallel obj.inherent_Rout & add
                        % new_inherent_Rout
                        Rin_par_other = extract_parallel(obj.inherent_Rout, dest_cell.Rin_par(dest.port(i)));
                        new_Rin_par = 1/((1/Rin_par_other) + (1/new_inherent_Rout));
                        dest_cell.modify_Rin_par(new_Rin_par, dest.port(i));
                    else
                        dest_cell.modify_Rin(new_Rout, dest.port(i));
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
                if ismethod(src_cell, "modify_Cout_par")
                    new_Cout_par = src_cell.Cout_par(src.port) - obj.inherent_Cin + new_inherent_Cin;
                    src_cell.modify_Cout_par(new_Cout_par, src.port);
                else
                    src_cell.modify_Cout(new_Cin, src.port);
                end
    
                % then, reload inherent Rin
                if ismethod(src_cell, "modify_Rout_par")
                    % remove parallel obj.inherent_Rin & add new_inherent_Rin
                    Rout_par_other = extract_parallel(obj.inherent_Rin, src_cell.Rout_par(src.port));
                    new_Rout_par = 1/((1/Rout_par_other) + (1/new_inherent_Rin));
                    src_cell.modify_Rout_par(new_Rout_par, src.port);
                else
                    src_cell.modify_Rout(new_Rin, src.port);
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
                    if ismethod(dest_cell, "modify_Rin_par")
                        % remove parallel obj.inherent_Rout & add
                        % new_inherent_Rout
                        Rin_par_other = extract_parallel(obj.inherent_Rout, dest_cell.Rin_par(dest.port(i)));
                        new_Rin_par = 1/((1/Rin_par_other) + (1/new_inherent_Rout));
                        dest_cell.modify_Rin_par(new_Rin_par, dest.port(i));
                    else
                        dest_cell.modify_Rin(new_Rout, dest.port(i));
                    end

                    % reload all inherent Cout
                    if ismethod(dest_cell, "modify_Cin_par")
                        new_Cin_par = dest_cell.Cin_par(dest.port(i)) - obj.inherent_Cout + new_inherent_Cout;
                        dest_cell.modify_Cin_par(new_Cin_par, dest.port(i));
                    else
                        dest_cell.modify_Cin(new_Cout, dest.port(i));
                    end
                end
            end
        end
    end
end