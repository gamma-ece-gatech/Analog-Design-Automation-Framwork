function route_plan = generate_route_plan_from_spec(spec)
%GENERATE_ROUTE_PLAN_FROM_SPEC Build static routing plan data from a sketch spec.
%   ROUTE_PLAN = GENERATE_ROUTE_PLAN_FROM_SPEC(SPEC) partitions imported
%   connections into internal and external routing groups, preserves
%   hierarchy membership/interface actions, and emits reusable
%   series_route(...) lines for script generation.

    route_plan = struct();
    route_plan.hierarchy_membership_lines = strings(0, 1);
    route_plan.hierarchy_interface_lines = strings(0, 1);
    route_plan.route_lines = strings(0, 1);

    hierarchy_blocks = spec.blocks(string({spec.blocks.class_name}) == "HierarchyCellClass" & [spec.blocks.supported]);
    for i = 1:length(hierarchy_blocks)
        h = hierarchy_blocks(i);
        if ~isempty(h.child_names)
            child_vars = strings(1, length(h.child_names));
            for k = 1:length(h.child_names)
                child_idx = find(string({spec.blocks.name}) == h.child_names(k), 1);
                if ~isempty(child_idx)
                    child_vars(k) = spec.blocks(child_idx).var_name;
                end
            end
            child_vars = child_vars(strlength(child_vars) > 0);
            if ~isempty(child_vars)
                route_plan.hierarchy_membership_lines(end + 1) = h.var_name + ".register_children({" + strjoin(child_vars, ", ") + "});"; %#ok<AGROW>
            end
        end

        if strlength(h.interface_input_child_name) > 0 && strlength(h.interface_output_child_name) > 0
            in_idx = find(string({spec.blocks.name}) == h.interface_input_child_name, 1);
            out_idx = find(string({spec.blocks.name}) == h.interface_output_child_name, 1);
            if ~isempty(in_idx) && ~isempty(out_idx)
                route_plan.hierarchy_interface_lines(end + 1) = h.var_name + ...
                    ".configure_siso_interface(" + spec.blocks(in_idx).var_name + ", 1, " + ...
                    spec.blocks(out_idx).var_name + ", 1);"; %#ok<AGROW>
            end
        end
    end

    [internal_connections, external_connections] = local_partition_connections(spec);
    route_plan.internal_connections = internal_connections;
    route_plan.external_connections = external_connections;

    for i = 1:length(internal_connections)
        route_plan.route_lines(end + 1) = local_series_route_line(spec, internal_connections(i)); %#ok<AGROW>
    end
    for i = 1:length(external_connections)
        route_plan.route_lines(end + 1) = local_series_route_line(spec, external_connections(i)); %#ok<AGROW>
    end
end

function [internal_connections, external_connections] = local_partition_connections(spec)
    if isempty(spec.connections)
        internal_connections = struct('src', {}, 'src_port', {}, 'dst', {}, 'dst_port', {}, 'src_path', {}, 'dst_path', {});
        external_connections = internal_connections;
        return
    end
    internal_connections = repmat(spec.connections(1), 1, 0);
    external_connections = repmat(spec.connections(1), 1, 0);

    node_order = local_node_order(spec);
    for i = 1:length(spec.connections)
        conn = spec.connections(i);
        src_idx = find(string({spec.blocks.name}) == conn.src, 1);
        dst_idx = find(string({spec.blocks.name}) == conn.dst, 1);
        if isempty(src_idx) || isempty(dst_idx)
            external_connections(end + 1) = conn; %#ok<AGROW>
            continue
        end

        src_block = spec.blocks(src_idx);
        dst_block = spec.blocks(dst_idx);
        same_parent = strlength(src_block.parent_container_name) > 0 && ...
            src_block.parent_container_name == dst_block.parent_container_name;

        if same_parent
            internal_connections(end + 1) = conn; %#ok<AGROW>
        else
            external_connections(end + 1) = conn; %#ok<AGROW>
        end
    end

    internal_connections = local_sort_connections(internal_connections, node_order);
    external_connections = local_sort_connections(external_connections, node_order);
end

function sorted_connections = local_sort_connections(connections, node_order)
    if isempty(connections)
        sorted_connections = connections;
        return
    end
    scores = zeros(1, length(connections));
    for i = 1:length(connections)
        src_idx = find(node_order == string(connections(i).src), 1);
        dst_idx = find(node_order == string(connections(i).dst), 1);
        if isempty(src_idx)
            src_idx = inf;
        end
        if isempty(dst_idx)
            dst_idx = inf;
        end
        scores(i) = src_idx * 1000 + dst_idx;
    end
    [~, sort_idx] = sort(scores);
    sorted_connections = connections(sort_idx);
end

function node_order = local_node_order(spec)
    names = string({spec.blocks.name});
    if isempty(names)
        node_order = strings(1, 0);
        return
    end

    indeg = zeros(size(names));
    adj = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for i = 1:length(names)
        adj(char(names(i))) = strings(1, 0);
    end

    for i = 1:length(spec.connections)
        src = spec.connections(i).src;
        dst = spec.connections(i).dst;
        src_idx = find(names == src, 1);
        dst_idx = find(names == dst, 1);
        if isempty(src_idx) || isempty(dst_idx)
            continue
        end
        indeg(dst_idx) = indeg(dst_idx) + 1;
        neighbors = adj(char(src));
        neighbors(end + 1) = dst; %#ok<AGROW>
        adj(char(src)) = neighbors;
    end

    queue = names(indeg == 0);
    node_order = strings(1, 0);
    local_indeg = indeg;
    while ~isempty(queue)
        current = queue(1);
        queue(1) = [];
        node_order(end + 1) = current; %#ok<AGROW>
        neighbors = adj(char(current));
        for i = 1:length(neighbors)
            idx = find(names == neighbors(i), 1);
            local_indeg(idx) = local_indeg(idx) - 1;
            if local_indeg(idx) == 0
                queue(end + 1) = neighbors(i); %#ok<AGROW>
            end
        end
    end

    if length(node_order) < length(names)
        missing = names(~ismember(names, node_order));
        node_order = [node_order, missing];
    end
end

function line = local_series_route_line(spec, conn)
    src_idx = find(string({spec.blocks.name}) == conn.src, 1);
    dst_idx = find(string({spec.blocks.name}) == conn.dst, 1);
    src_block = spec.blocks(src_idx);
    dst_block = spec.blocks(dst_idx);

    if strlength(src_block.parent_container_name) > 0 && src_block.parent_container_name == dst_block.parent_container_name
        path_expr = src_block.parent_container_name + ".get_child_path()";
    else
        path_expr = "mymodel";
    end

    line = "series_route(" + src_block.var_name + ", " + num2str(conn.src_port) + ", " + ...
        dst_block.var_name + ", " + num2str(conn.dst_port) + ", " + path_expr + ");";
end
