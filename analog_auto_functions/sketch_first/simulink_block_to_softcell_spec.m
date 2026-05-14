function block_spec = simulink_block_to_softcell_spec(block_path)
%SIMULINK_BLOCK_TO_SOFTCELL_SPEC Normalize one sketch block.
%   BLOCK_SPEC = SIMULINK_BLOCK_TO_SOFTCELL_SPEC(BLOCK_PATH) maps a
%   top-level Simulink block into a conservative soft-cell import record.
%
%   Supported cases in this first version:
%   - Sine Wave -> SineSource
%   - Constant -> ConstSource
%   - analog_soft_cells/Transconductance -> GmClass
%   - analog_soft_cells/Transimpedance -> RmClass
%   - analog_soft_cells/Current-Voltage Probe -> IVSink
%
%   Ambiguous library blocks can be overridden by setting the block Tag to
%   softcell:ClassName. Example: softcell:integIVzClass

    block_path = string(block_path);
    name = string(get_param(block_path, 'Name'));
    model_name = local_model_name(block_path);

    block_spec = struct( ...
        'name', name, ...
        'var_name', string(matlab.lang.makeValidName(char(name))), ...
        'path', block_path, ...
        'relative_path', erase(block_path, model_name + "/"), ...
        'path_depth', count(block_path, "/"), ...
        'reference_block', local_try_get_param(block_path, 'ReferenceBlock'), ...
        'block_type', local_try_get_param(block_path, 'BlockType'), ...
        'mask_type', local_try_get_param(block_path, 'MaskType'), ...
        'tag', local_try_get_param(block_path, 'Tag'), ...
        'class_name', "", ...
        'parent_container_name', local_parent_container_name(block_path), ...
        'child_names', strings(1, 0), ...
        'interface_input_child_name', "", ...
        'interface_output_child_name', "", ...
        'constructor_args', {{}}, ...
        'seed_parameters', struct(), ...
        'supported', false, ...
        'notes', strings(1, 0));

    explicit_class = local_tag_override(block_spec.tag);

    if strlength(explicit_class) > 0
        [block_spec.class_name, block_spec.constructor_args, block_spec.seed_parameters, block_spec.supported, notes] = ...
            local_override_mapping(explicit_class, block_spec);
        block_spec.notes = [block_spec.notes, notes];
        return
    end

    ref = block_spec.reference_block;
    blk = block_spec.block_type;

    if matches(ref, "analog_soft_cells/Transconductance") || local_has_child_block(block_path, "Gm")
        gm_seed = local_try_get_param(block_path, 'Gm');
        if strlength(gm_seed) == 0
            gm_seed = local_try_get_param(block_path + "/Gm/DC Gain", 'Gain');
        end
        block_spec.class_name = "GmClass";
        block_spec.supported = true;
        block_spec.seed_parameters = struct('Gm_seed', gm_seed);
        block_spec.constructor_args = { ...
            "unique_name", ...
            "Gm_min", ...
            "Av_min", ...
            "BW_min", ...
            "expected_CL", ...
            "sys_path"};
        block_spec.notes(end + 1) = "Imported " + name + " as GmClass. Review Av/BW/load placeholders before running the generated script.";
    elseif matches(ref, "analog_soft_cells/Transimpedance") || (local_has_child_block(block_path, "Op-amp Pole") && local_has_child_block(block_path, "DC Gain"))
        rm_seed = local_try_get_param(block_path, 'Rm');
        block_spec.class_name = "RmClass";
        block_spec.supported = true;
        block_spec.seed_parameters = struct('Rm_seed', rm_seed);
        block_spec.constructor_args = { ...
            "unique_name", ...
            "Rm_min", ...
            "Av_min", ...
            "BW_min", ...
            "Cs", ...
            "expected_CL", ...
            "differential", ...
            "sys_path"};
        block_spec.notes(end + 1) = "Imported " + name + " as RmClass. Review op-amp sizing placeholders before running the generated script.";
    elseif matches(ref, "analog_soft_cells/Current-Voltage Probe") || (local_has_child_block(block_path, "Probe") && local_has_child_block(block_path, "Sum"))
        block_spec.class_name = "IVSink";
        block_spec.supported = true;
        block_spec.seed_parameters = struct();
        block_spec.constructor_args = { ...
            "unique_name", ...
            "signal_type", ...
            "Rload", ...
            "Cload", ...
            "differential", ...
            "sys_path"};
        block_spec.notes(end + 1) = "Imported " + name + " as IVSink. The sink signal type is not encoded in the probe block, so the generated script leaves it explicit.";
    elseif matches(ref, "simulink/Sources/Sine Wave") || matches(blk, "SineWave") || matches(blk, "Sin")
        freq_expr = local_try_get_param(block_path, 'Frequency');
        amp_expr = local_try_get_param(block_path, 'Amplitude');
        phase_expr = local_try_get_param(block_path, 'Phase');
        block_spec.class_name = "SineSource";
        block_spec.supported = true;
        block_spec.seed_parameters = struct( ...
            'frequency_expr', freq_expr, ...
            'amplitude_expr', amp_expr, ...
            'phase_expr', phase_expr);
        block_spec.constructor_args = { ...
            "unique_name", ...
            "frequency", ...
            "phase", ...
            "amplitude", ...
            "VOCM", ...
            "signal_type", ...
            "differential", ...
            "sys_path"};
        block_spec.notes(end + 1) = "Imported " + name + " as SineSource. Frequency and phase were copied from the sketch block as seed expressions.";
    elseif matches(ref, "simulink/Sources/Constant") || matches(blk, "Constant")
        value_expr = local_try_get_param(block_path, 'Value');
        block_spec.class_name = "ConstSource";
        block_spec.supported = true;
        block_spec.seed_parameters = struct('value_expr', value_expr);
        block_spec.constructor_args = { ...
            "unique_name", ...
            "VOCM", ...
            "signal_type", ...
            "differential", ...
            "sys_path"};
        block_spec.notes(end + 1) = "Imported " + name + " as ConstSource. The generated script treats the Constant value as a seed for VOCM in the single-ended case.";
    elseif local_is_hierarchy_container(block_path)
        [child_names, input_child_name, output_child_name] = local_hierarchy_interface_info(block_path);
        block_spec.class_name = "HierarchyCellClass";
        block_spec.supported = true;
        block_spec.child_names = child_names;
        block_spec.interface_input_child_name = input_child_name;
        block_spec.interface_output_child_name = output_child_name;
        block_spec.seed_parameters = struct('description', "Imported hierarchy container");
        block_spec.constructor_args = { ...
            "unique_name", ...
            "sys_path", ...
            "description"};
        block_spec.notes(end + 1) = "Imported " + name + " as HierarchyCellClass. Child soft cells should be recreated inside this container path.";
    elseif local_has_child_block(block_path, "Integ")
        k_seed = local_try_get_param(block_path, 'K');
        if strlength(k_seed) == 0
            k_seed = local_try_get_param(block_path + "/Integ/DC Gain", 'Gain');
        end
        block_spec.class_name = "integIVzClass";
        block_spec.supported = true;
        block_spec.seed_parameters = struct('K_seed', k_seed);
        block_spec.constructor_args = { ...
            "unique_name", ...
            "K", ...
            "Av_min", ...
            "fnd_min", ...
            "expected_CL", ...
            "differential", ...
            "sys_path"};
        block_spec.notes(end + 1) = "Imported " + name + " as integIVzClass using flattened-subsystem heuristics. Review polarity and loading placeholders before running the generated script.";
    else
        block_spec.notes(end + 1) = "Skipping unsupported sketch block " + name + " (" + local_best_label(block_spec) + ").";
        if matches(ref, "analog_soft_cells/Integrator")
            block_spec.notes(end + 1) = "The Integrator library block is intentionally left unsupported in automatic import because it can represent multiple soft-cell classes. Set Tag to softcell:integIVzClass or another explicit class to import it safely.";
        end
    end
