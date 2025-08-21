classdef SinkClass < SoftCellClass
    % This is a subclass of SoftCellClass for sink objects. Therefore, it
    % only has a defined input port.

    % Properties:
    %   input_type [str]: input signal type definition
    %   src_blocks [cell array]: cell array of structs that contain
    %       references to all blocks that feed into this soft cell block
    %       1. block: SoftCellClass obj feeding signal to this cell 
    %       2. port [int]: output port number of 'block' that feeds this
    %           connection
    %       3. net [str]: name of net connecting this cell and 'block'
    %       *This cell array only has one entry, because we only have one
    %       input port. 
    %   differential [bool]: if true, build this soft cell in a
    %       differential manner

    properties
        input_type string = "none"
    end

    properties (Hidden = true)
        src_blocks = {struct('block', {[]}, 'port', [], 'net', [])}
        differential logical = 0
    end

    methods     
        %% CLASS CONSTRUCTOR
        function obj = SinkClass(unique_name, signal_type, sys_path)
            % by default, sink doesn't contribute to the system
            % frequency response, so tf = 1
            sink_tf = tf(1);
            sink_tf.InputName = unique_name + "_in";
            sink_tf.OutputName = unique_name + "_out";
     
            obj@SoftCellClass(unique_name, sink_tf, sys_path); 
            obj.input_type = signal_type;
        end
    end
end