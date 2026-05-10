classdef HierarchyCellClass < SoftCellClass
    % Container-only soft cell that groups other soft cells in a Simulink
    % subsystem without implying a specific circuit implementation.

    properties
        child_cells = {}
        description string = ""
        subsystem_path string
        input_type string = "none"
        output_type string = "none"
    end

    properties (Hidden = true)
        src_blocks = {struct('block', {[]}, 'port', [], 'net', {[]})}
        dst_blocks = {struct('block', {[]}, 'port', [], 'net', {[]})}
        Rin {mustBeNumeric} = Inf
        Rout {mustBeNumeric} = Inf
        Cin {mustBeNumeric} = 0
        Cout {mustBeNumeric} = 0
        VICM {mustBeNumeric} = NaN
        VOCM {mustBeNumeric} = NaN
        interface_input_cell = []
        interface_output_cell = []
        interface_input_port = 1
        interface_output_port = 1
    end

    methods
        function obj = HierarchyCellClass(unique_name, sys_path, description)
            if nargin < 3
                description = "";
            end

            hierarchy_tf = tf(1);
            hierarchy_tf.InputName = unique_name + "_in";
            hierarchy_tf.OutputName = unique_name + "_out";

            obj@SoftCellClass(unique_name, hierarchy_tf, sys_path);

            obj.description = description;
            obj.is_hierarchy_container = true;
            obj.is_netlistable = false;
            obj.subsystem_path = obj.get_block_path();

            add_block('simulink/Ports & Subsystems/Subsystem', obj.subsystem_path);
            set_param(obj.subsystem_path, 'LinkStatus', 'none');

            % Remove the default passthrough ports so the subsystem starts
            % as a clean grouping container for soft cells.
            if getSimulinkBlockHandle(obj.subsystem_path + "/In1") ~= -1
                delete_line(obj.subsystem_path, "In1/1", "Out1/1");
                delete_block(obj.subsystem_path + "/In1");
                delete_block(obj.subsystem_path + "/Out1");
            end
        end

        function register_child(obj, child_cell)
            if ~isa(child_cell, "SoftCellClass")
                error("ERROR: Hierarchy containers may only register SoftCellClass objects.");
            end
            if isequal(child_cell, obj)
                error("ERROR: A hierarchy container cannot register itself as a child.");
            end

            for i = 1:length(obj.child_cells)
                if isequal(obj.child_cells{i}, child_cell)
                    return
                end
            end

            obj.child_cells{end+1} = child_cell;
            child_cell.attach_to_container(obj);

            if ~matches(child_cell.path, obj.subsystem_path)
                warning('SoftCells:general', ...
                    "WARNING: %s is registered under hierarchy %s, but its Simulink parent path is %s instead of %s. Create child soft cells with the subsystem path if you want visual encapsulation.", ...
                    child_cell.unique_name, obj.unique_name, child_cell.path, obj.subsystem_path);
            end
        end

        function register_children(obj, child_cells)
            for i = 1:length(child_cells)
                obj.register_child(child_cells{i});
            end
        end

        function names = get_child_names(obj)
            names = strings(1, length(obj.child_cells));
            for i = 1:length(obj.child_cells)
                names(i) = obj.child_cells{i}.unique_name;
            end
        end

        function child_path = get_child_path(obj)
            % destination path child soft cells should use when they are
            % meant to be created inside this hierarchy container
            child_path = obj.subsystem_path;
        end

        function configure_siso_interface(obj, input_cell, input_port, output_cell, output_port)
            % Expose one child input and one child output as the subsystem
            % interface so the hierarchy container behaves like a normal
            % Simulink block at the parent level.
            if ~isa(input_cell, "SoftCellClass") || ~isa(output_cell, "SoftCellClass")
                error("ERROR: HierarchyCellClass interface endpoints must be SoftCellClass objects.");
            end

            obj.register_child(input_cell);
            obj.register_child(output_cell);
            obj.interface_input_cell = input_cell;
            obj.interface_output_cell = output_cell;
            obj.interface_input_port = input_port;
            obj.interface_output_port = output_port;

            inport_path = obj.subsystem_path + "/In1";
            outport_path = obj.subsystem_path + "/Out1";
            if getSimulinkBlockHandle(inport_path) == -1
                add_block('simulink/Ports & Subsystems/In1', inport_path);
            end
            if getSimulinkBlockHandle(outport_path) == -1
                add_block('simulink/Ports & Subsystems/Out1', outport_path);
            end

            try
                add_line(obj.subsystem_path, "In1/1", input_cell.unique_name + "/" + num2str(input_port));
            catch
            end

            try
                add_line(obj.subsystem_path, output_cell.unique_name + "/" + num2str(output_port), "Out1/1");
            catch
            end

            if isprop(input_cell, "input_type")
                obj.input_type = input_cell.input_type;
            end
            if isprop(output_cell, "output_type")
                obj.output_type = output_cell.output_type;
            end

            obj.Rin = input_cell.get_Rin(input_port);
            obj.Cin = input_cell.get_Cin(input_port);
            obj.Rout = output_cell.get_Rout(output_port);
            obj.Cout = output_cell.get_Cout(output_port);
            if isprop(input_cell, "VICM")
                obj.VICM = input_cell.VICM(input_port);
            end
            if isprop(output_cell, "VOCM")
                obj.VOCM = output_cell.VOCM(output_port);
            end

            Simulink.BlockDiagram.arrangeSystem(obj.subsystem_path);
        end

        function set_VICM(obj, VICM, ~)
            obj.VICM = VICM;
            obj.interface_input_cell.set_VICM(VICM, obj.interface_input_port);
        end

        function set_VOCM(obj, VOCM, ~)
            obj.VOCM = VOCM;
            obj.interface_output_cell.set_VOCM(VOCM, obj.interface_output_port);
        end

        function loading_Rin = get_Rin(obj, ~)
            loading_Rin = obj.interface_input_cell.get_Rin(obj.interface_input_port);
            obj.Rin = loading_Rin;
        end

        function loading_Rout = get_Rout(obj, ~)
            loading_Rout = obj.interface_output_cell.get_Rout(obj.interface_output_port);
            obj.Rout = loading_Rout;
        end

        function loading_Cin = get_Cin(obj, ~)
            loading_Cin = obj.interface_input_cell.get_Cin(obj.interface_input_port);
            obj.Cin = loading_Cin;
        end

        function loading_Cout = get_Cout(obj, ~)
            loading_Cout = obj.interface_output_cell.get_Cout(obj.interface_output_port);
            obj.Cout = loading_Cout;
        end

        function load_Rin(obj, Rp, ~)
            obj.interface_input_cell.load_Rin(Rp, obj.interface_input_port);
            obj.Rin = obj.interface_input_cell.get_Rin(obj.interface_input_port);
        end

        function load_Rout(obj, Rp, ~)
            obj.interface_output_cell.load_Rout(Rp, obj.interface_output_port);
            obj.Rout = obj.interface_output_cell.get_Rout(obj.interface_output_port);
        end

        function load_Cin(obj, Cp, ~)
            obj.interface_input_cell.load_Cin(Cp, obj.interface_input_port);
            obj.Cin = obj.interface_input_cell.get_Cin(obj.interface_input_port);
        end

        function load_Cout(obj, Cp, ~)
            obj.interface_output_cell.load_Cout(Cp, obj.interface_output_port);
            obj.Cout = obj.interface_output_cell.get_Cout(obj.interface_output_port);
        end

        function unload_Cout(obj, ~)
            obj.interface_output_cell.unload_Cout(obj.interface_output_port);
            obj.Cout = obj.interface_output_cell.get_Cout(obj.interface_output_port);
        end

        function mirror_external_input(obj, src_cell, src_port)
            obj.src_blocks{1}.block = {src_cell};
            obj.src_blocks{1}.port = src_port;
            obj.interface_input_cell.src_blocks{obj.interface_input_port}.block = {src_cell};
            obj.interface_input_cell.src_blocks{obj.interface_input_port}.port = src_port;
        end

        function mirror_external_output(obj, dst_cell, dst_port)
            obj.dst_blocks{1}.block = {dst_cell};
            obj.dst_blocks{1}.port = dst_port;
            obj.interface_output_cell.dst_blocks{obj.interface_output_port}.block = {dst_cell};
            obj.interface_output_cell.dst_blocks{obj.interface_output_port}.port = dst_port;
        end
    end
end