end

function tf = local_has_child_block(block_path, child_name)
    try
        handle = getSimulinkBlockHandle(block_path + "/" + child_name);
        tf = handle ~= -1;
    catch
        tf = false;
    end
end

function tf = local_is_hierarchy_container(block_path)
    try
        if ~matches(string(get_param(block_path, 'BlockType')), "SubSystem")
            tf = false;
            return
        end

        has_in = getSimulinkBlockHandle(block_path + "/In1") ~= -1;
        has_out = getSimulinkBlockHandle(block_path + "/Out1") ~= -1;
        child_blocks = find_system(block_path, 'SearchDepth', 1, 'Type', 'Block');
        child_blocks = string(child_blocks(:)');
        child_blocks = child_blocks(child_blocks ~= block_path);

        supported_child_count = 0;
        for i = 1:length(child_blocks)
            child_name = erase(child_blocks(i), block_path + "/");
            if any(child_name == ["In1", "Out1"])
                continue
            end
            child_spec = simulink_block_to_softcell_spec(child_blocks(i));
            if child_spec.supported && child_spec.class_name ~= "HierarchyCellClass"
                supported_child_count = supported_child_count + 1;
            end
        end

        tf = has_in && has_out && supported_child_count > 0;
    catch
        tf = false;
    end
end

function [child_names, input_child_name, output_child_name] = local_hierarchy_interface_info(block_path)
    child_names = strings(1, 0);
    input_child_name = "";
    output_child_name = "";

    child_blocks = find_system(block_path, 'SearchDepth', 1, 'Type', 'Block');
    child_blocks = string(child_blocks(:)');
    child_blocks = child_blocks(child_blocks ~= block_path);

    for i = 1:length(child_blocks)
        child_name = erase(child_blocks(i), block_path + "/");
        if any(child_name == ["In1", "Out1"])
            continue
        end
        child_spec = simulink_block_to_softcell_spec(child_blocks(i));
        if child_spec.supported && child_spec.class_name ~= "HierarchyCellClass"
            child_names(end + 1) = child_spec.name; %#ok<AGROW>
        end
    end

    try
        p_in = get_param(block_path + "/In1", 'PortConnectivity');
        valid = p_in(1).DstBlock(p_in(1).DstBlock ~= -1);
        if ~isempty(valid)
            input_child_name = string(get_param(valid(1), 'Name'));
        end
    catch
    end

    try
        p_out = get_param(block_path + "/Out1", 'PortConnectivity');
        if ~isempty(p_out(1).SrcBlock) && p_out(1).SrcBlock ~= -1
            output_child_name = string(get_param(p_out(1).SrcBlock(1), 'Name'));
        end
    catch
    end
end

function parent_name = local_parent_container_name(block_path)
    parts = split(block_path, "/");
    if numel(parts) <= 2
        parent_name = "";
    else
        parent_name = parts(end - 1);
    end
end

function [class_name, constructor_args, seed_parameters, supported, notes] = local_override_mapping(explicit_class, block_spec)
    notes = strings(1, 0);
    constructor_args = {};
    seed_parameters = struct();
    class_name = explicit_class;
    supported = false;

    switch explicit_class
        case "NortonClass"
            class_name = "NortonClass";
            constructor_args = { ...
                "unique_name", ...
                "sys_path"};
            seed_parameters = struct();
            supported = true;
            notes(end + 1) = "Imported " + block_spec.name + " through Tag override as NortonClass.";
        case "TheveninClass"
            class_name = "TheveninClass";
            constructor_args = { ...
                "unique_name", ...
                "sys_path"};
            seed_parameters = struct();
            supported = true;
            notes(end + 1) = "Imported " + block_spec.name + " through Tag override as TheveninClass.";
        case "integIVzClass"
            k_seed = local_try_get_param(block_spec.path, 'K');
            class_name = "integIVzClass";
            constructor_args = { ...
                "unique_name", ...
                "K", ...
                "Av_min", ...
                "fnd_min", ...
                "expected_CL", ...
                "differential", ...
                "sys_path"};
            seed_parameters = struct('K_seed', k_seed);
            supported = true;
            notes(end + 1) = "Imported " + block_spec.name + " through Tag override as integIVzClass.";
        case "HierarchyCellClass"
            class_name = "HierarchyCellClass";
            constructor_args = { ...
                "unique_name", ...
                "sys_path", ...
                "description"};
            seed_parameters = struct();
            supported = true;
            notes(end + 1) = "Imported " + block_spec.name + " through Tag override as HierarchyCellClass.";
        otherwise
            notes(end + 1) = "Block " + block_spec.name + " requested explicit class " + explicit_class + ", but that override is not supported by the current importer.";
    end
end

function value = local_try_get_param(block_path, param_name)
    try
        raw = get_param(block_path, param_name);
        if ischar(raw)
            value = string(raw);
        elseif isstring(raw)
            value = raw;
        else
            value = string(raw);
        end
    catch
        value = "";
    end
end

function model_name = local_model_name(block_path)
    parts = split(block_path, "/");
    model_name = parts(1);
end

function explicit_class = local_tag_override(tag_value)
    tag_value = string(tag_value);
    prefix = "softcell:";
    if startsWith(tag_value, prefix)
        explicit_class = extractAfter(tag_value, strlength(prefix));
    else
        explicit_class = "";
    end
end

function label = local_best_label(block_spec)
    if strlength(block_spec.reference_block) > 0
        label = block_spec.reference_block;
    elseif strlength(block_spec.mask_type) > 0
        label = block_spec.mask_type;
    else
        label = block_spec.block_type;
    end
end
