function y = switched_cap_link_step(v1_in, v2_in, gate, alpha_share, weight1, weight2)
    % Helper used by the compact Switched Cap Link Simulink block.
    % Returns [v1_out; v2_out] and keeps internal state across timesteps.

    persistent v1_state v2_state gate_prev

    if isempty(gate_prev)
        v1_state = v1_in;
        v2_state = v2_in;
        gate_prev = 0;
    end

    if (gate > 0.5) && (gate_prev <= 0.5)
        vavg = weight2 * v1_in + weight1 * v2_in;
        vdiff = (v1_in - v2_in) * alpha_share;
        v1_state = vavg + weight1 * vdiff;
        v2_state = vavg - weight2 * vdiff;
    end

    y = [v1_state; v2_state];
    gate_prev = gate;
end
