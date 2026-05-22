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
        hierarchy_group string = "" % slash-delimited logical hierarchy label
        is_hierarchy_container logical = false
        is_netlistable logical = true
        queries_upstream_output_impedance logical = false
    end

    properties (Hidden = true)
        PDK string % choose out of [3400_180nm, TSMC_65nmLP_lvt, or FreePDK_45nm_VTG]
        feedback_sumblks = struct('sumblk', {[]}, 'loopgain', [], 'mixing_type', {[]})
        feedback_loading_applied logical = false
        VDD {mustBeNumeric}
        VSS {mustBeNumeric}
        VDD_net string = "VDD"
        VSS_net string = "VSS"
        real_sizing logical = true
        parent_container = []
    end

    methods    
        %% CLASS CONSTRUCTOR
        function obj = SoftCellClass(unique_name, sys_tf, sys_path)
            obj.unique_name = unique_name;
            obj.tf = sys_tf;
            obj.path = sys_path;
            obj.hierarchy_group = unique_name;
            obj.PDK = get_default_pdk();

            % set supply voltages
            if matches(obj.PDK, "3400_180nm")
                obj.VDD = 5; obj.VSS = 0;
            elseif matches(obj.PDK, "FreePDK_45nm_VTG") || matches(obj.PDK, "TSMC_65nmLP_lvt")
                obj.VDD = 1.8; obj.VSS = 0;
            else
                error('SoftCells:general', ...
                    'Unsupported default PDK "%s" in project config.', obj.PDK);
            end
        end

        function block_path = get_block_path(obj)
            % returns the full Simulink path of this soft cell block
            block_path = obj.path + "/" + obj.unique_name;
        end

        function attach_to_container(obj, container)
            % store hierarchy metadata for a child soft cell
            obj.parent_container = container;
            obj.hierarchy_group = container.hierarchy_group + "/" + obj.unique_name;
        end

        function loading_Rout = get_export_Rout(obj, out_num)
            % Return the output resistance exported to downstream blocks.
            % By default this matches the block's routed output impedance.
            if nargin < 2
                out_num = 1;
            end
            loading_Rout = obj.get_Rout(out_num);
        end

        function loading_Cout = get_export_Cout(obj, out_num)
            % Return the output capacitance exported to downstream blocks.
            % By default this matches the block's routed output capacitance.
            if nargin < 2
                out_num = 1;
            end
            loading_Cout = obj.get_Cout(out_num);
        end
    end
end
