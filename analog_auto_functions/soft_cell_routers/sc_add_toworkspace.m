function block_path = sc_add_toworkspace(model_name, block_name, var_name, position)
    % Add or replace a To Workspace sink for switched-capacitor sketches.

    block_path = model_name + "/" + block_name;

    try
        delete_block(block_path);
    catch
    end

    add_block('simulink/Sinks/To Workspace', block_path);
    set_param(block_path, 'VariableName', var_name);
    set_param(block_path, 'SaveFormat', 'Structure With Time');
    set_param(block_path, 'Position', position);
end
