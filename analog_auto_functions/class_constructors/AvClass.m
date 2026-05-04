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

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_Av(obj, Av)
            if isvalid(Av)
                % update tf model
                obj.tf.Numerator{1} = Av;
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Av', num2str(Av));
    
                % modify properties
                obj.Av = Av;
            else 
                error("Invalid Av :(");
            end
        end
    end
end