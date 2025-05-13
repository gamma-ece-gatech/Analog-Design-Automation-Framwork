classdef UnloadedRCnetSumFBClass < RCnetSumFBClass
    % This is a subclass of RCnetSumFBClass for the general case where it
    % has no intentional output load RC.

    % This class has no additional properties outside of RCnetSumFBClass.

    methods     
        %% CLASS CONSTRUCTOR
        function arbsum = UnloadedRCnetSumFBClass(unique_name, sum_tf, operation, R1, C1, R2, C2, path)
            % NOTE: If doesn't exist, set R1 = 0. If R2 is open, set R2 =
            % Inf. If C1 or C2 is open, set C = 0.
            [possible, sizing_chart] = evaluate_sumFB_arbRC_branch(R1, C1, R2, C2, operation);
            if ~possible
                fprintf(2, "This combination of RC values is not supported! No RC network adder cell generated!\n")
                addblock(); % generate random error
            end

            % create the soft cell
            arbsum@RCnetSumFBClass(unique_name, sum_tf, operation, sizing_chart, path);

            % update properties
            arbsum.R = [R1, R2];
            arbsum.C = [C1, C2];
        end
    end
end