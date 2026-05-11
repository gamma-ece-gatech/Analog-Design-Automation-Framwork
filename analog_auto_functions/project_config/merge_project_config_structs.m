function out = merge_project_config_structs(base, override)
    % Recursively merge override fields onto the base config struct.

    out = base;
    if ~isstruct(override)
        return
    end

    names = fieldnames(override);
    for k = 1:1:numel(names)
        name = names{k};
        value = override.(name);
        if isfield(out, name) && isstruct(out.(name)) && isstruct(value)
            out.(name) = merge_project_config_structs(out.(name), value);
        else
            out.(name) = value;
        end
    end
end
