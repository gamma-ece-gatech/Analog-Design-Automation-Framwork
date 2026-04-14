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
        
        function load_Rout(obj, Rp, ~)
            new_Rout = 1/((1/obj.Rout) + (1/Rp));
            obj.modify_Rout(new_Rout);
        end

        function load_Cout(obj, Cp, ~)
            new_Cout = obj.Cout + Cp;
            obj.modify_Cout(new_Cout);
        end

        function unload_Cout(~, ~)
        end

        function modify_Cout(obj, Cout, ~)
            obj.Cout = Cout;
        end

        function modify_Rout(obj, Rout, ~)
            obj.Rout = Rout;
        end

        function loading_Rout = get_Rout(obj, ~)
            loading_Rout = obj.Rout;
        end

        function loading_Cout = get_Cout(obj, ~)
            loading_Cout = obj.Cout;
        end
    end
end