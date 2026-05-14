function script_text = generate_m_script_from_spec(spec, output_script)
%GENERATE_M_SCRIPT_FROM_SPEC Emit a script scaffold from an imported sketch.
%   SCRIPT_TEXT = GENERATE_M_SCRIPT_FROM_SPEC(SPEC) returns the scaffold
%   text.
%
%   GENERATE_M_SCRIPT_FROM_SPEC(SPEC, OUTPUT_SCRIPT) additionally writes
%   the scaffold to OUTPUT_SCRIPT.

    narginchk(1, 2);

    if nargin < 2
        output_script = "";
    else
        output_script = string(output_script);
    end

    lines = strings(0, 1);
    lines(end + 1) = "% Sketch-first scaffold generated from a Simulink soft-cell sketch.";
    lines(end + 1) = "% This script keeps the existing script-first flow intact.";
    lines(end + 1) = "% Fill in TODO placeholders, then run the normal behavioral -> netlist -> back-annotation flow.";
    lines(end + 1) = "";
    lines(end + 1) = "clear;";
    lines(end + 1) = "clc;";
    lines(end + 1) = "";
    lines(end + 1) = "setup_project_environment();";
    lines(end + 1) = "load_system('analog_soft_cells');";
    lines(end + 1) = "";
    lines(end + 1) = "mymodel = '" + spec.model_name + "_from_sketch';";
    lines(end + 1) = "if bdIsLoaded(mymodel)";
    lines(end + 1) = "    close_system(mymodel, 0);";
    lines(end + 1) = "end";
    lines(end + 1) = "open_system(new_system(mymodel));";
    lines(end + 1) = "";

    if ~isempty(spec.warnings)
        lines(end + 1) = "%% Import notes";
        for i = 1:length(spec.warnings)
            lines(end + 1) = "% NOTE: " + spec.warnings(i);
        end
        lines(end + 1) = "";
    end

    lines(end + 1) = "%% Block-level specs imported from sketch";

    supported_blocks = spec.blocks([spec.blocks.supported]);
    if ~isempty(supported_blocks)
        [~, sort_idx] = sort([supported_blocks.path_depth]);
        supported_blocks = supported_blocks(sort_idx);
    end
    unsupported_blocks = spec.blocks(~[spec.blocks.supported]);

    for i = 1:length(supported_blocks)
        block_lines = local_block_scaffold(supported_blocks(i));
        block_lines = string(block_lines);
        for j = 1:numel(block_lines)
            lines(end + 1) = block_lines(j); %#ok<AGROW>
        end
    end

    if ~isempty(unsupported_blocks)
        lines(end + 1) = "%% Unsupported sketch blocks that need manual translation";
        for i = 1:length(unsupported_blocks)
            lines(end + 1) = "% TODO: manually translate block '" + unsupported_blocks(i).name + "' (" + local_best_label(unsupported_blocks(i)) + ").";
        end
        lines(end + 1) = "";
    end

    route_plan = generate_route_plan_from_spec(spec);
    connect_plan = generate_connect_plan_from_spec(spec);

    if ~isempty(route_plan.hierarchy_membership_lines)
        lines(end + 1) = "%% Hierarchy membership imported from sketch";
        for i = 1:length(route_plan.hierarchy_membership_lines)
            lines(end + 1) = route_plan.hierarchy_membership_lines(i);
        end
        lines(end + 1) = "";
    end

    lines(end + 1) = "%% Imported connection plan";
    lines(end + 1) = "design_connections = { ...";
    for i = 1:length(spec.connections)
        conn = spec.connections(i);
        line = "    struct(""src"", """ + conn.src + """, ""src_port"", " + num2str(conn.src_port) + ...
            ", ""dst"", """ + conn.dst + """, ""dst_port"", " + num2str(conn.dst_port) + ")";
        if i < length(spec.connections)
            line = line + ", ...";
        end
        lines(end + 1) = line;
    end
    lines(end + 1) = "};";
    lines(end + 1) = "";

    if ~isempty(route_plan.route_lines)
        lines(end + 1) = "%% Auto-generated routing calls";
        for i = 1:length(route_plan.route_lines)
            if i == 1 && strlength(route_plan.route_lines(i)) == 0
                continue
            end
            lines(end + 1) = route_plan.route_lines(i);
        end
        if ~isempty(route_plan.hierarchy_interface_lines)
            lines(end + 1) = "";
            lines(end + 1) = "%% Hierarchy interfaces imported from sketch";
            for i = 1:length(route_plan.hierarchy_interface_lines)
                lines(end + 1) = route_plan.hierarchy_interface_lines(i);
            end
        end
        lines(end + 1) = "";
        lines(end + 1) = "%% Transfer-function assembly";
        for i = 1:length(connect_plan.lines)
            lines(end + 1) = connect_plan.lines(i);
        end
        lines(end + 1) = "";
        lines(end + 1) = "%% Optional push-back sync to the original sketch";
        lines(end + 1) = "sync_original_sketch = false; % set true to push resolved values back into the imported sketch";
        lines(end + 1) = "if sync_original_sketch";
        lines(end + 1) = "    sync_soft_cells_to_sketch_model(""" + spec.model_name + """, {" + strjoin(local_sync_var_names(spec), ", ") + "}, true);";
        lines(end + 1) = "end";
        lines(end + 1) = "";
    else
        lines(end + 1) = "%% Manual routing step required";
        lines(end + 1) = "% TODO: translate design_connections into series_route or custom routing calls.";
        lines(end + 1) = "";
    end

    lines(end + 1) = "%% Next steps";
    lines(end + 1) = "% 1. Replace placeholder specs with real design targets.";
    lines(end + 1) = "% 2. Confirm routing and common-mode assumptions.";
    lines(end + 1) = "% 3. Continue with the normal behavioral validation and netlisting flow.";
    lines(end + 1) = "";
    lines(end + 1) = "% close_system(mymodel);";

    script_text = join(lines, newline);

    if strlength(output_script) > 0
        fid = fopen(char(output_script), 'w');
        if fid == -1
            error('SoftCells:general', 'Unable to open output script %s for writing.', output_script);
        end
        cleanup = onCleanup(@() fclose(fid));
        fprintf(fid, '%s\n', char(script_text));
        clear cleanup
    end
end

function lines = local_block_scaffold(block_spec)
    lines = strings(0, 1);
    v = block_spec.var_name;
    n = block_spec.name;

    lines(end + 1) = "% " + block_spec.class_name + " imported from sketch block '" + n + "'";

    switch block_spec.class_name
        case "HierarchyCellClass"
            description_expr = local_default(block_spec.seed_parameters, 'description', "Imported hierarchy container");
            lines(end + 1) = v + "_description = """ + description_expr + """;";
            lines(end + 1) = v + " = HierarchyCellClass(""" + n + """, " + local_sys_path_expr(block_spec) + ", " + v + "_description);";
        case "SineSource"
            freq_expr = local_default(block_spec.seed_parameters, 'frequency_expr', "1e3*2*pi");
            amp_expr = local_default(block_spec.seed_parameters, 'amplitude_expr', "1");
            phase_expr = local_default(block_spec.seed_parameters, 'phase_expr', "0");
            lines(end + 1) = v + "_frequency = " + freq_expr + "; % TODO: convert or replace with Hz-based intent if needed";
            lines(end + 1) = v + "_phase = " + phase_expr + "; % TODO: confirm whether this imported value is already in degrees";
            lines(end + 1) = v + "_amplitude = " + amp_expr + ";";
            lines(end + 1) = v + "_VOCM = 0; % TODO";
            lines(end + 1) = v + "_signal_type = ""voltage""; % TODO";
            lines(end + 1) = v + "_differential = false; % TODO";
            lines(end + 1) = v + " = SineSource(""" + n + """, " + v + "_frequency, " + v + "_phase, " + v + "_amplitude, " + v + "_VOCM, " + v + "_signal_type, " + v + "_differential, " + local_sys_path_expr(block_spec) + ");";
        case "ConstSource"
            value_expr = local_default(block_spec.seed_parameters, 'value_expr', "0");
            lines(end + 1) = v + "_VOCM = " + value_expr + "; % TODO: single-ended seed copied from Constant block";
            lines(end + 1) = v + "_signal_type = ""voltage""; % TODO";
            lines(end + 1) = v + "_differential = false; % TODO";
            lines(end + 1) = v + " = ConstSource(""" + n + """, " + v + "_VOCM, " + v + "_signal_type, " + v + "_differential, " + local_sys_path_expr(block_spec) + ");";
        case "GmClass"
            gm_seed = local_default(block_spec.seed_parameters, 'Gm_seed', "1e-3");
            lines(end + 1) = v + "_Gm_min = " + gm_seed + "; % imported seed";
            lines(end + 1) = v + "_Av_min = 0; % TODO";
            lines(end + 1) = v + "_BW_min = inf; % TODO";
            lines(end + 1) = v + "_expected_CL = 0; % TODO";
            lines(end + 1) = v + " = GmClass(""" + n + """, " + v + "_Gm_min, " + v + "_Av_min, " + v + "_BW_min, " + v + "_expected_CL, " + local_sys_path_expr(block_spec) + ");";
        case "NortonClass"
            lines(end + 1) = v + " = NortonClass(""" + n + """, " + local_sys_path_expr(block_spec) + ");";
        case "TheveninClass"
            lines(end + 1) = v + " = TheveninClass(""" + n + """, " + local_sys_path_expr(block_spec) + ");";
        case "integIVzClass"
            k_seed = local_default(block_spec.seed_parameters, 'K_seed', "1");
            lines(end + 1) = v + "_K = " + k_seed + "; % imported seed";
            lines(end + 1) = v + "_Av_min = 10; % TODO";
            lines(end + 1) = v + "_fnd_min = inf; % TODO";
            lines(end + 1) = v + "_expected_CL = 0; % TODO";
            lines(end + 1) = v + "_differential = false; % TODO";
            lines(end + 1) = v + " = integIVzClass(""" + n + """, " + v + "_K, " + v + "_Av_min, " + v + "_fnd_min, " + v + "_expected_CL, " + v + "_differential, " + local_sys_path_expr(block_spec) + ");";
        case "RmClass"
            rm_seed = local_default(block_spec.seed_parameters, 'Rm_seed', "-1e3");
            lines(end + 1) = v + "_Rm_min = " + rm_seed + "; % imported seed";
            lines(end + 1) = v + "_Av_min = 10; % TODO";
            lines(end + 1) = v + "_BW_min = 1e6; % TODO";
            lines(end + 1) = v + "_Cs = 1e-12; % TODO";
            lines(end + 1) = v + "_expected_CL = 0; % TODO";
            lines(end + 1) = v + "_differential = false; % TODO";
            lines(end + 1) = v + " = RmClass(""" + n + """, " + v + "_Rm_min, " + v + "_Av_min, " + v + "_BW_min, " + v + "_Cs, " + v + "_expected_CL, " + v + "_differential, " + local_sys_path_expr(block_spec) + ");";
        case "IVSink"
            lines(end + 1) = v + "_signal_type = ""voltage""; % TODO";
            lines(end + 1) = v + "_Rload = inf; % TODO";
            lines(end + 1) = v + "_Cload = 0; % TODO";
            lines(end + 1) = v + "_differential = false; % TODO";
            lines(end + 1) = v + " = IVSink(""" + n + """, " + v + "_signal_type, " + v + "_Rload, " + v + "_Cload, " + v + "_differential, " + local_sys_path_expr(block_spec) + ");";
        otherwise
            lines(end + 1) = "% TODO: unsupported imported class " + block_spec.class_name;
    end

    for i = 1:length(block_spec.notes)
        lines(end + 1) = "% NOTE: " + block_spec.notes(i);
    end
    lines(end + 1) = "";
end

function expr = local_sys_path_expr(block_spec)
    if strlength(block_spec.parent_container_name) > 0
        expr = block_spec.parent_container_name + ".get_child_path()";
    else
        expr = "mymodel";
    end
end

function value = local_default(seed_parameters, field_name, fallback)
    if isfield(seed_parameters, field_name)
        raw = string(seed_parameters.(field_name));
        if strlength(raw) > 0
            value = raw;
            return
        end
    end
    value = string(fallback);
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

function var_names = local_sync_var_names(spec)
    supported_blocks = spec.blocks([spec.blocks.supported]);
    if isempty(supported_blocks)
        var_names = strings(1, 0);
        return
    end
    [~, sort_idx] = sort([supported_blocks.path_depth]);
    supported_blocks = supported_blocks(sort_idx);
    var_names = string({supported_blocks.var_name});
end
