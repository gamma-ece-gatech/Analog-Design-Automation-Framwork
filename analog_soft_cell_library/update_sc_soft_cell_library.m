function update_sc_soft_cell_library()
% Refresh compact switched-capacitor library blocks used by the current
% event-driven sketch-first experiments.

repo_root = fileparts(fileparts(mfilename('fullpath')));
lib_path = fullfile(repo_root, 'analog_soft_cell_library', 'analog_soft_cells.slx');
load_system(lib_path);

lib_name = "analog_soft_cells";
set_param(lib_name, 'Lock', 'off');

local_rebuild_sample_cap_block(lib_name);
local_rebuild_track_source_link_block(lib_name);
local_rebuild_switched_cap_link_block(lib_name);
local_rebuild_clocked_voltage_gain_block(lib_name);
local_rebuild_sc_lvshift_block(lib_name);
local_rebuild_lvshift1_block(lib_name);
local_rebuild_sc_fb_sum_block(lib_name);
local_rebuild_sc_dac_block(lib_name);
local_rebuild_sc_sar_dac_block(lib_name);
local_rebuild_sar_logic_block(lib_name);
local_rebuild_sc_mdac_block(lib_name);
local_rebuild_ideal_quantizer_block(lib_name);

save_system(lib_name, lib_path, 'OverwriteIfChangedOnDisk', true);
set_param(lib_name, 'Lock', 'on');
fprintf('Updated switched-capacitor blocks in %s\n', lib_path);
end

