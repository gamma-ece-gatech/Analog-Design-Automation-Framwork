function [ocn, new_netlist, data_out_mag, data_out_phase] = ocn_plot_loopgain_mag_phase(break_block, break_block_num, netlist, path)
    % This function prepares a complete netlist to simulate the loop gain
    % of a system in feedback. An stb analysis is prepared for the top-level netlist. 

    % NOTE: We require the sumblk subcircuit to contain the cmdm probe.
    % This can only happen currently if the sumblk subcircuit is a
    % SumFBClass. Thus, the loop will be broken at the output of the
    % summation block. 

    % Inputs:
    %   break_block: SoftCellClass obj at whose output we break the loop
    %   break_block_num [int]: relevant output port number of break block
    %   netlist [str]: path of the netlist file to add spectre simulation to
    %   path [str]: netlist path

    % Outputs:
    %   ocn [str]: full file path of the resulting OCEAN script
    %   new_netlist [str]: a copy of netlist with additional spectre simulation
    %       code appended
    %       ** If we are modifying an existing simulation netlist, return that
    %       netlist name instead.
    %   data_out_mag [str]: path to file in which OCEAN will print magnitude data
    %   data_out_phase [str]: path to file in which OCEAN will print phase data


    %% modifying netlist    
    % search the netlist directory to see if we already have a netlist that
    % runs gain simulations

    % run all stb simulations in their own netlist
    % create new netlist
    new_netlist_name = "sim_stb_" + break_block.unique_name;
    new_netlist = fullfile(path, new_netlist_name + ".scs");
    fid_new = fopen(new_netlist, 'wt+');
    fid_old = fopen(netlist, 'r');

    % rename loop_net to new_net for all instances of loop_net that are
    % not directly connected to loop_net's source
    loop_net = break_block.dst_blocks{break_block_num}.net;
    new_net = loop_net + "_cmdm";

    % rename src nets of all dst_blocks of break_blocks
    % dest = break_block.dst_blocks{break_block_num};
    % dest_num = length(dest.block);
    % for g = 1:1:dest_num
    %     dest_cell = dest.block{g};
    %     dest_cell.src_blocks{dest.port(g)}.net = new_net;
    % end
    
    while true
        tline = fgetl(fid_old);
        if ~ischar(tline)
            break
        end

        % rename cmdm_probe's output nets
        if ~contains(tline, "inst_" + break_block.unique_name)
            tline = strrep(tline, loop_net, new_net);
        end

        % copy each line into new_netlist
        fprintf(fid_new, "%s\n", tline);
        % add header line
        if contains(tline, "// Programmatically created top-level netlist.")
            fprintf(fid_new, '// Simulating loop gain.\n');
        end
    end
    fclose(fid_old);

    % add cmdm_probe to the netlist
    fprintf(fid_new, '\n');
    if break_block.differential
        fprintf(fid_new, '// add cmdm_probe to netlist\n');
        fprintf(fid_new, 'include "cmdmprobe_analogLib.scs"\n');
        fprintf(fid_new, 'diff_iprobe_%s (%sp %sm %sp %sm) cmdmprobe CMDM=-1\n', break_block.unique_name, loop_net, loop_net, new_net, new_net);
    else
        fprintf(fid_new, '// add iprobe to netlist\n');
        fprintf(fid_new, 'loop_iprobe_%s (%s %s) iprobe\n', break_block.unique_name, loop_net, new_net);
    end

    % append simulation script to netlist
    fprintf(fid_new, '\n');
    fprintf(fid_new, '// stb simulation to extract loop gain\n');
    fprintf(fid_new, 'simulatorOptions options psfversion="1.4.0" reltol=1e-3 vabstol=1e-6 \\\n');
    fprintf(fid_new, '\tiabstol=1e-12 temp=27 tnom=27 scalem=1.0 scale=1.0 gmin=1e-12 rforce=1 \\\n');
    fprintf(fid_new, '\tmaxnotes=5 maxwarns=5 digits=5 cols=80 pivrel=1e-3\n');
    fprintf(fid_new, '\n');
    fprintf(fid_new, 'dcOp dc write="spectre.dc" maxiters=150 maxsteps=10000 annotate=status\n');
    fprintf(fid_new, '\n');
    if break_block.differential
        fprintf(fid_new, 'stb stb start=10 stop=10G probe=diff_iprobe_%s.vinj localgnd=0 annotate=status\n', break_block.unique_name);
    else
        fprintf(fid_new, 'stb stb start=10 stop=10G probe=loop_iprobe_%s localgnd=0 annotate=status\n', break_block.unique_name);
    end
    fprintf(fid_new, '\n');
    fprintf(fid_new, '// print results to rawfile\n');
    fprintf(fid_new, 'dcOpInfo info what=oppoint where=rawfile\n');
    fprintf(fid_new, 'modelParameter info what=models where=rawfile\n');
    fprintf(fid_new, 'element info what=inst where=rawfile\n');
    fprintf(fid_new, 'outputParameter info what=output where=rawfile\n');
    fprintf(fid_new, 'designParamVals info what=parameters where=rawfile\n');
    fprintf(fid_new, 'primitives info what=primitives where=rawfile\n');
    fprintf(fid_new, 'subckts info what=subckts where=rawfile\n');
    fprintf(fid_new, '\n');
    fprintf(fid_new, '// save options\n');
    fprintf(fid_new, 'saveOptions options save=allpub\n');
    fprintf(fid_new, '\n');
    fclose(fid_new);


    %% creating OCEAN script
    % create .ocn file storing OCEAN script
    filename = strrep(new_netlist_name, "sim", "ocean") + ".ocn";
    ocn = fullfile(path, filename);

    % determine rawfile path (where simulation results are stored)
    rawfile = new_netlist_name + ".raw";
    data_out_mag = sprintf("loop_gain_%s_mag.txt", break_block.unique_name);
    data_out_phase = sprintf("loop_gain_%s_phase.txt", break_block.unique_name);
    
    % create a new OCEAN script for this new spectre simulation
    % edit(ocn);
    fid = fopen(ocn, 'wt+');
    fprintf(fid, '; OCEAN script for extracting phase and mag of loop gain\n');
    fprintf(fid, 'openResults("%s")\n', rawfile);

    % print OCEAN script
    fprintf(fid, 'selectResult( ''stb )\n');
    fprintf(fid, 'loop_gain = getData("loopGain" ?result "stb")\n');
    fprintf(fid, 'loop_gain_phase = phaseDegUnwrapped(loop_gain)\n');
    fprintf(fid, 'loop_gain_mag = dB20(mag(loop_gain))\n');
    fprintf(fid, 'ocnPrint(?output "%s" loop_gain_mag)\n', data_out_mag);
    fprintf(fid, 'ocnPrint(?output "%s" loop_gain_phase)\n', data_out_phase);
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');

    % send back to MATLAB for post-processing...
    fclose(fid);

    if break_block.differential
        %% add cmdm_probe netlist to the path
        % create .scs file storing netlist
        cmdm_netlist = fullfile(path, "cmdmprobe_analogLib.scs");
        % edit(netlist);
        fid_cmdm = fopen(cmdm_netlist, 'wt+');
        fprintf(fid_cmdm, '// Library name: analogLib\n');
        fprintf(fid_cmdm, '// Cell name: cmdmprobe\n');
        fprintf(fid_cmdm, '// View name: schematic\n');
        fprintf(fid_cmdm, 'subckt cmdmprobe in1 in2 out1 out2\n');
        fprintf(fid_cmdm, '\tparameters CMDM=1\n');
        fprintf(fid_cmdm, '\tevinj (in2 out2 in1 out1) vcvs gain=CMDM\n');
        fprintf(fid_cmdm, '\tvinj (inout in1) iprobe\n');
        fprintf(fid_cmdm, '\tvprb (inout out1) iprobe\n');
        fprintf(fid_cmdm, '\tfiinj (0 out2) pcccs gain=CMDM probes=[ vprb vinj ] coeffs=[ 0 1 1 ]\n');
        fprintf(fid_cmdm, 'ends cmdmprobe\n');
        fprintf(fid_cmdm, '// End of subcircuit definition.\n');
        fclose(fid_cmdm);
    end
end