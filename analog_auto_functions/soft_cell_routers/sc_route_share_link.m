function [memory1_block, memory2_block] = sc_route_share_link(model_name, sample_cap1, sample_cap2, share_link, phase_block, varargin)
    % Route a SwitchedCapLinkClass between two SampleCapClass state holders.
    %
    % This helper ensures both capacitors expose pre-event state through
    % Memory taps and uses those held states to drive the sharing link.

    p = inputParser;
    addParameter(p, 'MemoryBlockName1', sample_cap1.unique_name + "_state_fb");
    addParameter(p, 'MemoryBlockName2', sample_cap2.unique_name + "_state_fb");
    addParameter(p, 'MemoryPosition1', []);
    addParameter(p, 'MemoryPosition2', []);
    parse(p, varargin{:});

    memory1_block = local_ensure_memory(model_name, sample_cap1, string(p.Results.MemoryBlockName1), p.Results.MemoryPosition1);
    memory2_block = local_ensure_memory(model_name, sample_cap2, string(p.Results.MemoryBlockName2), p.Results.MemoryPosition2);

    local_safe_add_line(model_name, sample_cap1.unique_name + "/1", local_local_name(memory1_block) + "/1");
    local_safe_add_line(model_name, sample_cap2.unique_name + "/1", local_local_name(memory2_block) + "/1");
    local_safe_add_line(model_name, local_local_name(memory1_block) + "/1", share_link.unique_name + "/1");
    local_safe_add_line(model_name, local_local_name(memory2_block) + "/1", share_link.unique_name + "/2");

    local_safe_add_line(model_name, share_link.unique_name + "/1", sample_cap1.unique_name + "/3");
    local_safe_add_line(model_name, share_link.unique_name + "/2", sample_cap2.unique_name + "/3");
    local_safe_add_line(model_name, local_port_ref(phase_block, 1), sample_cap1.unique_name + "/4");
    local_safe_add_line(model_name, local_port_ref(phase_block, 1), sample_cap2.unique_name + "/4");
end

function memory_block = local_ensure_memory(model_name, sample_cap, block_name, position_override)
    memory_block = local_full_block_path(model_name, block_name);

    if isempty(position_override)
        cap_pos = get_param(sample_cap.get_block_path(), 'Position');
        mem_pos = [cap_pos(1) + cap_pos(3), cap_pos(2) + 20, cap_pos(1) + cap_pos(3) + 40, cap_pos(2) + 54];
    else
        mem_pos = position_override;
    end

    if ~local_block_exists(memory_block)
        add_block('simulink/Discrete/Memory', memory_block);
        set_param(memory_block, 'Position', mem_pos);
    end
end

function tf = local_block_exists(block_path)
    try
        get_param(block_path, 'Handle');
        tf = true;
    catch
        tf = false;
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
