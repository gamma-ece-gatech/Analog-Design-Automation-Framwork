function connect_plan = generate_connect_plan_from_spec(spec)
%GENERATE_CONNECT_PLAN_FROM_SPEC Build static connect_route plan data.
%   CONNECT_PLAN = GENERATE_CONNECT_PLAN_FROM_SPEC(SPEC) chooses the active
%   soft-cell chain used for AC transfer-function assembly and emits the
%   corresponding connect_route(...) scaffold lines.

    connect_plan = struct();
    connect_plan.active_block_names = strings(1, 0);
    connect_plan.cell_array_names = strings(1, 0);
    connect_plan.lines = strings(0, 1);

    active_specs = local_connect_route_blocks(spec);
    if isempty(active_specs)
        connect_plan.lines(end + 1) = "% TODO: choose the connect_route(...) view that matches the intended measured path."; %#ok<AGROW>
        return
    end

    ordered_names = local_active_node_order(spec, string({active_specs.name}));
    ordered_vars = strings(1, 0);
    for i = 1:length(ordered_names)
        idx = find(string({spec.blocks.name}) == ordered_names(i), 1);
        if ~isempty(idx)
            ordered_vars(end + 1) = spec.blocks(idx).var_name; %#ok<AGROW>
        end
    end

    if isempty(ordered_vars)
        connect_plan.lines(end + 1) = "% TODO: choose the connect_route(...) view that matches the intended measured path."; %#ok<AGROW>
        return
    end

    connect_plan.active_block_names = ordered_names;
    connect_plan.cell_array_names = ordered_vars;
    input_var = ordered_vars(1);
    output_var = ordered_vars(end);
    connect_plan.lines(end + 1) = "cell_array = {" + strjoin(ordered_vars, ", ") + "};"; %#ok<AGROW>
    connect_plan.lines(end + 1) = "H = connect_route(cell_array, " + input_var + ", 1, " + output_var + ", 1);"; %#ok<AGROW>
end

function active_specs = local_connect_route_blocks(spec)
    class_names = string({spec.blocks.class_name});
    keep = ~ismember(class_names, ["SineSource", "ConstSource", "IVSink", "HierarchyCellClass"]);
    active_specs = spec.blocks(keep);
end

function ordered_names = local_active_node_order(spec, active_names)
    ordered_names = strings(1, 0);
    if isempty(active_names)
        return
    end

    node_order = local_node_order(spec);
    for i = 1:length(node_order)
        if ismember(node_order(i), active_names)
            ordered_names(end + 1) = node_order(i); %#ok<AGROW>
        end
    end

    if isempty(ordered_names)
        ordered_names = active_names;
    end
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
