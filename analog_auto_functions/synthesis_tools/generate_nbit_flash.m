function [vref, comp, vn_sink] = generate_nbit_flash(N, VCM, Fs, comp_tp, comp_offset, CL, mymodel)
    % Synthesizes an N-bit flash ADC and routes it to the given input and
    % output. Creates a subsystem in Simulink to contain all soft cells
    % used in the implementation.

    % Inputs:
    %   N [int]: desired number of bits for the flash ADC
    %   in: SoftCellClass obj feeding the input
    %   in_num [int]: relevant output number/port number of the input
    %   out: SoftCellClass obj receiving the output
    %   out_num [int]: relevant input number/port number of the output
    %   VCM [num]: VCM of system
    %   Fs [num]: sampling frequency (Hz)
    %   comp_tp [num]: max propagation delay for comparator
    %   comp_offset [num]: max offset for comparator
    %   CL [num]: expected output load 
    %   subsystem_name [str]: name of simulink subsystem for the flash ADC
    %   mymodel [str]: simulink path to add soft cells to

    % Outputs:
    %   vref [cell array]: cell array containing all constant source soft
    %       cell objects
    %   comp [cell array]: cell array containing all comparator soft cell
    %       objects
    %   vn_sink [cell array]: cell array containing all probes for
    %       measuring all comparator outputs soft cell objects

    %% create system
    % initalize subsystem
    % path = fullfile(mymodel, subsystem_name);
    % add_block('built-in/Subsystem', path);
     
    % iterate through all branches
    % M = 2^(N - 1);
    M = 2^N - 1;
    vref = cell(1, M);
    comp = cell(1, M);
    vn_sink = cell(1, M);
    for i = 1:1:M
        % generate reference voltages
        % vref{i} = ConstSource(sprintf("vref%d", i), VCM*(2*i - 1)/M, "voltage", 1, mymodel);
        vref{i} = ConstSource(sprintf("vref%d", i), 2*i*VCM/(M + 1), "voltage", 1, mymodel);
        
        % generate comparators
        comp{i} = ClkCompClass(sprintf("comp%d", i), comp_tp, comp_offset, CL, 1, mymodel);
        comp{i}.set_Fs(Fs);

        % generate probes
        vn_sink{i} = IVSink(sprintf("vn_sink%d", i), "digital", Inf, 0, 1, mymodel);

        % soft cell routing
        series_route(vref{i}, 1, comp{i}, 2, mymodel);
        series_route(comp{i}, 1, vn_sink{i}, 1, mymodel);
    end

    % Simulink.BlockDiagram.arrangeSystem(mymodel);
end
