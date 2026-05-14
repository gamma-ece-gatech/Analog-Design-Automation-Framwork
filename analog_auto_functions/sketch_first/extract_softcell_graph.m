function spec = extract_softcell_graph(model_name)
%EXTRACT_SOFTCELL_GRAPH Convert a Simulink sketch into a design spec.
%   SPEC = EXTRACT_SOFTCELL_GRAPH(MODEL_NAME) scans the top-level blocks of
%   MODEL_NAME and recovers:
%   - normalized block specs
%   - block-to-block connections
%   - whether the sketch is a simple series chain

    model_name = string(model_name);
    if ~bdIsLoaded(model_name)
        load_system(model_name);
    end

    block_paths = local_find_candidate_blocks(model_name);

    blocks = repmat(local_empty_block_spec(), 1, 0);
    block_map = containers.Map('KeyType', 'char', 'ValueType', 'double');

    for i = 1:length(block_paths)
        block_spec = simulink_block_to_softcell_spec(block_paths(i));
        blocks(end + 1) = block_spec; %#ok<AGROW>
        block_map(char(block_spec.path)) = i;
    end

    connections = repmat(local_empty_connection(), 1, 0);
    seen_edges = containers.Map('KeyType', 'char', 'ValueType', 'logical');

    for i = 1:length(blocks)
        port_data = get_param(blocks(i).path, 'PortConnectivity');
        for port_idx = 1:length(port_data)
            dst_blocks = port_data(port_idx).DstBlock;
            dst_ports = port_data(port_idx).DstPort;

            if isempty(dst_blocks)
                continue
            end

            for dst_idx = 1:length(dst_blocks)
                dst_handle = dst_blocks(dst_idx);
                if dst_handle == -1
                    continue
                end

                dst_path = string(getfullname(dst_handle));
                if ~isKey(block_map, char(dst_path))
                    continue
                end

                src_port = local_normalized_output_port(blocks(i), local_src_port_number(port_data(port_idx).SrcPort, port_idx));
                dst_port = local_normalized_input_port(blocks(block_map(char(dst_path))), local_dst_port_number(dst_ports(dst_idx), 1));
                edge_key = sprintf('%s|%d|%s|%d', ...
                    blocks(i).name, src_port, blocks(block_map(char(dst_path))).name, dst_port);

                if isKey(seen_edges, edge_key)
                    continue
                end

                new_connection = local_empty_connection();
                new_connection.src = blocks(i).name;
                new_connection.src_port = src_port;
                new_connection.dst = blocks(block_map(char(dst_path))).name;
                new_connection.dst_port = dst_port;
                new_connection.src_path = blocks(i).path;
                new_connection.dst_path = dst_path;
                connections(end + 1) = new_connection; %#ok<AGROW>
                seen_edges(edge_key) = true;
            end
        end
    end

    [is_simple_chain, route_order, chain_warnings] = local_detect_simple_chain(blocks, connections);

    spec = struct();
    spec.mode = "sketch-first";
    spec.model_name = model_name;
    spec.model_path = model_name;
    spec.blocks = blocks;
    spec.connections = connections;
    spec.is_simple_chain = is_simple_chain;
    spec.route_order = string(route_order);
    spec.supported_block_names = string({blocks([blocks.supported]).name});
    spec.unsupported_block_names = string({blocks(~[blocks.supported]).name});
    spec.warnings = unique([local_collect_block_warnings(blocks), chain_warnings], 'stable');
end

