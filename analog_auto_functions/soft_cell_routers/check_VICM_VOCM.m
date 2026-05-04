function tf_array = check_VICM_VOCM(cell_array, check_RCs_too)
    % Subroutine of connect_route and connect_route_with_openloop that
    % checks the validity of VICM/VOCM matching and headroom specifications
    % being met at every appropriate port.

    % Inputs:
    %   cell_array [cell array]: array containing all SoftCellClass
    %       objects in the system
    %   check_RCs_too [bool]: if asserted, also check that Rin/Rout and
    %       Cin/Cout match for every port
    
    % Outputs:
    %   tf_array: cell array of each SoftCellClass object in cell_array's 
    %       tf objects (for connect)

    % define margin of matching error
    error_marg = 1e-3;

    cell_num = length(cell_array);
    tf_array = cell(1, cell_num);
    for i = 1:cell_num
        % loop through all soft cells
        curr_cell = cell_array{i};
        tf_array{i} = curr_cell.tf;
        
        % check to make sure common-mode levels are set
        if isprop(curr_cell, "VICM") && ~matches(curr_cell.input_type, "digital")
            VICM_count = length(curr_cell.VICM);
            for v = 1:1:VICM_count
                % find source cell 
                src = curr_cell.src_blocks{v};
                src_cell = src.block{1};
                src_VICM = src_cell.VOCM(src.port(1));

                if ~isnan(src_VICM)
                    if isnan(curr_cell.VICM(v))
                        % try and match curr_cell with adjacent cell
                        curr_cell.set_VICM(src_VICM, v);
                    elseif (abs(curr_cell.VICM(v) - src_VICM) > error_marg)
                        % every port has one source; make sure source's VOCM and this
                        % VICM are matching
                        error('ERROR: %s''s VICM at input port %d does not match its source cell %s''s VOCM. Terminating routing.\n', curr_cell.unique_name, v, src_cell.unique_name);
                    end
                end
            end
        end

        if isprop(curr_cell, "VOCM") && ~matches(curr_cell.output_type, "digital")
            VOCM_count = length(curr_cell.VOCM);
            for w = 1:1:VOCM_count
                if isnan(curr_cell.VOCM(w))
                    % try and match curr_cell with any adjacent cell
                    dest = curr_cell.dst_blocks{w};
                    for j = 1:1:length(dest.block)
                        dest_cell = dest.block{j};
                        new_VOCM = dest_cell.VICM(dest.port(j));
    
                        if ~isnan(new_VOCM)
                            curr_cell.set_VOCM(new_VOCM, w);
                            break
                        end
                    end
                end
    
                % check to make sure VOCM doesn't exceed headroom limits
                if (curr_cell.VOCM(w) > curr_cell.VOH)
                    error('ERROR: %s''s VOCM at output port %d exceeds its maximum output swing! Terminating routing.\n', curr_cell.unique_name, w);
                elseif (curr_cell.VOCM(w) < curr_cell.VOL)
                    error('ERROR: %s''s VOCM at output port %d is below its minimum output swing! Terminating routing.\n', curr_cell.unique_name, w);
                elseif isnan(curr_cell.VOCM(w))
                    warning('SoftCells:general', "WARNING: %s's VOCM at port %d is NaN.", curr_cell.unique_name, w);
                end
            end
        end

        if check_RCs_too
            % check that Rin/Rout and Cin/Cout match at each port
            if isprop(curr_cell, "src_blocks")
                in_count = length(curr_cell.src_blocks);
                for v = 1:1:in_count
                    % find source cell 
                    src = curr_cell.src_blocks{v};
                    src_cell = src.block{1};
                    src_port = src.port(1);
                    src_Rout = src_cell.Rout(src_port);
                    src_Cout = src_cell.Cout;
                    dst_Rin = curr_cell.Rin(v);
    
                    if (abs(dst_Rin - src_Rout) > error_marg)
                        warning('SoftCells:general', ...
                            "WARNING: Port impedance mismatch. %s's Rin%d = %sOhms does not match %'s Rout%d = %sOhms!", ...
                            curr_cell.unique_name, v, num2spectre(dst_Rin), src_cell.unique_name, src_port, num2spectre(src_Rout));  
                    end
                end
            end
    
            if isprop(curr_cell, "dst_blocks") 
                out_count = length(curr_cell.dst_blocks);
                for w = 1:1:out_count
                    % find dst block
                    dst = curr_cell.dst_blocks{w};
                    for v = 1:1:length(dst)
                        dst_cell = dst.block{v};
                        dst_port = dst.port(v);
                        dst_Rin = dst_cell.Rin(dst_port);
                        dst_Cin = dst_cell.Cin(dst_port);
                        src_Rout = curr_cell.Rout(w);
                        src_Cout = curr_cell.Cout(w);
        
                        % match resistances
                        if (abs(dst_Rin - src_Rout) > error_marg)
                            warning('SoftCells:general', ...
                                "WARNING: Port impedance mismatch. %s's Rin%d = %sOhms does not match %'s Rout%d = %sOhms!", ...
                                dst_cell.unique_name, dst_port, num2spectre(dst_Rin), curr_cell.unique_name, w, num2spectre(src_Rout));  
                        end

                        % match capacitances
                        if (abs(dst_Cin - src_Cout) > error_marg/1e-12) % adjust margin for capacitance values
                            warning('SoftCells:general', ...
                                "WARNING: Port impedance mismatch. %s's Cin%d = %sF does not match %'s Cout%d = %sF!", ...
                                dst_cell.unique_name, dst_port, num2spectre(dst_Cin), curr_cell.unique_name, w, num2spectre(src_Cout));  
                        end
                    end
                end
            end
        end
    end   
end