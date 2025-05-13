classdef SoftCellClass < handle
    % This base class represents a soft cell that contains:
    %   1) a tf model object representing a soft cell's frequency response
    %   2) a unique reference to a Simulink block that represents the soft
    %   cell's time domain response
    %   3) if this cell is in a feedback loop(s), stores the name of the
    %   sumblk that closes that loop. if this cell is nested in multiple
    %   feedback loops, the first sumblk cell in this cell array is the
    %   innermost loop, as if in a stack configuration
    %   4) the PDK used to design this system
    %   5) system supply voltages

    properties
        tf % Control Systems Toolbox tf object
        path string % path of the associated Simulink block
        unique_name string % soft cell unique name
    end

    properties (Hidden = true)
        PDK = "FreePDK_45nm_VTG" % choose out of [3400_180nm, TSMC_65nm_LP, or FreePDK_45nm_VTG]
        feedback_sumblks = struct('sumblk', {[]}, 'loopgain', [], 'mixing_type', {[]})
        VDD = NaN
        VSS = NaN
        differential = 0 % marks if cell topology is differential or not
    end

    methods    
        %% CLASS CONSTRUCTOR
        function obj = SoftCellClass(unique_name, sys_tf, sys_path)
            obj.unique_name = unique_name;
            obj.tf = sys_tf;
            obj.path = sys_path;

            % set supply voltages
            if matches(obj.PDK, "3400_180nm")
                obj.VDD = 5; obj.VSS = 0;
            elseif matches(obj.PDK, "FreePDK_45nm_VTG")
                obj.VDD = 1.8; obj.VSS = 0;
            end
        end
    end
end