function block_paths = local_find_candidate_blocks(model_name)
    all_blocks = find_system(model_name, ...
        'LookUnderMasks', 'all', ...
        'FollowLinks', 'on', ...
        'Type', 'Block');
    all_blocks = string(all_blocks(:)');
    all_blocks = all_blocks(all_blocks ~= model_name);

    supported_specs = repmat(local_empty_block_spec(), 1, 0);
    for i = 1:length(all_blocks)
        block_spec = simulink_block_to_softcell_spec(all_blocks(i)); %#ok<AGROW>
        if block_spec.supported
            supported_specs(end + 1) = block_spec; %#ok<AGROW>
        end
    end

    keep_mask = true(1, length(supported_specs));
    for i = 1:length(supported_specs)
        for j = 1:length(supported_specs)
            if i == j
                continue
            end
            if startsWith(supported_specs(i).path + "/", supported_specs(j).path + "/")
                if supported_specs(j).class_name ~= "HierarchyCellClass"
                    keep_mask(i) = false;
                    break
                end
            end
        end
    end

    filtered_specs = supported_specs(keep_mask);
    block_paths = sort(string({filtered_specs.path}));
end

function warnings = local_collect_block_warnings(blocks)
    warnings = strings(1, 0);
    for i = 1:length(blocks)
        warnings = [warnings, string(blocks(i).notes)]; %#ok<AGROW>
    end
    warnings = warnings(strlength(warnings) > 0);
    warnings = unique(warnings, 'stable');
end

function [is_simple_chain, order, warnings] = local_detect_simple_chain(blocks, connections)
    warnings = strings(1, 0);
    order = strings(1, 0);
    is_simple_chain = false;

    if isempty(blocks)
        warnings(end + 1) = "The sketch does not contain any top-level blocks to import.";
        return
    end

    names = string({blocks.name});
    indeg = zeros(size(names));
    outdeg = zeros(size(names));
    edge_map = containers.Map('KeyType', 'char', 'ValueType', 'char');

    for i = 1:length(connections)
        src_idx = find(names == connections(i).src, 1);
        dst_idx = find(names == connections(i).dst, 1);
        if isempty(src_idx) || isempty(dst_idx)
            continue
        end
        outdeg(src_idx) = outdeg(src_idx) + 1;
        indeg(dst_idx) = indeg(dst_idx) + 1;
        edge_map(char(connections(i).src)) = char(connections(i).dst);
    end

    sources = names(indeg == 0);
    sinks = names(outdeg == 0);

    if isempty(connections)
        warnings(end + 1) = "No block-to-block connections were detected in the sketch.";
        return
    end

    if length(sources) ~= 1 || length(sinks) ~= 1
        warnings(end + 1) = "The sketch is not a single chain, so the generated script will include a route plan instead of auto-generated routing calls.";
        return
    end

    if any(indeg > 1) || any(outdeg > 1)
        warnings(end + 1) = "The sketch has branching or merging connections, so the generated script will require manual routing edits.";
        return
    end

    order = strings(1, length(blocks));
    order(1) = sources(1);
    for i = 2:length(blocks)
        prev = char(order(i - 1));
        if ~isKey(edge_map, prev)
            warnings(end + 1) = "The sketch ordering is incomplete, so routing scaffolding was left manual.";
            order = strings(1, 0);
            return
        end
        order(i) = string(edge_map(prev));
    end

    if length(unique(order)) ~= length(blocks)
        warnings(end + 1) = "The sketch includes a cycle or repeated block in the route order, so routing scaffolding was left manual.";
        order = strings(1, 0);
        return
    end

    is_simple_chain = true;
end

function port_num = local_src_port_number(raw_port, fallback)
    if isempty(raw_port)
        port_num = fallback;
    elseif isnumeric(raw_port)
        port_num = max(raw_port(1), 1);
    else
        port_num = fallback;
    end
end

function port_num = local_dst_port_number(raw_port, fallback)
    if isempty(raw_port)
        port_num = fallback;
    elseif isnumeric(raw_port)
        port_num = raw_port(1) + 1;
    else
        port_num = fallback;
    end
end

function port_num = local_normalized_output_port(block_spec, raw_port)
    if ismember(block_spec.class_name, ["SineSource", "ConstSource", "GmClass", "NortonClass", "integIVzClass", "RmClass", "TheveninClass", "HierarchyCellClass"])
        port_num = 1;
    else
        port_num = raw_port;
    end
end

function port_num = local_normalized_input_port(block_spec, raw_port)
    if ismember(block_spec.class_name, ["GmClass", "NortonClass", "integIVzClass", "RmClass", "TheveninClass", "IVSink", "HierarchyCellClass"])
        port_num = 1;
    else
        port_num = raw_port;
    end
end

function block_spec = local_empty_block_spec()
    block_spec = struct( ...
        'name', "", ...
        'var_name', "", ...
        'path', "", ...
        'relative_path', "", ...
        'path_depth', 0, ...
        'reference_block', "", ...
        'block_type', "", ...
        'mask_type', "", ...
        'tag', "", ...
        'class_name', "", ...
        'parent_container_name', "", ...
        'child_names', strings(1, 0), ...
        'interface_input_child_name', "", ...
        'interface_output_child_name', "", ...
        'constructor_args', {{}}, ...
        'seed_parameters', struct(), ...
        'supported', false, ...
        'notes', strings(1, 0));
end

function connection = local_empty_connection()
    connection = struct( ...
        'src', "", ...
        'src_port', 1, ...
        'dst', "", ...
        'dst_port', 1, ...
        'src_path', "", ...
        'dst_path', "");
end
