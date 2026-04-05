classdef PulseSource < IVSource
    % This is a subclass of IVSource for pulse sources.

    % Properties:
    %   frequency [num]: input frequency (Hz)
    %   delay [num]: initial delay (s)
    %   amplitude [num]: input pulse amplitude (V or A)
    %   rise_fall_times [num]: rise/fall time of pulse wave (s)
    %       *Only relevant for netlist simulations
    %   duty_cycle [num]: input pulse duty cycle (from 0 to 1)

    % NOTE: The amplitude is centered differentially around VOCM of the
    % pulse. For example, if VOCM = 0, the negative duty cycle of the pulse
    % will be negative-valued.

    properties
        frequency {mustBeNumeric}
        delay {mustBeNumeric}
        amplitude {mustBeNumeric} = 1
        rise_fall_time {mustBeNumeric} = 1e-9
        duty_cycle {mustBeNumeric} = 0.5
    end

    methods   
        %% CLASS CONSTRUCTOR
        function obj = PulseSource(unique_name, frequency, delay, amplitude, duty_cycle, rise_fall_time, VOCM, signal_type, differential, sys_path)
            % construct source cell (creates tf = 1 model)
            obj@IVSource(unique_name, VOCM, signal_type, sys_path);

            % create sine source block in simulink
            block_name = sys_path + "/" + unique_name;
            add_block('analog_soft_cells/Pulse Source', block_name);
            set_param(block_name, 'PulseType', 'Time based');
            set_param(block_name, 'TimeSource', 'Use simulation time');
            set_param(block_name, 'fin', num2str(frequency));
            set_param(block_name, 'amplitude', num2str(amplitude));
            set_param(block_name, 'duty_cycle', num2str(duty_cycle));
            set_param(block_name, 'delay', num2str(delay));

            % modify properties
            obj.frequency = frequency;
            obj.delay = delay;
            obj.amplitude = amplitude;
            obj.duty_cycle = duty_cycle;
            obj.rise_fall_time = rise_fall_time;
            obj.differential = differential;
        end
    end
end