classdef LoadedRCnetSumFBClass < RCnetSumFBClass
    % This is a subclass of RCnetSumFBClass for the general case where it
    % has an output load RC. This is necessary to create Rauch filters.

    % Additionally defines:
    %   1) CL: intentional output node capacitance
    %   2) RL: intentional output node resistance

    properties
        RL {mustBeNumeric} = Inf
        CL {mustBeNumeric} = 0
    end

    methods     
        %% CLASS CONSTRUCTOR
        function arbsum = LoadedRCnetSumFBClass(unique_name, sum_tf, operation, R1, C1, R2, C2, RL, CL, path)
            % NOTE: If doesn't exist, set R1 = 0. If R2 is open, set R2 =
            % Inf. If C1 or C2 is open, set C = 0.
            [possible, sizing_chart] = evaluate_sumFB_arbRC_branch_loaded(R1, C1, R2, C2, RL, CL, operation);
            if ~possible
                fprintf(2, "This combination of RC values is not supported! No RC network adder cell generated!\n")
                addblock(); % generate random error
            end

            % create the soft cell
            arbsum@RCnetSumFBClass(unique_name, sum_tf, operation, sizing_chart, path);

            % update properties
            arbsum.R = [R1, R2];
            arbsum.C = [C1, C2];
            arbsum.CL = CL;
            arbsum.RL = RL;

            % special case where VOCM is shunted to ground
            if (R1 == Inf) && (R2 == Inf) && (RL ~= Inf)
                arbsum.VOCM = 0;
            end
        end
    end
end