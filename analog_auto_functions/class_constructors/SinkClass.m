classdef SinkClass < SoftCellClass
    % This is a subclass of SoftCellClass for sink objects.
    % Only has a defined input port
    % Additionally defines:
    %   1) signal type
    %   2) reference to source block routed to this block

    properties
        input_type string = "none"
    end

    properties (Hidden = true)
        src_blocks = {struct('block', {[]}, 'port', [], 'net', [])}
    end

    methods     
        %% CLASS CONSTRUCTOR
        function obj = SinkClass(unique_name, signal_type, sys_path)
            % by default, sink doesn't contribute to the system
            % frequency response, so tf = 1
            sink_tf = tf(1);
            sink_tf.InputName = unique_name + "_in";
     
            obj@SoftCellClass(unique_name, sink_tf, sys_path); 
            obj.input_type = signal_type;
        end
    end
end