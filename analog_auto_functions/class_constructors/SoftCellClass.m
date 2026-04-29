classdef SoftCellClass < handle
    % This is the base class for soft cell objects.

    % Properties:
    %   tf: tf model object representing soft cell's freq. response
    %   path [str]: path/reference to Simulink block that represents this
    %       soft cell's transient response
    %   unique_name [str]: unique name for this soft cell object
    %   PDK [str]: specifies which PDK this soft cell shall use
    %   feedback_sumblks [struct]: if this soft cell is part of a feedback
    %       loop, this struct stores properties about that feedback loop
    %       used to calculate impedance loading
    %       1. sumblk [cell array]: cell array of SoftCellClass objects.
    %           For each FB loop this soft cell is inside, the sumblk
    %           closing that FB loop is added to this cell array.
    %       2. loopgain [num array]: array containing loop gain values of
    %           each FB loop this soft cell is inside
    %       3. mixing_type [cell array]: cell array of entries that are 
    %           either "shunt" or "series", to mark if each FB loop this
    %           cell is inside is of shunt or series mixing type
    %   VDD [num]: positive supply of the specified PDK
    %   VSS [num]: negative supply of the specified PDK
    %   VDD_net [str]: name of VDD net
    %   VSS_net [str]: name of VSS net
    %   real_sizing [bool]: indicates whether or not we are using realistic
    %       sizing parameters or not (default is True)

    properties
        tf % Control Systems Toolbox tf object
        path string % path of the associated Simulink block
        unique_name string % soft cell unique name
    end

    properties (Hidden = true)
        PDK string = "FreePDK_45nm_VTG" % choose out of [3400_180nm, TSMC_65nmLP_lvt, or FreePDK_45nm_VTG]
        feedback_sumblks = struct('sumblk', {[]}, 'loopgain', [], 'mixing_type', {[]})
        VDD {mustBeNumeric}
        VSS {mustBeNumeric}
        VDD_net string = "VDD"
        VSS_net string = "VSS"
        real_sizing logical = true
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
            elseif matches(obj.PDK, "FreePDK_45nm_VTG") || matches(obj.PDK, "TSMC_65nmLP_lvt")
                obj.VDD = 1.8; obj.VSS = 0;
            end
        end
    end
end