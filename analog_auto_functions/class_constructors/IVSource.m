classdef IVSource < SourceClass
    % This is a subclass of SourceClass for current or voltage sources.
    
    % Properties:
    %   Rout [num]: output node resistance (Ohms)
    %   Cout [num]: output node capacitance (F)
    %   VOCM [num]: output common-mode level (V)

    properties (Hidden = true)
        Rout {mustBeNumeric} = Inf
        Cout {mustBeNumeric} = 0
        VOCM {mustBeNumeric} = NaN
    end

    methods   
        %% CLASS CONSTRUCTOR
        function obj = IVSource(unique_name, VOCM, signal_type, sys_path)
            % construct source cell (creates tf = 1 model)
            obj@SourceClass(unique_name, signal_type, sys_path);

            % can add Rs as an input later to define Rout
            % ideally, set Rout based on signal type
            if matches(signal_type, "current")
                Rout = 0;
            elseif matches(signal_type, "voltage")
                Rout = Inf;
            end

            % modify properties
            obj.VOCM = VOCM;
            obj.Rout = Rout;
        end

        %% SET VOCM
        function set_VOCM(obj, VOCM, ~)
            % set the input common-mode level of the sink
            obj.VOCM = VOCM;
        end
        
        %% IMPEDANCE LOADING FUNCTIONS
        function load_Rout(obj, Rp, ~)
            if isfinite(Rp)
                % calculate new Rout
                new_Rout = 1/((1/obj.Rout) + (1/Rp));

                % update and reload Rout
                obj.modify_Rout(new_Rout);
                obj.reload_Rout(new_Rout);
            end
        end

        function load_Cout(obj, Cp, ~)
            if (Cp > 0)
                % calculate new Cout
                new_Cout = obj.Cout + Cp;

                % update and reload Cout
                obj.modify_Cout(new_Cout);
                obj.reload_Cout(new_Cout);
            end
        end

        function unload_Cout(obj, ~)
            % do nothing
        end

        function modify_Cout(obj, Cout, ~)
            obj.Cout = Cout;
        end

        function modify_Rout(obj, Rout, ~)
            obj.Cout = Rout;
        end

        % ideal voltage source: no output impedance
        function loading_Rout = get_Rout(obj, ~)
            loading_Rout = Inf;
        end

        function loading_Cout = get_Cout(obj, ~)
            loading_Cout = 0;
        end

        % reloading functions
        function reload_Rout(obj, new_Rout)
            % after updating the soft cell's output impedance
            % now, reload input of all cells that this cell feeds to keep
            % node impedances consistent
            dest = obj.dst_blocks{1};
            if ~isempty(dest)
                dest_num = length(dest.block);
                for i = 1:1:dest_num
                    dest_cell = dest.block{i};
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
    end
end