function local_rebuild_sample_cap_block(lib_name)
block_path = lib_name + "/Sample Cap";
local_replace_with_subsystem(block_path, [1600 320 1800 420]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/u_track'], 'Position', [35 53 65 67]);
add_block('simulink/Sources/In1', [subsys '/phi_track'], 'Position', [35 103 65 117]);
add_block('simulink/Sources/In1', [subsys '/u_share'], 'Position', [35 153 65 167]);
add_block('simulink/Sources/In1', [subsys '/phi_share'], 'Position', [35 203 65 217]);
add_block('simulink/Sources/Constant', [subsys '/IC'], 'Value', '0', 'Position', [40 255 75 285]);
add_block('simulink/User-Defined Functions/MATLAB Function', [subsys '/State Update'], ...
    'Position', [155 82 335 228]);
add_block('simulink/Sinks/Out1', [subsys '/v_cap'], 'Position', [410 143 440 157]);

local_set_matlab_function_script([subsys '/State Update'], [
    "function y = fcn(u_track, phi_track, u_share, phi_share, ic)"
    "persistent state phi_track_prev phi_share_prev initialized"
    ""
    "if isempty(initialized)"
    "    state = ic;"
    "    phi_track_prev = phi_track;"
    "    phi_share_prev = phi_share;"
    "    initialized = true;"
    "end"
    ""
    "if (phi_track_prev > 0.5) && (phi_track <= 0.5)"
    "    state = u_track;"
    "elseif (phi_share_prev > 0.5) && (phi_share <= 0.5)"
    "    state = u_share;"
    "end"
    ""
    "y = state;"
    "phi_track_prev = phi_track;"
    "phi_share_prev = phi_share;"
]);

add_line(subsys, 'u_track/1', 'State Update/1');
add_line(subsys, 'phi_track/1', 'State Update/2');
add_line(subsys, 'u_share/1', 'State Update/3');
add_line(subsys, 'phi_share/1', 'State Update/4');
add_line(subsys, 'IC/1', 'State Update/5');
add_line(subsys, 'State Update/1', 'v_cap/1');
end

function local_rebuild_track_source_link_block(lib_name)
block_path = lib_name + "/Track Source Link";
local_replace_with_subsystem(block_path, [1600 460 1800 560]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/vin'], 'Position', [35 78 65 92]);
add_block('simulink/Sources/In1', [subsys '/v_cap_prev'], 'Position', [35 148 65 162]);
add_block('simulink/Math Operations/Gain', [subsys '/Input Weight'], 'Gain', '1', 'Position', [120 60 175 110]);
add_block('simulink/Math Operations/Gain', [subsys '/State Weight'], 'Gain', '0', 'Position', [120 130 175 180]);
add_block('simulink/Math Operations/Sum', [subsys '/Track Sum'], 'Inputs', '++', 'Position', [245 100 265 140]);
add_block('simulink/Sinks/Out1', [subsys '/v_track'], 'Position', [330 113 360 127]);

add_line(subsys, 'vin/1', 'Input Weight/1');
add_line(subsys, 'v_cap_prev/1', 'State Weight/1');
add_line(subsys, 'Input Weight/1', 'Track Sum/1');
add_line(subsys, 'State Weight/1', 'Track Sum/2');
add_line(subsys, 'Track Sum/1', 'v_track/1');
end

function local_rebuild_switched_cap_link_block(lib_name)
block_path = lib_name + "/Switched Cap Link";
local_replace_with_subsystem(block_path, [1600 600 1810 720]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/v1_in'], 'Position', [30 63 60 77]);
add_block('simulink/Sources/In1', [subsys '/v2_in'], 'Position', [30 163 60 177]);

add_block('simulink/Math Operations/Sum', [subsys '/Vdiff'], 'Inputs', '+-', 'Position', [105 103 125 137]);
add_block('simulink/Math Operations/Gain', [subsys '/Alpha Share'], 'Gain', '0', 'Position', [165 93 225 147]);

add_block('simulink/Math Operations/Gain', [subsys '/Weight 2 on V1'], 'Gain', '0.5', 'Position', [105 33 165 87]);
add_block('simulink/Math Operations/Gain', [subsys '/Weight 1 on V2'], 'Gain', '0.5', 'Position', [105 183 165 237]);
add_block('simulink/Math Operations/Sum', [subsys '/Vavg'], 'Inputs', '++', 'Position', [225 153 245 187]);

add_block('simulink/Math Operations/Gain', [subsys '/Weight 1'], 'Gain', '0.5', 'Position', [285 63 345 117]);
add_block('simulink/Math Operations/Gain', [subsys '/Weight 2'], 'Gain', '0.5', 'Position', [285 203 345 257]);
add_block('simulink/Math Operations/Sum', [subsys '/V1 Next'], 'Inputs', '++', 'Position', [385 93 405 127]);
add_block('simulink/Math Operations/Sum', [subsys '/V2 Next'], 'Inputs', '+-', 'Position', [385 183 405 217]);
add_block('simulink/Sinks/Out1', [subsys '/v1_next'], 'Position', [470 103 500 117]);
add_block('simulink/Sinks/Out1', [subsys '/v2_next'], 'Position', [470 193 500 207]);

add_line(subsys, 'v1_in/1', 'Vdiff/1');
add_line(subsys, 'v2_in/1', 'Vdiff/2');
add_line(subsys, 'Vdiff/1', 'Alpha Share/1');

add_line(subsys, 'v1_in/1', 'Weight 2 on V1/1');
add_line(subsys, 'v2_in/1', 'Weight 1 on V2/1');
add_line(subsys, 'Weight 2 on V1/1', 'Vavg/1');
add_line(subsys, 'Weight 1 on V2/1', 'Vavg/2');

add_line(subsys, 'Alpha Share/1', 'Weight 1/1');
add_line(subsys, 'Alpha Share/1', 'Weight 2/1');
add_line(subsys, 'Vavg/1', 'V1 Next/1');
add_line(subsys, 'Weight 1/1', 'V1 Next/2');
add_line(subsys, 'Vavg/1', 'V2 Next/1');
add_line(subsys, 'Weight 2/1', 'V2 Next/2');
add_line(subsys, 'V1 Next/1', 'v1_next/1');
add_line(subsys, 'V2 Next/1', 'v2_next/1');
end

function local_rebuild_clocked_voltage_gain_block(lib_name)
block_path = lib_name + "/Clocked Voltage Gain";
local_replace_with_subsystem(block_path, [1840 320 2070 450]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/vin'], 'Position', [35 68 65 82]);
add_block('simulink/Sources/In1', [subsys '/clk'], 'Position', [35 138 65 152]);
add_block('simulink/Sources/Constant', [subsys '/Av'], ...
    'Value', '1', 'Position', [45 195 90 225]);
add_block('simulink/Sources/Constant', [subsys '/IC'], ...
    'Value', '0', 'Position', [45 245 90 275]);
add_block('simulink/Sources/Constant', [subsys '/TriggerEdgeCode'], ...
    'Value', '0', 'Position', [45 295 120 325]);

add_block('simulink/User-Defined Functions/MATLAB Function', [subsys '/Clocked Gain Update'], ...
    'Position', [180 88 440 282]);
add_block('simulink/Discrete/Memory', [subsys '/HeldOutput'], ...
    'InitialCondition', '0', 'Position', [485 128 540 172]);
add_block('simulink/Sinks/Out1', [subsys '/vout'], 'Position', [600 143 630 157]);

local_set_matlab_function_script([subsys '/Clocked Gain Update'], [
    "function y_next = fcn(vin, clk, vheld, av, ic, trigger_edge_code)"
    "persistent clk_prev initialized"
    "falling_edge = false;"
    "rising_edge = false;"
    "sample_now = false;"
    ""
    "if isempty(initialized)"
    "    clk_prev = clk;"
    "    initialized = true;"
    "end"
    ""
    "falling_edge = (clk_prev > 0.5) && (clk <= 0.5);"
    "rising_edge = (clk_prev <= 0.5) && (clk > 0.5);"
    "if trigger_edge_code > 0.5"
    "    sample_now = rising_edge;"
    "else"
    "    sample_now = falling_edge;"
    "end"
    ""
    "y_next = vheld;"
    "if sample_now"
    "    y_next = av * vin;"
    "end"
    "clk_prev = clk;"
]);

add_line(subsys, 'vin/1', 'Clocked Gain Update/1');
add_line(subsys, 'clk/1', 'Clocked Gain Update/2');
add_line(subsys, 'HeldOutput/1', 'Clocked Gain Update/3');
add_line(subsys, 'Av/1', 'Clocked Gain Update/4');
add_line(subsys, 'IC/1', 'Clocked Gain Update/5');
add_line(subsys, 'TriggerEdgeCode/1', 'Clocked Gain Update/6');
add_line(subsys, 'Clocked Gain Update/1', 'HeldOutput/1');
add_line(subsys, 'HeldOutput/1', 'vout/1');
end

function local_rebuild_sc_lvshift_block(lib_name)
block_path = lib_name + "/SC LV Shift";
local_replace_with_subsystem(block_path, [1600 740 1810 880]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/VA'], 'Position', [35 48 65 62]);
add_block('simulink/Sources/In1', [subsys '/VA_set'], 'Position', [35 98 65 112]);
add_block('simulink/Sources/In1', [subsys '/VB_set'], 'Position', [35 148 65 162]);
add_block('simulink/Sources/In1', [subsys '/phi1'], 'Position', [35 198 65 212]);
add_block('simulink/Sources/In1', [subsys '/phi2'], 'Position', [35 248 65 262]);
add_block('simulink/Sources/Constant', [subsys '/InitialDelta'], ...
    'Value', '0', 'Position', [45 305 95 335]);

add_block('simulink/User-Defined Functions/MATLAB Function', [subsys '/LV Shift Update'], ...
    'Position', [180 88 455 292]);
add_block('simulink/Sinks/Out1', [subsys '/VB'], 'Position', [525 143 555 157]);
add_block('simulink/Sinks/Out1', [subsys '/stored_delta'], 'Position', [525 223 555 237]);

local_set_matlab_function_script([subsys '/LV Shift Update'], [
    "function [vb, stored_delta_out] = fcn(va, va_set, vb_set, phi1, phi2, initial_delta)"
    "persistent stored_delta output_state phi1_prev initialized"
    ""
    "if isempty(initialized)"
    "    stored_delta = initial_delta;"
    "    output_state = vb_set;"
    "    phi1_prev = phi1;"
    "    initialized = true;"
    "end"
    ""
    "if (phi1_prev > 0.5) && (phi1 <= 0.5)"
    "    stored_delta = vb_set - va_set;"
    "end"
    ""
    "if phi2 > 0.5"
    "    output_state = va + stored_delta;"
    "elseif phi1 > 0.5"
    "    output_state = vb_set;"
    "end"
    ""
    "vb = output_state;"
    "stored_delta_out = stored_delta;"
    "phi1_prev = phi1;"
]);

add_line(subsys, 'VA/1', 'LV Shift Update/1');
add_line(subsys, 'VA_set/1', 'LV Shift Update/2');
add_line(subsys, 'VB_set/1', 'LV Shift Update/3');
add_line(subsys, 'phi1/1', 'LV Shift Update/4');
add_line(subsys, 'phi2/1', 'LV Shift Update/5');
add_line(subsys, 'InitialDelta/1', 'LV Shift Update/6');
add_line(subsys, 'LV Shift Update/1', 'VB/1');
add_line(subsys, 'LV Shift Update/2', 'stored_delta/1');
end

function local_rebuild_lvshift1_block(lib_name)
block_path = lib_name + "/LV Shift 1";
local_replace_with_subsystem(block_path, [1840 740 2070 900]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/VA'], 'Position', [35 38 65 52]);
add_block('simulink/Sources/In1', [subsys '/VA_set'], 'Position', [35 88 65 102]);
add_block('simulink/Sources/In1', [subsys '/VB_set'], 'Position', [35 138 65 152]);
add_block('simulink/Sources/In1', [subsys '/Vcla'], 'Position', [35 188 65 202]);
add_block('simulink/Sources/In1', [subsys '/Vclb'], 'Position', [35 238 65 252]);
add_block('simulink/Sources/In1', [subsys '/phi1_fly'], 'Position', [35 288 65 302]);
add_block('simulink/Sources/In1', [subsys '/phi1_cl'], 'Position', [35 338 65 352]);
add_block('simulink/Sources/In1', [subsys '/phi2'], 'Position', [35 388 65 402]);
add_block('simulink/Sources/Constant', [subsys '/Cfly'], ...
    'Value', '1e-12', 'Position', [45 445 100 475]);
add_block('simulink/Sources/Constant', [subsys '/CL'], ...
    'Value', '1e-12', 'Position', [45 495 100 525]);
add_block('simulink/Sources/Constant', [subsys '/InitialFlyDelta'], ...
    'Value', '0', 'Position', [45 545 120 575]);
add_block('simulink/Sources/Constant', [subsys '/InitialCLDelta'], ...
    'Value', '0', 'Position', [45 595 120 625]);

add_block('simulink/User-Defined Functions/MATLAB Function', [subsys '/LV Shift Share Update'], ...
    'Position', [190 98 510 392]);
add_block('simulink/Sinks/Out1', [subsys '/VB'], 'Position', [585 153 615 167]);
add_block('simulink/Sinks/Out1', [subsys '/fly_delta'], 'Position', [585 223 615 237]);
add_block('simulink/Sinks/Out1', [subsys '/cl_delta'], 'Position', [585 293 615 307]);
add_block('simulink/Sinks/Out1', [subsys '/shared_delta'], 'Position', [585 363 615 377]);

local_set_matlab_function_script([subsys '/LV Shift Share Update'], [
    "function [vb, fly_delta_out, cl_delta_out, shared_delta_out] = fcn(va, va_set, vb_set, vcla, vclb, phi1_fly, phi1_cl, phi2, cfly, cl, initial_fly_delta, initial_cl_delta)"
    "persistent fly_delta cl_delta_pending cl_delta_active shared_delta output_state phi1_fly_prev phi1_cl_prev phi2_prev initialized"
    "total_cap = cfly + cl;"
    ""
    "if isempty(initialized)"
    "    fly_delta = initial_fly_delta;"
    "    cl_delta_pending = initial_cl_delta;"
    "    cl_delta_active = initial_cl_delta;"
    "    if total_cap > 0"
    "        shared_delta = (cfly * fly_delta + cl * cl_delta_active) / total_cap;"
    "    else"
    "        shared_delta = 0;"
    "    end"
    "    output_state = vb_set;"
    "    phi1_fly_prev = phi1_fly;"
    "    phi1_cl_prev = phi1_cl;"
    "    phi2_prev = phi2;"
    "    initialized = true;"
    "end"
    ""
    "if (phi2_prev <= 0.5) && (phi2 > 0.5)"
    "    cl_delta_active = cl_delta_pending;"
    "end"
    ""
    "if (phi1_fly_prev > 0.5) && (phi1_fly <= 0.5)"
    "    fly_delta = vb_set - va_set;"
    "end"
    ""
    "if phi2 > 0.5"
    "    if phi1_cl <= 0.5"
    "        if total_cap > 0"
    "            shared_delta = (cfly * fly_delta + cl * cl_delta_active) / total_cap;"
    "        else"
    "            shared_delta = 0;"
    "        end"
    "        output_state = va + shared_delta;"
    "    end"
    "elseif phi1_fly > 0.5"
    "    output_state = vb_set;"
    "end"
    ""
    "if (phi1_cl_prev > 0.5) && (phi1_cl <= 0.5)"
    "    cl_delta_pending = vclb - vcla;"
    "end"
    ""
    "vb = output_state;"
    "fly_delta_out = fly_delta;"
    "cl_delta_out = cl_delta_active;"
    "shared_delta_out = shared_delta;"
    "phi1_fly_prev = phi1_fly;"
    "phi1_cl_prev = phi1_cl;"
    "phi2_prev = phi2;"
]);

add_line(subsys, 'VA/1', 'LV Shift Share Update/1');
add_line(subsys, 'VA_set/1', 'LV Shift Share Update/2');
add_line(subsys, 'VB_set/1', 'LV Shift Share Update/3');
add_line(subsys, 'Vcla/1', 'LV Shift Share Update/4');
add_line(subsys, 'Vclb/1', 'LV Shift Share Update/5');
add_line(subsys, 'phi1_fly/1', 'LV Shift Share Update/6');
add_line(subsys, 'phi1_cl/1', 'LV Shift Share Update/7');
add_line(subsys, 'phi2/1', 'LV Shift Share Update/8');
add_line(subsys, 'Cfly/1', 'LV Shift Share Update/9');
add_line(subsys, 'CL/1', 'LV Shift Share Update/10');
add_line(subsys, 'InitialFlyDelta/1', 'LV Shift Share Update/11');
add_line(subsys, 'InitialCLDelta/1', 'LV Shift Share Update/12');
add_line(subsys, 'LV Shift Share Update/1', 'VB/1');
add_line(subsys, 'LV Shift Share Update/2', 'fly_delta/1');
add_line(subsys, 'LV Shift Share Update/3', 'cl_delta/1');
add_line(subsys, 'LV Shift Share Update/4', 'shared_delta/1');
end

function local_rebuild_sc_fb_sum_block(lib_name)
block_path = lib_name + "/SC FB Sum";
local_replace_with_subsystem(block_path, [1600 760 1835 900]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/vin'], 'Position', [35 78 65 92]);
add_block('simulink/Sources/In1', [subsys '/phi1'], 'Position', [35 138 65 152]);
add_block('simulink/Sources/In1', [subsys '/phi2'], 'Position', [35 198 65 212]);
add_block('simulink/Sources/Clock', [subsys '/t_now'], 'Position', [35 248 65 272]);

add_block('simulink/Sources/Constant', [subsys '/Cs'], 'Value', '1e-12', 'Position', [45 305 90 335]);
add_block('simulink/Sources/Constant', [subsys '/Cf'], 'Value', '1e-12', 'Position', [45 355 90 385]);
add_block('simulink/Sources/Constant', [subsys '/CL'], 'Value', '0', 'Position', [45 405 90 435]);
add_block('simulink/Sources/Constant', [subsys '/CparIn'], 'Value', '0', 'Position', [45 455 90 485]);
add_block('simulink/Sources/Constant', [subsys '/Vcm'], 'Value', '0', 'Position', [45 505 90 535]);
add_block('simulink/Sources/Constant', [subsys '/A0'], 'Value', 'inf', 'Position', [45 555 90 585]);
add_block('simulink/Sources/Constant', [subsys '/InputSigns'], 'Value', '[1]', 'Position', [45 605 90 635]);
add_block('simulink/Sources/Constant', [subsys '/InputOperationModeCodes'], 'Value', '[0]', 'Position', [45 655 90 685]);
add_block('simulink/Sources/Constant', [subsys '/AlphaPhi2'], 'Value', '0', 'Position', [45 705 90 735]);
add_block('simulink/Sources/Constant', [subsys '/TauPhi2'], 'Value', '0', 'Position', [45 755 90 785]);
add_block('simulink/Sources/Constant', [subsys '/ResetCfEachPhi1'], 'Value', '1', 'Position', [45 805 90 835]);
add_block('simulink/Sources/Constant', [subsys '/SamplingTopologyCode'], 'Value', '0', 'Position', [45 855 90 885]);
add_block('simulink/Sources/Constant', [subsys '/SimulationModeCode'], 'Value', '0', 'Position', [45 905 90 935]);

add_block('simulink/User-Defined Functions/MATLAB Function', [subsys '/FB Update'], ...
    'Position', [180 128 580 492]);
add_block('simulink/Sinks/Out1', [subsys '/vout'], 'Position', [615 273 645 287]);

local_set_matlab_function_script([subsys '/FB Update'], [
    "function y = fcn(vin, phi1, phi2, t_now, cs, cf, cl, cpar_in, vcm, a0, input_signs, input_operation_mode_codes, alpha_phi2, tau_phi2, reset_cf_each_phi1, sampling_topology_code, simulation_mode_code)"
    "persistent vin_s vin_s_prev state phi1_prev phi2_prev initialized phi2_start_t phi2_start_state phi2_target_state"
    "u = 0;"
    "q_input = 0;"
    "effective_input_signs = 0;"
    "y_state = 0;"
    "y_target = 0;"
    "den = cf;"
    "t_rel = 0;"
    "fraction = 0;"
    "vstart = vcm;"
    "target_state = vcm;"
    "delayed_mask = false;"
    "live_mask = false;"
    "extra_delayed_mask = false;"
    "has_live = false;"
    "vin = vin(:)';"
    "cs = cs(:)';"
    "input_signs = input_signs(:)';"
    "input_operation_mode_codes = input_operation_mode_codes(:)';"
    "effective_input_signs = zeros(size(input_signs));"
    ""
    "if isempty(initialized)"
    "    vin_s = zeros(size(vin)) + vcm;"
    "    vin_s_prev = zeros(size(vin)) + vcm;"
    "    state = vcm;"
    "    phi1_prev = phi1;"
    "    phi2_prev = phi2;"
    "    phi2_start_t = t_now;"
    "    phi2_start_state = state;"
    "    phi2_target_state = state;"
    "    initialized = true;"
    "end"
    ""
    "if (numel(vin) ~= numel(cs)) || (numel(input_signs) ~= numel(cs)) || (numel(input_operation_mode_codes) ~= numel(cs))"
    "    y = state;"
    "    return"
    "end"
    "delayed_mask = input_operation_mode_codes <= 0.5;"
    "live_mask = (input_operation_mode_codes > 0.5) & (input_operation_mode_codes <= 1.5);"
    "extra_delayed_mask = input_operation_mode_codes > 1.5;"
    "has_live = any(live_mask);"
    "if sampling_topology_code > 0.5"
    "    effective_input_signs = input_signs;"
    "else"
    "    effective_input_signs = -input_signs;"
    "end"
    "effective_input_signs(live_mask) = -input_signs(live_mask);"
    "if isfinite(a0) && (a0 > 0)"
    "    den = cf + (sum(cs) + cf + cpar_in) / a0;"
    "end"
    ""
    "if (phi1_prev > 0.5) && (phi1 <= 0.5)"
    "    vin_s(delayed_mask) = vin(delayed_mask);"
    "    vin_s_prev(extra_delayed_mask) = vin_s(extra_delayed_mask);"
    "    vin_s(extra_delayed_mask) = vin(extra_delayed_mask);"
    "    vin_s(live_mask) = vcm;"
    "    if reset_cf_each_phi1 > 0.5"
    "        state = vcm;"
    "    end"
    "elseif (phi2_prev <= 0.5) && (phi2 > 0.5) && ~has_live"
    "    phi2_start_t = t_now;"
    "    phi2_start_state = state;"
    "    u = vin_s - vcm;"
    "    u(extra_delayed_mask) = vin_s_prev(extra_delayed_mask) - vcm;"
    "    q_input = sum(effective_input_signs .* cs .* u);"
    "    y_state = state - vcm;"
    "    if reset_cf_each_phi1 > 0.5"
    "        y_target = q_input / den;"
    "    else"
    "        y_target = (cf * y_state + q_input) / den;"
    "    end"
    "    phi2_target_state = vcm + y_target;"
    "    if simulation_mode_code > 0.5"
    "        state = phi2_start_state;"
    "    else"
    "        y_state = y_target + alpha_phi2 * (y_state - y_target);"
    "        state = vcm + y_state;"
    "    end"
    "elseif (phi2_prev <= 0.5) && (phi2 > 0.5)"
    "    phi2_start_t = t_now;"
    "    phi2_start_state = state;"
    "elseif ((phi2 > 0.5) || ((simulation_mode_code > 0.5) && (phi2_prev > 0.5) && (phi2 <= 0.5))) && (has_live || (simulation_mode_code > 0.5))"
    "    if has_live"
    "        u = vin_s;"
    "        u(extra_delayed_mask) = vin_s_prev(extra_delayed_mask);"
    "        u(live_mask) = vin(live_mask);"
    "        u = u - vcm;"
    "        q_input = sum(effective_input_signs .* cs .* u);"
    "        y_state = phi2_start_state - vcm;"
    "        if reset_cf_each_phi1 > 0.5"
    "            y_target = q_input / den;"
    "        else"
    "            y_target = (cf * y_state + q_input) / den;"
    "        end"
    "        target_state = vcm + y_target;"
    "    else"
    "        target_state = phi2_target_state;"
    "    end"
    "    t_rel = max(t_now - phi2_start_t, 0);"
    "    if (tau_phi2 <= 0) || ~isfinite(tau_phi2)"
    "        fraction = double(tau_phi2 <= 0);"
    "    else"
    "        fraction = 1 - exp(-t_rel / tau_phi2);"
    "    end"
    "    fraction = min(max(fraction, 0), 1);"
    "    vstart = phi2_start_state;"
    "    state = vstart + fraction * (target_state - vstart);"
    "end"
    ""
    "y = state;"
    "phi1_prev = phi1;"
    "phi2_prev = phi2;"
]);

add_line(subsys, 'vin/1', 'FB Update/1');
add_line(subsys, 'phi1/1', 'FB Update/2');
add_line(subsys, 'phi2/1', 'FB Update/3');
add_line(subsys, 't_now/1', 'FB Update/4');
add_line(subsys, 'Cs/1', 'FB Update/5');
add_line(subsys, 'Cf/1', 'FB Update/6');
add_line(subsys, 'CL/1', 'FB Update/7');
add_line(subsys, 'CparIn/1', 'FB Update/8');
add_line(subsys, 'Vcm/1', 'FB Update/9');
add_line(subsys, 'A0/1', 'FB Update/10');
add_line(subsys, 'InputSigns/1', 'FB Update/11');
add_line(subsys, 'InputOperationModeCodes/1', 'FB Update/12');
add_line(subsys, 'AlphaPhi2/1', 'FB Update/13');
add_line(subsys, 'TauPhi2/1', 'FB Update/14');
add_line(subsys, 'ResetCfEachPhi1/1', 'FB Update/15');
add_line(subsys, 'SamplingTopologyCode/1', 'FB Update/16');
add_line(subsys, 'SimulationModeCode/1', 'FB Update/17');
add_line(subsys, 'FB Update/1', 'vout/1');
end

function local_rebuild_sc_dac_block(lib_name)
block_path = lib_name + "/SC DAC";
local_replace_with_subsystem(block_path, [1600 940 1825 1080]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/vin'], 'Position', [35 58 65 72]);
add_block('simulink/Sources/In1', [subsys '/code'], 'Position', [35 108 65 122]);
add_block('simulink/Sources/In1', [subsys '/phi_sample'], 'Position', [35 158 65 172]);
add_block('simulink/Sources/In1', [subsys '/phi_convert'], 'Position', [35 208 65 222]);

add_block('simulink/Sources/Constant', [subsys '/BitCaps'], 'Value', '[1]', 'Position', [45 255 90 285]);
add_block('simulink/Sources/Constant', [subsys '/VrefP'], 'Value', '1', 'Position', [45 305 90 335]);
add_block('simulink/Sources/Constant', [subsys '/VrefN'], 'Value', '-1', 'Position', [45 355 90 385]);
add_block('simulink/Sources/Constant', [subsys '/VCM'], 'Value', '0', 'Position', [45 405 90 435]);
add_block('simulink/Sources/Constant', [subsys '/DummyCap'], 'Value', '0', 'Position', [45 455 90 485]);
add_block('simulink/Sources/Constant', [subsys '/ParasiticCap'], 'Value', '0', 'Position', [45 505 90 535]);
add_block('simulink/Sources/Constant', [subsys '/IC'], 'Value', '0', 'Position', [45 555 90 585]);

add_block('simulink/User-Defined Functions/MATLAB Function', [subsys '/DAC Update'], ...
    'Position', [190 128 460 372]);
add_block('simulink/Sinks/Out1', [subsys '/vout'], 'Position', [530 243 560 257]);

local_set_matlab_function_script([subsys '/DAC Update'], [
    "function y = fcn(vin, code, phi_sample, phi_convert, bit_caps, vrefp, vrefn, vcm, dummy_cap, parasitic_cap, ic)"
    "persistent vin_s state phi_s_prev phi_c_prev initialized"
    "nbits = numel(bit_caps);"
    "total_cap = sum(bit_caps) + dummy_cap + parasitic_cap;"
    "switched_charge = 0;"
    ""
    "if isempty(initialized)"
    "    vin_s = ic;"
    "    state = vcm;"
    "    phi_s_prev = phi_sample;"
    "    phi_c_prev = phi_convert;"
    "    initialized = true;"
    "end"
    ""
    "if (phi_s_prev > 0.5) && (phi_sample <= 0.5)"
    "    vin_s = vin;"
    "    state = vcm;"
    "elseif (phi_c_prev > 0.5) && (phi_convert <= 0.5)"
    "    code_uint = uint32(max(round(code), 0));"
    "    switched_charge = dummy_cap * vcm + parasitic_cap * vcm;"
    "    for idx = 1:nbits"
    "        bit_pos = nbits - idx + 1;"
    "        if bitget(code_uint, bit_pos)"
    "            switched_charge = switched_charge + bit_caps(idx) * vrefp;"
    "        else"
    "            switched_charge = switched_charge + bit_caps(idx) * vrefn;"
    "        end"
    "    end"
    "    state = vcm - vin_s + switched_charge / total_cap;"
    "end"
    ""
    "y = state;"
    "phi_s_prev = phi_sample;"
    "phi_c_prev = phi_convert;"
]);

add_line(subsys, 'vin/1', 'DAC Update/1');
add_line(subsys, 'code/1', 'DAC Update/2');
add_line(subsys, 'phi_sample/1', 'DAC Update/3');
add_line(subsys, 'phi_convert/1', 'DAC Update/4');
add_line(subsys, 'BitCaps/1', 'DAC Update/5');
add_line(subsys, 'VrefP/1', 'DAC Update/6');
add_line(subsys, 'VrefN/1', 'DAC Update/7');
add_line(subsys, 'VCM/1', 'DAC Update/8');
add_line(subsys, 'DummyCap/1', 'DAC Update/9');
add_line(subsys, 'ParasiticCap/1', 'DAC Update/10');
add_line(subsys, 'IC/1', 'DAC Update/11');
add_line(subsys, 'DAC Update/1', 'vout/1');
end

function local_rebuild_sc_sar_dac_block(lib_name)
block_path = lib_name + "/SC SAR DAC";
local_replace_with_subsystem(block_path, [1880 940 2105 1080]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/vin'], 'Position', [35 58 65 72]);
add_block('simulink/Sources/In1', [subsys '/bit_states'], 'Position', [35 108 65 122]);
add_block('simulink/Sources/In1', [subsys '/phi_sample'], 'Position', [35 158 65 172]);
add_block('simulink/Sources/In1', [subsys '/phi_convert'], 'Position', [35 208 65 222]);

add_block('simulink/Sources/Constant', [subsys '/BitCaps'], 'Value', '[1]', 'Position', [45 255 90 285]);
add_block('simulink/Sources/Constant', [subsys '/VrefP'], 'Value', '1', 'Position', [45 305 90 335]);
add_block('simulink/Sources/Constant', [subsys '/VrefN'], 'Value', '-1', 'Position', [45 355 90 385]);
add_block('simulink/Sources/Constant', [subsys '/VCM'], 'Value', '0', 'Position', [45 405 90 435]);
add_block('simulink/Sources/Constant', [subsys '/DummyCap'], 'Value', '0', 'Position', [45 455 90 485]);
add_block('simulink/Sources/Constant', [subsys '/ParasiticCap'], 'Value', '0', 'Position', [45 505 90 535]);
add_block('simulink/Sources/Constant', [subsys '/IC'], 'Value', '0', 'Position', [45 555 90 585]);

add_block('simulink/User-Defined Functions/MATLAB Function', [subsys '/SAR DAC Update'], ...
    'Position', [190 128 490 372]);
add_block('simulink/Sinks/Out1', [subsys '/vout'], 'Position', [560 243 590 257]);

local_set_matlab_function_script([subsys '/SAR DAC Update'], [
    "function y = fcn(vin, bit_states, phi_sample, phi_convert, bit_caps, vrefp, vrefn, vcm, dummy_cap, parasitic_cap, ic)"
    "persistent vin_s state phi_s_prev phi_c_prev initialized"
    "nbits = numel(bit_caps);"
    "total_cap = sum(bit_caps) + dummy_cap + parasitic_cap;"
    "delta_v = 0;"
    ""
    "if isempty(initialized)"
    "    vin_s = ic;"
    "    state = ic;"
    "    phi_s_prev = phi_sample;"
    "    phi_c_prev = phi_convert;"
    "    initialized = true;"
    "end"
    ""
    "if (phi_s_prev > 0.5) && (phi_sample <= 0.5)"
    "    vin_s = 2 * vcm - vin;"
    "    state = vin_s;"
    "elseif (phi_convert > 0.5) || ((phi_c_prev > 0.5) && (phi_convert <= 0.5))"
    "    delta_v = 0;"
    "    if numel(bit_states) == nbits"
    "        for idx = 1:nbits"
    "            if isnan(bit_states(idx))"
    "                bottom_voltage = vcm;"
    "            elseif bit_states(idx) > 0.5"
    "                bottom_voltage = vrefp;"
    "            else"
    "                bottom_voltage = vrefn;"
    "            end"
    "            delta_v = delta_v + bit_caps(idx) * (bottom_voltage - vcm);"
    "        end"
    "        state = vin_s + delta_v / total_cap;"
    "    end"
    "end"
    ""
    "y = state;"
    "phi_s_prev = phi_sample;"
    "phi_c_prev = phi_convert;"
]);

add_line(subsys, 'vin/1', 'SAR DAC Update/1');
add_line(subsys, 'bit_states/1', 'SAR DAC Update/2');
add_line(subsys, 'phi_sample/1', 'SAR DAC Update/3');
add_line(subsys, 'phi_convert/1', 'SAR DAC Update/4');
add_line(subsys, 'BitCaps/1', 'SAR DAC Update/5');
add_line(subsys, 'VrefP/1', 'SAR DAC Update/6');
add_line(subsys, 'VrefN/1', 'SAR DAC Update/7');
add_line(subsys, 'VCM/1', 'SAR DAC Update/8');
add_line(subsys, 'DummyCap/1', 'SAR DAC Update/9');
add_line(subsys, 'ParasiticCap/1', 'SAR DAC Update/10');
add_line(subsys, 'IC/1', 'SAR DAC Update/11');
add_line(subsys, 'SAR DAC Update/1', 'vout/1');
end

function local_rebuild_sar_logic_block(lib_name)
block_path = lib_name + "/SAR Logic";
local_replace_with_subsystem(block_path, [2140 940 2390 1110]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/cmp_decision'], 'Position', [35 68 65 82]);
add_block('simulink/Sources/In1', [subsys '/cmp_latch'], 'Position', [35 118 65 132]);
add_block('simulink/Sources/Clock', [subsys '/t_now'], 'Position', [35 168 65 192]);

add_block('simulink/Sources/Constant', [subsys '/BitTemplate'], 'Value', 'zeros(1, 4)', 'Position', [45 205 90 235]);
add_block('simulink/Sources/Constant', [subsys '/PhaseTemplate'], 'Value', 'zeros(1, 9)', 'Position', [45 255 90 285]);
add_block('simulink/Sources/Constant', [subsys '/Fs'], 'Value', '100e6', 'Position', [45 305 90 335]);
add_block('simulink/Sources/Constant', [subsys '/SamplePhaseCount'], 'Value', '2', 'Position', [45 355 90 385]);
add_block('simulink/Sources/Constant', [subsys '/PhaseNonoverlap'], 'Value', '0.1', 'Position', [45 405 90 435]);

add_block('simulink/Discrete/Memory', [subsys '/CmpDecisionRegister'], ...
    'Position', [95 58 150 92]);
add_block('simulink/Discrete/Memory', [subsys '/CmpLatchRegister'], ...
    'Position', [95 108 150 142]);
add_block('simulink/User-Defined Functions/MATLAB Function', [subsys '/SAR Update'], ...
    'Position', [175 118 610 512]);
add_block('simulink/Math Operations/Gain', [subsys '/Custom Phase Decode'], ...
    'Gain', 'zeros(1, 9)', 'Multiplication', 'Matrix(K*u)', ...
    'Position', [625 535 690 575]);

output_names = ["phase_bank", "phi_s", "phi_redistribute", "phi_comp", ...
    "bit_states", "result_bits", "result_code", "busy", "done", "trial_bit"];
for idx = 1:numel(output_names)
    y = 68 + (idx - 1) * 42;
    add_block('simulink/Sinks/Out1', [subsys '/' char(output_names(idx))], ...
        'Position', [685 y 715 y + 14]);
end
add_block('simulink/Sinks/Out1', [subsys '/custom_phases'], 'Position', [735 548 765 562]);

local_set_matlab_function_script([subsys '/SAR Update'], [
    "function [phase_bank, phi_s, phi_redistribute, phi_comp, bit_states, result_bits, result_code, busy, done, trial_bit] = fcn(cmp_decision, cmp_latch, t_now, bit_template, phase_template, Fs, sample_phase_count, phase_nonoverlap)"
    "persistent resolved_bits valid_bits phase_prev active_prev initialized next_trial_state trial_state_prev cmp_latch_prev cmp_registered"
    "B = numel(bit_template);"
    "N = numel(phase_template);"
    "slot_position = mod(t_now * Fs, N);"
    "phase_index = floor(slot_position) + 1;"
    "slot_fraction = slot_position - floor(slot_position);"
    "active = slot_fraction < (1 - phase_nonoverlap);"
    "trial_start = sample_phase_count + 2;"
    "trial_stop = sample_phase_count + B + 1;"
    "phase_bank = zeros(size(phase_template));"
    "bit_states = nan(size(bit_template));"
    "result_bits = nan(size(bit_template));"
    ""
    "if isempty(initialized)"
    "    resolved_bits = zeros(1, B);"
    "    valid_bits = false(1, B);"
    "    next_trial_state = 0;"
    "    trial_state_prev = 0;"
    "    phase_prev = phase_index;"
    "    active_prev = active;"
    "    cmp_latch_prev = cmp_latch;"
    "    cmp_registered = 0;"
    "    initialized = true;"
    "end"
    ""
    "if cmp_latch > 0.5"
    "    cmp_registered = double(cmp_decision > 0.5);"
    "end"
    ""
    "if (phase_index == 1) && (phase_prev ~= 1)"
    "    resolved_bits = zeros(1, B);"
    "    valid_bits = false(1, B);"
    "    next_trial_state = 0;"
    "    trial_state_prev = 0;"
    "end"
    ""
    "if active && (phase_index == sample_phase_count + 1)"
    "    if cmp_registered > 0.5"
    "        next_trial_state = 0;"
    "    else"
    "        next_trial_state = 1;"
    "    end"
    "end"
    ""
    "if active_prev && ~active && (phase_prev >= trial_start) && (phase_prev <= trial_stop)"
    "    trial_position_prev = phase_prev - trial_start + 1;"
    "    resolved_bits(trial_position_prev) = trial_state_prev;"
    "    valid_bits(trial_position_prev) = true;"
    "    if trial_position_prev < B"
    "        if cmp_registered > 0.5"
    "            next_trial_state = 0;"
    "        else"
    "            next_trial_state = 1;"
    "        end"
    "    end"
    "end"
    ""
    "bit_states(valid_bits) = resolved_bits(valid_bits);"
    "result_bits(valid_bits) = resolved_bits(valid_bits);"
    "trial_position = phase_index - trial_start + 1;"
    "if active && (phase_index >= trial_start) && (phase_index <= trial_stop)"
    "    bit_states(trial_position) = next_trial_state;"
    "    trial_state_prev = next_trial_state;"
    "end"
    ""
    "if active"
    "    phase_bank(phase_index) = 1;"
    "end"
    ""
    "phi_s = active && (phase_index <= sample_phase_count);"
    "phi_redistribute = active && (phase_index == sample_phase_count + 1);"
    "phi_comp = active && (phase_index >= trial_start) && (phase_index <= trial_stop);"
    "busy = phase_index <= trial_stop;"
    "done = phase_index > trial_stop;"
    "if phi_comp"
    "    trial_bit = B - trial_position + 1;"
    "else"
    "    trial_bit = 0;"
    "end"
    "result_code = 0;"
    "for idx = 1:B"
    "    if valid_bits(idx)"
    "        result_code = result_code + resolved_bits(idx) * 2^(B - idx);"
    "    end"
    "end"
    ""
    "phase_prev = phase_index;"
    "active_prev = active;"
    "cmp_latch_prev = cmp_latch;"
]);

add_line(subsys, 'cmp_decision/1', 'CmpDecisionRegister/1');
add_line(subsys, 'CmpDecisionRegister/1', 'SAR Update/1');
add_line(subsys, 'cmp_latch/1', 'CmpLatchRegister/1');
add_line(subsys, 'CmpLatchRegister/1', 'SAR Update/2');
add_line(subsys, 't_now/1', 'SAR Update/3');
add_line(subsys, 'BitTemplate/1', 'SAR Update/4');
add_line(subsys, 'PhaseTemplate/1', 'SAR Update/5');
add_line(subsys, 'Fs/1', 'SAR Update/6');
add_line(subsys, 'SamplePhaseCount/1', 'SAR Update/7');
add_line(subsys, 'PhaseNonoverlap/1', 'SAR Update/8');
for idx = 1:numel(output_names)
    add_line(subsys, "SAR Update/" + string(idx), output_names(idx) + "/1");
end
add_line(subsys, 'SAR Update/1', 'Custom Phase Decode/1');
add_line(subsys, 'Custom Phase Decode/1', 'custom_phases/1');
end

function local_rebuild_sc_mdac_block(lib_name)
block_path = lib_name + "/SC MDAC";
local_replace_with_subsystem(block_path, [1600 1120 1870 1285]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/vin'], 'Position', [35 68 65 82]);
add_block('simulink/Sources/In1', [subsys '/code'], 'Position', [35 118 65 132]);
add_block('simulink/Sources/In1', [subsys '/phi1'], 'Position', [35 168 65 182]);
add_block('simulink/Sources/In1', [subsys '/phi2'], 'Position', [35 218 65 232]);
add_block('simulink/Sources/Clock', [subsys '/t_now'], 'Position', [35 268 65 292]);

add_block('simulink/Sources/Constant', [subsys '/SampleCaps'], 'Value', '[1]', 'Position', [45 325 90 355]);
add_block('simulink/Sources/Constant', [subsys '/Cf'], 'Value', '1e-12', 'Position', [45 375 90 405]);
add_block('simulink/Sources/Constant', [subsys '/CL'], 'Value', '0', 'Position', [45 425 90 455]);
add_block('simulink/Sources/Constant', [subsys '/CparIn'], 'Value', '0', 'Position', [45 475 90 505]);
add_block('simulink/Sources/Constant', [subsys '/Vcm'], 'Value', '0', 'Position', [45 525 90 555]);
add_block('simulink/Sources/Constant', [subsys '/A0'], 'Value', 'inf', 'Position', [45 575 90 605]);
add_block('simulink/Sources/Constant', [subsys '/VrefP'], 'Value', '1', 'Position', [45 625 90 655]);
add_block('simulink/Sources/Constant', [subsys '/VrefN'], 'Value', '-1', 'Position', [45 675 90 705]);
add_block('simulink/Sources/Constant', [subsys '/AlphaPhi2'], 'Value', '0', 'Position', [45 725 90 755]);
add_block('simulink/Sources/Constant', [subsys '/TauPhi2'], 'Value', '0', 'Position', [45 775 90 805]);
add_block('simulink/Sources/Constant', [subsys '/ResetCfEachPhi1'], 'Value', '1', 'Position', [45 825 90 855]);
add_block('simulink/Sources/Constant', [subsys '/IC'], 'Value', '0', 'Position', [45 875 90 905]);
add_block('simulink/Sources/Constant', [subsys '/SimulationModeCode'], 'Value', '0', 'Position', [45 925 90 955]);

add_block('simulink/User-Defined Functions/MATLAB Function', [subsys '/MDAC Update'], ...
    'Position', [190 178 610 508]);
add_block('simulink/Sinks/Out1', [subsys '/vout'], 'Position', [680 333 710 347]);

local_set_matlab_function_script([subsys '/MDAC Update'], [
    "function y = fcn(vin, code, phi1, phi2, t_now, sample_caps, cf, cl, cpar_in, vcm, a0, vrefp, vrefn, alpha_phi2, tau_phi2, reset_cf_each_phi1, ic, simulation_mode_code)"
    "persistent vin_s state phi1_prev phi2_prev initialized phi2_start_t phi2_start_state phi2_target_state"
    "sample_caps = sample_caps(:)';"
    "q_sample = 0;"
    "q_dac = 0;"
    "q_residue = 0;"
    "y_state = 0;"
    "y_target = 0;"
    "total_cap = sum(sample_caps);"
    "code_cap_count = numel(sample_caps);"
    "den = cf;"
    "t_rel = 0;"
    "fraction = 0;"
    ""
    "if isempty(initialized)"
    "    vin_s = ic;"
    "    state = vcm;"
    "    phi1_prev = phi1;"
    "    phi2_prev = phi2;"
    "    phi2_start_t = t_now;"
    "    phi2_start_state = state;"
    "    phi2_target_state = state;"
    "    initialized = true;"
    "end"
    ""
    "if total_cap <= 0"
    "    y = state;"
    "    return"
    "end"
    "if numel(sample_caps) >= 2"
    "    cap_tol = eps(max([abs(sample_caps(end)), abs(sample_caps(end - 1)), 1]));"
    "    if abs(sample_caps(end) - sample_caps(end - 1)) <= cap_tol"
    "        code_cap_count = numel(sample_caps) - 1;"
    "    end"
    "end"
    "if isfinite(a0) && (a0 > 0)"
    "    den = cf + (total_cap + cf + cpar_in) / a0;"
    "end"
    ""
    "if (phi1_prev > 0.5) && (phi1 <= 0.5)"
    "    vin_s = vin;"
    "    if reset_cf_each_phi1 > 0.5"
    "        state = vcm;"
    "    end"
    "elseif (phi2_prev <= 0.5) && (phi2 > 0.5)"
    "    phi2_start_t = t_now;"
    "    phi2_start_state = state;"
    "    code_uint = uint32(max(round(code), 0));"
    "    q_sample = total_cap * (vin_s - vcm);"
    "    for idx = 1:code_cap_count"
    "        bit_pos = code_cap_count - idx + 1;"
    "        if bitget(code_uint, bit_pos)"
    "            q_dac = q_dac + sample_caps(idx) * (vrefp - vcm);"
    "        else"
    "            q_dac = q_dac + sample_caps(idx) * (vrefn - vcm);"
    "        end"
    "    end"
    "    q_residue = q_sample - q_dac;"
    "    y_state = state - vcm;"
    "    if reset_cf_each_phi1 > 0.5"
    "        y_target = q_residue / den;"
    "    else"
    "        y_target = (cf * y_state + q_residue) / den;"
    "    end"
    "    phi2_target_state = vcm + y_target;"
    "    if simulation_mode_code > 0.5"
    "        state = phi2_start_state;"
    "    else"
    "        y_state = y_target + alpha_phi2 * (y_state - y_target);"
    "        state = vcm + y_state;"
    "    end"
    "elseif (simulation_mode_code > 0.5) && ((phi2 > 0.5) || ((phi2_prev > 0.5) && (phi2 <= 0.5)))"
    "    t_rel = max(t_now - phi2_start_t, 0);"
    "    if (tau_phi2 <= 0) || ~isfinite(tau_phi2)"
    "        fraction = double(tau_phi2 <= 0);"
    "    else"
    "        fraction = 1 - exp(-t_rel / tau_phi2);"
    "    end"
    "    fraction = min(max(fraction, 0), 1);"
    "    state = phi2_start_state + fraction * (phi2_target_state - phi2_start_state);"
    "end"
    ""
    "y = state;"
    "phi1_prev = phi1;"
    "phi2_prev = phi2;"
]);

add_line(subsys, 'vin/1', 'MDAC Update/1');
add_line(subsys, 'code/1', 'MDAC Update/2');
add_line(subsys, 'phi1/1', 'MDAC Update/3');
add_line(subsys, 'phi2/1', 'MDAC Update/4');
add_line(subsys, 't_now/1', 'MDAC Update/5');
add_line(subsys, 'SampleCaps/1', 'MDAC Update/6');
add_line(subsys, 'Cf/1', 'MDAC Update/7');
add_line(subsys, 'CL/1', 'MDAC Update/8');
add_line(subsys, 'CparIn/1', 'MDAC Update/9');
add_line(subsys, 'Vcm/1', 'MDAC Update/10');
add_line(subsys, 'A0/1', 'MDAC Update/11');
add_line(subsys, 'VrefP/1', 'MDAC Update/12');
add_line(subsys, 'VrefN/1', 'MDAC Update/13');
add_line(subsys, 'AlphaPhi2/1', 'MDAC Update/14');
add_line(subsys, 'TauPhi2/1', 'MDAC Update/15');
add_line(subsys, 'ResetCfEachPhi1/1', 'MDAC Update/16');
add_line(subsys, 'IC/1', 'MDAC Update/17');
add_line(subsys, 'SimulationModeCode/1', 'MDAC Update/18');
add_line(subsys, 'MDAC Update/1', 'vout/1');
end

function local_rebuild_ideal_quantizer_block(lib_name)
block_path = lib_name + "/Ideal Quantizer";
local_replace_with_subsystem(block_path, [1600 1320 1825 1440]);
subsys = char(block_path);

local_delete_default_subsystem_contents(subsys);

add_block('simulink/Sources/In1', [subsys '/vin'], 'Position', [35 78 65 92]);
add_block('simulink/Sources/In1', [subsys '/phi_sample'], 'Position', [35 138 65 152]);
add_block('simulink/Sources/Constant', [subsys '/NBits'], 'Value', '1', 'Position', [45 195 90 225]);
add_block('simulink/Sources/Constant', [subsys '/VrefP'], 'Value', '1', 'Position', [45 245 90 275]);
add_block('simulink/Sources/Constant', [subsys '/VrefN'], 'Value', '-1', 'Position', [45 295 90 325]);
add_block('simulink/Sources/Constant', [subsys '/IC'], 'Value', '0', 'Position', [45 345 90 375]);

add_block('simulink/User-Defined Functions/MATLAB Function', [subsys '/Quantizer Update'], ...
    'Position', [175 118 460 332]);
add_block('simulink/Sinks/Out1', [subsys '/code_out'], 'Position', [530 213 560 227]);

local_set_matlab_function_script([subsys '/Quantizer Update'], [
    "function y = fcn(vin, phi_sample, nbits, vrefp, vrefn, ic)"
    "persistent state phi_prev initialized"
    "nbits = max(round(nbits), 1);"
    "nlevels = 2^nbits;"
    "lsb = (vrefp - vrefn) / nlevels;"
    "code = 0;"
    ""
    "if isempty(initialized)"
    "    state = round(ic);"
    "    phi_prev = phi_sample;"
    "    initialized = true;"
    "end"
    ""
    "if (lsb <= 0) || ~isfinite(lsb)"
    "    y = state;"
    "    return"
    "end"
    ""
    "if (phi_prev > 0.5) && (phi_sample <= 0.5)"
    "    code = floor((vin - vrefn) / lsb);"
    "    code = min(max(code, 0), nlevels - 1);"
    "    state = code;"
    "end"
    ""
    "y = state;"
    "phi_prev = phi_sample;"
]);

add_line(subsys, 'vin/1', 'Quantizer Update/1');
add_line(subsys, 'phi_sample/1', 'Quantizer Update/2');
add_line(subsys, 'NBits/1', 'Quantizer Update/3');
add_line(subsys, 'VrefP/1', 'Quantizer Update/4');
add_line(subsys, 'VrefN/1', 'Quantizer Update/5');
add_line(subsys, 'IC/1', 'Quantizer Update/6');
add_line(subsys, 'Quantizer Update/1', 'code_out/1');
end

function local_replace_with_subsystem(block_path, position)
try
    get_param(char(block_path), 'Handle');
    delete_block(char(block_path));
catch
end

add_block('simulink/Ports & Subsystems/Subsystem', char(block_path), 'Position', position);
set_param(char(block_path), 'LinkStatus', 'none');
end

function local_delete_default_subsystem_contents(subsys)
blocks = find_system(subsys, 'SearchDepth', 1, 'Type', 'Block');
for idx = 2:numel(blocks)
    delete_block(blocks{idx});
end

lines = find_system(subsys, 'FindAll', 'on', 'SearchDepth', 1, 'Type', 'line');
for idx = 1:numel(lines)
    delete_line(lines(idx));
end
end

function local_set_matlab_function_script(block_path, script_lines)
rt = sfroot;
chart = rt.find('-isa', 'Stateflow.EMChart', 'Path', block_path);
if isempty(chart)
    error('Could not find MATLAB Function chart at %s', block_path);
end

chart.Script = strjoin(cellstr(script_lines), newline);
end
