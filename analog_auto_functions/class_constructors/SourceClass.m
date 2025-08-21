classdef SourceClass < SoftCellClass
    % This is a subclass of SoftCellClass for source cells. Therefore, it
    % only has a defined output port.

    % Properties:
    %   output_type [str]: output signal type definition
    %   dst_blocks [cell array]: cell array of structs that contain
    %       references to all blocks that this soft cell block feeds into
    %       1. block: SoftCellClass obj receiving signal from this cell 
    %       2. port [int]: input port number of 'block' that receives this
    %           connection
    %       3. net [str]: name of net connecting this cell and 'block'
    %       *This cell array only has one entry, because we only have one
    %       output port. 
    %   differential [bool]: if true, build this soft cell in a
    %       differential manner

    properties
        output_type string = "none"
    end

    properties (Hidden = true)
        dst_blocks = {struct('block', {[]}, 'port', [], 'net', [])}
        differential logical = 0
    end

    methods   
        %% CLASS CONSTRUCTOR
        function obj = SourceClass(unique_name, signal_type, sys_path)
            % by default, source doesn't contribute to the system
            % frequency response, so tf = 1
            source_tf = tf(1);
            source_tf.InputName = unique_name + "_in";
            source_tf.OutputName = unique_name + "_out";
     
            obj@SoftCellClass(unique_name, source_tf, sys_path); 
            obj.output_type = signal_type;
            
        end
    end
end