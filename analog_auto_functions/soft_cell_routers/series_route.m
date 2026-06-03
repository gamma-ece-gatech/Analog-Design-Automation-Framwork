function series_route(in, in_num, out, out_num, path)
    % This function will route two soft cells in series and handles both
    % the tf model routing and the Simulink block routing.
    % The function connect() must be called after all calls of
    % series_route() to finish routing the tf models.

    % We also load both sides of the connection with the port impedances.

    % Inputs:
    %   in: SoftCellClass obj feeding the input
    %   in_num [int]: relevant output number/port number of the input
    %   out: SoftCellClass obj receiving the output
    %   out_num [int]: relevant input number/port number of the output
    %   path [str]: Simulink destination path

    % Outputs: None. Modifies both "in" and "out" input arguments.

    % check that input and output are the same signal type
    if ~matches(in.output_type, out.input_type)
        error("ERROR: %s cannot feed %s due to signal type mismatch!\nProgram aborting!\n", in.unique_name, out.unique_name);
    end

    % giving tf nets the same name lets connect() route them in series
    out.tf.InputName{out_num} = in.tf.OutputName{in_num};

    % connect Simulink blocks
    add_line(path, in.unique_name + "/" + num2str(in_num), out.unique_name + "/" + num2str(out_num));

    downstream_queries_upstream = false;
    if isprop(out, "queries_upstream_output_impedance")
        downstream_queries_upstream = out.queries_upstream_output_impedance;
    end

    % load cells with the resistances
    out_Rin = out.get_Rin(out_num); 
    in_Rout = in.get_export_Rout(in_num);
    if ~downstream_queries_upstream
        in.load_Rout(out_Rin, in_num);
    end
    out.load_Rin(in_Rout, out_num);

    % load cells with capacitances
    in_Cout = in.get_export_Cout(in_num); 
    out_Cin = out.get_Cin(out_num);
    if ~downstream_queries_upstream
        in.load_Cout(out_Cin, in_num);
    end
    out.load_Cin(in_Cout, out_num);
    local_apply_sc_downstream_sampling_load(in, in_num, out, out_num);

    if contains(class(out), 'integIV') || contains(class(out), 'integCo')
        % SPECIAL CASE --> POLES ARE DUE TO "INTEGRATORS"
        % integrator cell already models Cout loading

        % remove extraneous output pole from in if it already exists
        in.unload_Cout(in_num);
    end

    % make sure the node impedance is updated for all cells sourced by in
    % unless in is a source cell
    if ~contains(class(in), 'Source')
        dest = in.dst_blocks{in_num};
        if ~isempty(dest)
            dest_num = length(dest.block);
            for g = 1:1:dest_num % immediently exit if dst_blocks is empty
                dest_cell = dest.block{g};
                dest_cell.load_Rin(out_Rin, dest.port(g));
                dest_cell.load_Cin(out_Cin, dest.port(g));
            end
        end
    end

    if ~matches(in.output_type, "digital") % skip for digital signals; always NaN
        % match common-mode voltages
        in_level = in.VOCM(in_num);
        out_level = out.VICM(out_num);
        if (in_level ~= out_level) && ~(isnan(in_level) && isnan(out_level))
            if isnan(in_level)
                % input VOCM undefined; set it to output VICM
                in.set_VOCM(out_level, in_num);
            elseif isnan(out_level)
                % output VICM undefined; set it to input VOCM
                out.set_VICM(in_level, out_num);
            end
            % if they are both unset, do nothing
        end
    end

    % add out to the dst_blocks of in
    in.dst_blocks{in_num}.block = [in.dst_blocks{in_num}.block, {out}];
    in.dst_blocks{in_num}.port = [in.dst_blocks{in_num}.port, out_num];
   
    % add in to the src_blocks of out
    out.src_blocks{out_num}.block = [out.src_blocks{out_num}.block, {in}];
    out.src_blocks{out_num}.port = [out.src_blocks{out_num}.port, in_num];

    % mirror external hierarchy-boundary connectivity onto the child soft
    % cells that define the hierarchy interface
    if isa(out, "HierarchyCellClass")
        out.mirror_external_input(in, in_num);
    end
    if isa(in, "HierarchyCellClass")
        in.mirror_external_output(out, out_num);
    end
end

function local_apply_sc_downstream_sampling_load(in, in_num, out, out_num)
    if ~ismethod(in, "set_downstream_sampling_load_contribution")
        return
    end

    load_contribution = local_get_sc_sampling_load_contribution(out);
    if ~(isfinite(load_contribution) && (load_contribution >= 0))
        return
    end

    load_key = local_get_sc_sampling_load_key(in, in_num, out, out_num);
    in.set_downstream_sampling_load_contribution(load_key, load_contribution);
end

function load_contribution = local_get_sc_sampling_load_contribution(out)
    load_contribution = 0;

    if isa(out, "SCFBSumClass")
        load_contribution = sum(out.Cs);
        return
    end

    if isa(out, "SCMdacClass")
        load_contribution = sum(out.sample_caps);
    end
end

function load_key = local_get_sc_sampling_load_key(in, in_num, out, out_num)
    load_key = string(in.unique_name) + ":" + num2str(in_num) + "->" + string(out.unique_name) + ":" + num2str(out_num);
end
