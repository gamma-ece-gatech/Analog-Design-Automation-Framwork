classdef ThermoSumClass < NSumClass
    % This is a subclass of NSumClass that creates a summer with
    % thermometer-encoded weights given the specified bits. The weights are
    % 1 by default.

    methods     
        %% CLASS CONSTRUCTOR
        function sum = ThermoSumClass(unique_name, B, path)
            % sumblk requires at least 2 inputs
            if B < 1
                error("ERROR: ThermoSumClass requires at least 1 bit! No soft cell generated.")
            end
            
            N = 2^(B - 1); % calculate number of inputs
            sum@NSumClass(unique_name, N, path);
            sum.scale_armgain(1/N)
        end
    end
end