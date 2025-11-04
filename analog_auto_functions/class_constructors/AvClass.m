classdef AvClass < SISOCellClass
    % This is a subclass of SISOCellClass for a voltage gain cell.
    % Actual Av, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % Properties:
    %   Av [num]: DC voltage gain
    %   differential [bool]: if true, build this soft cell in a
    %       differential manner

    properties
        Av {mustBeNumeric} = 0 % DC voltage gain
    end

    properties (Hidden = true)
        differential logical = 0
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Av = AvClass(unique_name, path) 
            % Will be instantiated by a higher-level call to
            % PassiveAvClass or ActiveAvClass, which
            % produces the necessary sizing chart.
            Av@SISOCellClass(unique_name, tf(1), path);
        end

        %% LOAD NODE IMPEDANCES
        % load_Rout & load_Cout are defined in/depend on subclass type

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
    
        %% MODIFY NODE IMPEDANCES
        % modify_Rout & modify_Cout are defined in/depend on subclass type

        function modify_Rin(obj, Rin, ~)
            % dummy function; does nothing for Av cells
            obj.Rin = Rin;
        end

        function modify_Cin(obj, Cin, ~)
            % Cin*Rin is modeled in the output pole of the preceeding stage already
            obj.Cin = Cin;
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_Av(obj, Av)
            % update tf model
            obj.tf.Numerator{1} = Av;

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Av', num2str(Av));

            % modify properties
            obj.Av = Av;
        end
    end
end