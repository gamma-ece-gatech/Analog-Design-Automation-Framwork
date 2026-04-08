classdef ConstSource < IVSource
    % This is a subclass of IVSource for constant/DC sources.

    methods   
        %% CLASS CONSTRUCTOR
        function obj = ConstSource(unique_name, VOCM, signal_type, differential, sys_path)
            % construct source cell (creates tf = 1 model)
            obj@IVSource(unique_name, VOCM, signal_type, sys_path);

            if differential
                % center around VCM = (VDD - VSS)/2
                DC_level = VOCM - (obj.VDD - obj.VSS)/2;
            else
                DC_level = VOCM;
            end

            % create sine source block in simulink
            block_name = sys_path + "/" + unique_name;
            add_block('simulink/Sources/Constant', block_name);
            set_param(block_name, 'Value', num2str(DC_level));

            % modify properties
            obj.differential = differential;
        end
    end
end