classdef SineSource < IVSource
    % This is a subclass of IVSource for sinusoidal sources.

    % Properties:
    %   frequency [num]: sinusoidal input frequency (Hz)
    %   phase [num]: initial phase shift (deg)
    %   amplitude [num]: input amplitude (V or A)

    properties
        frequency {mustBeNumeric}
        phase {mustBeNumeric}
        amplitude {mustBeNumeric}
    end

    methods   
        %% CLASS CONSTRUCTOR
        function obj = SineSource(unique_name, frequency, phase, amplitude, VOCM, signal_type, differential, sys_path)
            % construct source cell (creates tf = 1 model)
            obj@IVSource(unique_name, VOCM, signal_type, sys_path);

            % create sine source block in simulink
            block_name = sys_path + "/" + unique_name;
            add_block('simulink/Sources/Sine Wave', block_name);
            set_param(block_name, 'SineType', 'Time based');
            set_param(block_name, 'TimeSource', 'Use simulation time');
            set_param(block_name, 'Frequency', num2str(frequency) + "*2*pi");
            set_param(block_name, 'Amplitude', num2str(amplitude));
            set_param(block_name, 'Phase', num2str(deg2rad(phase))); % convert to rad

            % modify properties
            obj.frequency = frequency;
            obj.phase = phase;
            obj.amplitude = amplitude;
            obj.differential = differential;
        end

        function set_amplitude(obj, A)
            % change input amplitude
            obj.amplitude = A;
    
            % update Simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Amplitude', num2str(A));
        end

        % ideal voltage source: no output impedance
        function loading_Rout = get_Rout(obj, ~)
            loading_Rout = Inf;
        end

        function loading_Cout = get_Cout(obj, ~)
            loading_Cout = 0;
        end
    end
end