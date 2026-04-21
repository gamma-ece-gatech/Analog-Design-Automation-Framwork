classdef ImpulseSource < IVSource
    % This is a subclass of IVSource for impulsive sources.

    % Properties:
    %   Fs [num]: sampling frequency of system (Hz)
    %   N [int]: total number of samples 

    properties
        Fs {mustBeNumeric}
        N {mustBeNumeric}
    end

    methods   
        %% CLASS CONSTRUCTOR
        function obj = ImpulseSource(unique_name, Fs, N, VOCM, signal_type, differential, sys_path)
            % construct source cell (creates tf = 1 model)
            obj@IVSource(unique_name, VOCM, signal_type, sys_path);

            % create sine source block in simulink
            block_name = sys_path + "/" + unique_name;
            add_block('analog_soft_cells/ImpulseSource', block_name);
            set_param(block_name, 'Fs', num2str(Fs));
            set_param(block_name, 'N', num2str(N));

            % modify properties
            obj.Fs = Fs;
            obj.N = N;
            obj.differential = differential;
        end
    end
end