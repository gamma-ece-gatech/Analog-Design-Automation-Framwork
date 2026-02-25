classdef BinarySumClass < NSumClass
    % This is a subclass of NSumClass that creates a summer with
    % binary-encoded weights given the specified bits. The minimum weight
    % is 1 by default; the max weight is 2^(B - 1).

    methods     
        %% CLASS CONSTRUCTOR
        function sum = BinarySumClass(unique_name, B, path)
            % sumblk requires at least 2 inputs
            if B < 1
                error("ERROR: BinarySumClass requires at least 1 bit! No soft cell generated.")
            end
            
            N = B; % calculate number of inputs
            sum@NSumClass(unique_name, N, path);

            % adjust weights
            for i = 1:1:N
                sum.set_armgain(2^(i - 1), i);
            end
        end
    end
end