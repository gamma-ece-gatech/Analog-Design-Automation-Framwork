function block_path = sc_add_phase_pulse(model_name, block_name, clock_phase, position)
    % Add or replace a phase pulse source for switched-capacitor sketches.

    block_path = model_name + "/" + block_name;
    Ts_local = clock_phase.get_period();
    duty_local = 100 * clock_phase.get_track_time() / Ts_local;
    phase_delay_local = clock_phase.phase_offset * Ts_local;

    local_replace_block(block_path, 'simulink/Sources/Pulse Generator', position);
    set_param(block_path, 'PulseType', 'Time based');
    set_param(block_path, 'Amplitude', '1');
    set_param(block_path, 'Period', num2str(Ts_local));
    set_param(block_path, 'PulseWidth', num2str(duty_local));
    set_param(block_path, 'PhaseDelay', num2str(phase_delay_local));
end

function local_replace_block(block_path, lib_source, position)
    try
        delete_block(block_path);
    catch
    end

    add_block(lib_source, block_path);
    set_param(block_path, 'Position', position);
end
