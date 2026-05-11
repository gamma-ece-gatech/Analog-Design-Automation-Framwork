function include_lines = project_config_model_include(cfg, PDK, simulator)
    % Return configured model-include lines for a PDK/simulator pair.

    include_lines = strings(0, 1);
    if ~isfield(cfg, "model_includes") || isempty(cfg.model_includes)
        return
    end

    simulator = lower(string(simulator));
    for k = 1:1:numel(cfg.model_includes)
        entry = cfg.model_includes(k);
        if matches(string(entry.pdk), string(PDK)) && matches(lower(string(entry.simulator)), simulator)
            include_lines = string(entry.lines);
            return
        end
    end
end
