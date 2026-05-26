function memory_block = sc_route_track_link(model_name, source_block, source_port, track_link, sample_cap, phase_block, varargin)
    % Route a TrackSourceLinkClass into a SampleCapClass with pre-event state memory.
    %
    % Required:
    %   model_name   [string]
    %   source_block [string]  block name or full path inside model
    %   source_port  [int]
    %   track_link   TrackSourceLinkClass
    %   sample_cap   SampleCapClass
    %   phase_block  [string]  gate block name or full path inside model
    %
    % Name-value options:
    %   MemoryBlockName   default: sample_cap.unique_name + "_state_fb"
    %   MemoryPosition    default: inferred from sample-cap position
    %   ShareInputBlock   optional block name to drive sample_cap port 3
    %   SharePhaseBlock   optional block name to drive sample_cap port 4

    p = inputParser;
    addParameter(p, 'MemoryBlockName', sample_cap.unique_name + "_state_fb");
    addParameter(p, 'MemoryPosition', []);
    addParameter(p, 'ShareInputBlock', "");
    addParameter(p, 'SharePhaseBlock', "");
    parse(p, varargin{:});

    memory_name = string(p.Results.MemoryBlockName);
    memory_block = local_full_block_path(model_name, memory_name);

    if isempty(p.Results.MemoryPosition)
        cap_pos = get_param(sample_cap.get_block_path(), 'Position');
        mem_pos = [cap_pos(1) - 70, cap_pos(2) + 20, cap_pos(1) - 30, cap_pos(2) + 54];
    else
        mem_pos = p.Results.MemoryPosition;
    end

    local_replace_block(memory_block, 'simulink/Discrete/Memory', mem_pos);

    local_safe_add_line(model_name, local_port_ref(source_block, source_port), track_link.unique_name + "/1");
    local_safe_add_line(model_name, sample_cap.unique_name + "/1", local_local_name(memory_block) + "/1");
    local_safe_add_line(model_name, local_local_name(memory_block) + "/1", track_link.unique_name + "/2");

    local_safe_add_line(model_name, track_link.unique_name + "/1", sample_cap.unique_name + "/1");
    local_safe_add_line(model_name, local_port_ref(phase_block, 1), sample_cap.unique_name + "/2");

    if strlength(string(p.Results.ShareInputBlock)) > 0
        local_safe_add_line(model_name, local_port_ref(p.Results.ShareInputBlock, 1), sample_cap.unique_name + "/3");
    end
    if strlength(string(p.Results.SharePhaseBlock)) > 0
        local_safe_add_line(model_name, local_port_ref(p.Results.SharePhaseBlock, 1), sample_cap.unique_name + "/4");
    end
end

function full_path = local_full_block_path(model_name, block_name)
    if contains(block_name, "/")
        full_path = string(block_name);
    else
        full_path = model_name + "/" + string(block_name);
    end
end

function local_name = local_local_name(block_path)
    parts = split(string(block_path), "/");
    local_name = parts(end);
end

function port_ref = local_port_ref(block_name, port_num)
    if contains(block_name, "/")
        parts = split(string(block_name), "/");
        port_ref = parts(end) + "/" + num2str(port_num);
    else
        port_ref = string(block_name) + "/" + num2str(port_num);
    end
end

function local_replace_block(block_path, lib_source, position)
    try
        delete_block(block_path);
    catch
    end

    add_block(lib_source, block_path);
    set_param(block_path, 'Position', position);
end

function local_safe_add_line(model_name, src, dst)
    try
        add_line(model_name, src, dst, 'autorouting', 'on');
    catch ME
        if ~(contains(ME.message, 'already exists') || ...
             contains(ME.message, 'destination port already has a line connection'))
            rethrow(ME);
        end
    end
end
