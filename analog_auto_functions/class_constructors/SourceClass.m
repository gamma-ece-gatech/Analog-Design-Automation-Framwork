classdef SourceClass < SoftCellClass
    % This is a subclass of SoftCellClass for source objects.
    % Only has a defined output port
    % Additionally defines:
    %   1) signal type
    %   2) references to all destination blocks routed to this block

    properties
        output_type string = "none"
    end

    properties (Hidden = true)
        dst_blocks = {struct('block', {[]}, 'port', [], 'net', [])}
    end

    methods   
        %% CLASS CONSTRUCTOR
        function obj = SourceClass(unique_name, signal_type, sys_path)
            % by default, source doesn't contribute to the system
            % frequency response, so tf = 1
            source_tf = tf(1);
            source_tf.OutputName = unique_name + "_out";
     
            obj@SoftCellClass(unique_name, source_tf, sys_path); 
            obj.output_type = signal_type;
            
        end
    end
end