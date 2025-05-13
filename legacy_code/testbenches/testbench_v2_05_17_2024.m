%% 5.27.2024 Andrey Li
% This is a testbench to test the initial implementation of the analog soft
% cells library. Soft cells can be instantiated simultaneously in the time
% & frequency domains by calling soft cell functions. These soft cells will
% be routed together to create a linear system representing analog
% circuits. Afterwards, the time & frequency domain responses of the system
% may be simulated and plotted. 

clear; clc; 

% add function/class library
addpath('analog_auto_functions');
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% PICK TEST CIRCUIT FROM 1-4:
% Set circ_num to one of the following options:
%   1.  Basic series connection
%   2.  Basic summation
%   3.  Feedforward path
%   4.  Feedback path
%   5.  Comparator with offset

circ_num = 1;

% specify time-domain input signal
input_freq = 1e3; % transient input frequency in Hz
Fs = 5000; % number of samples
t_start = 2/input_freq; % start on the 2nd period
t_stop = 8/input_freq; % stop at the last period
t = linspace(t_start, t_stop, Fs); % time interval

%% initialize testbench

mymodel = 'temp_workspace';
open_system(new_system(mymodel)); % create new simulink file programmatically

% add input signal in Simulink
add_block('simulink/Sources/Sine Wave', mymodel + "/sine1");
set_param(mymodel + "/sine1", 'Frequency', num2str(input_freq) + "*2*pi");

add_block('simulink/Sinks/To Workspace', mymodel + "/sink_start");
set_param(mymodel + "/sink_start", 'VariableName', 'sig_in', 'SaveFormat', 'Array');

add_block('simulink/Sinks/To Workspace', mymodel + "/sink_end");
set_param(mymodel + "/sink_end", 'VariableName', 'sig_out', 'SaveFormat', 'Array');

add_block('simulink/Sinks/To Workspace', mymodel + "/sink_mid");
set_param(mymodel + "/sink_mid", 'VariableName', 'sig_mid', 'SaveFormat', 'Array');


%% building the linear system programmatically

switch circ_num
    
    case 1 

        % ISSUE: input referred noise of Gm1 makes the simulation take
        % forever. this doesn't depend on dt it seems. Without t specified,
        % Simulink wants to take 2 million tsteps to solve this?? But even
        % with t specified, it still takes forever.
        % Reducing Gm1's BW will fix speed things up significantly
        
        % assign sources and sinks
        sine1 = SourceClass("sine1", "voltage", mymodel);
        sink_start = SinkClass("sink_start", "voltage", mymodel);
        sink_end = SinkClass("sink_end", "voltage", mymodel);
        sink_mid = SinkClass("sink_mid", "current", mymodel);

        % create soft cells
        Gm1 = GmClass("Gm1", 100, 1e6, mymodel);
        Gm1.create_input_referred_noise(0.1, 1e3, 1/Fs/1000, 888);
        Gm1.create_noise_probe('noise_probe');
        integ1 = integClass("integ1", 100, "current", mymodel);

        % route Gm & integrator in series
        series_route(Gm1, 1, integ1, 1, mymodel);

        % finish routing simulink testbench
        series_route(sine1, 1, sink_start, 1, mymodel);
        series_route(sine1, 1, Gm1, 1, mymodel);
        series_route(integ1, 1, sink_end, 1, mymodel);
        series_route(Gm1, 1, sink_mid, 1, mymodel);

        % complete tf routing
        H = connect_route({Gm1, integ1}, Gm1.tf.InputName, integ1.tf.OutputName, 0);

        % add noise & noise probe to Gm1 stage
        % IMPORTANT: REQUIRES 1/Fs >> dt FOR ACCURATE NOISE MODELING
        % Gm1.create_input_referred_noise(1e-6, 1e3, 1/Fs/1000, 888);
        % Gm1.create_noise_probe('noise_probe');
        
    case 2 

        % ISSUE: same as case 1, but disabling either input referred noise
        % source in Gm1 or Gm2 will speed things up

        % assign sources and sinks
        sine1 = SourceClass("sine1", "voltage", mymodel);
        sink_start = SinkClass("sink_start", "voltage", mymodel);
        sink_end = SinkClass("sink_end", "voltage", mymodel);
        sink_mid = SinkClass("sink_mid", "current", mymodel);

        % create soft cells
        Gm1 = GmClass("Gm1", 100, 1e6, mymodel);
        Gm2 = GmClass("Gm2", 100, 1e6, mymodel);
        integ1 = integClass("integ1", 100, "current", mymodel);

        % add Gm1 & Gm2 and feed to integ1
        sum1 = sumblk_route("sum1", '+', Gm1, 1, Gm2, 1, integ1, 1, mymodel);
        
        % route Gm1 and Gm2 to the input
        series_route(sine1, 1, Gm1, 1, mymodel);
        series_route(sine1, 1, Gm2, 1, mymodel);
        series_route(sine1, 1, sink_start, 1, mymodel);

        % route integ1 to the output
        series_route(integ1, 1, sink_end, 1, mymodel);

        % probe after the summation
        series_route(sum1, 1, sink_mid, 1, mymodel);

        % complete routing
        H = connect_route({Gm1, Gm2, integ1, sum1}, Gm1.tf.InputName, integ1.tf.OutputName);

    case 3

        % assign sources and sinks
        sine1 = SourceClass("sine1", "voltage", mymodel);
        sink_start = SinkClass("sink_start", "voltage", mymodel);
        sink_end = SinkClass("sink_end", "voltage", mymodel);
        sink_mid = SinkClass("sink_mid", "voltage", mymodel);

        % create soft cells
        Av1 = AvClass("Av1", -10, 1e6, mymodel);
        Av2 = AvClass("Av2", 10, 1.1e6, mymodel);
        Av3 = AvClass("Av3", -100, 1.1e6, mymodel);

        % route Av1 and Av2 in series
        series_route(Av1, 1, Av2, 1, mymodel);
        
        % add Av2 and Av3 and feed to output
        sum1 = sumblk_route("sum1", '+', Av2, 1, Av3, 1, sink_end, 1, mymodel);

        % route Av1 and Av3 to the input
        series_route(sine1, 1, Av1, 1, mymodel);
        series_route(sine1, 1, Av3, 1, mymodel);
        series_route(sine1, 1, sink_start, 1, mymodel);

        % complete routing
        series_route(Av2, 1, sink_mid, 1, mymodel);
        H = connect_route({Av1, Av2, Av3, sum1}, Av1.tf.InputName, sum1.tf.OutputName);    

    case 4 

        % assign sources and sinks
        sine1 = SourceClass("sine1", "current", mymodel);
        sink_start = SinkClass("sink_start", "current", mymodel);
        sink_end = SinkClass("sink_end", "current", mymodel);
        sink_mid = SinkClass("sink_mid", "current", mymodel);

        % create soft cells
        A = AiClass("A", 1000, 1e3, mymodel);
        beta = AiClass("beta", 1, 1e10, mymodel);

        % route Av and beta in negative feedback
        sub1 = sumblk_route("sub1", '-', sine1, 1, beta, 1, A, 1, mymodel);

        % route input
        series_route(sine1, 1, sink_start, 1, mymodel);

        % feed A output into beta
        series_route(A, 1, beta, 1, mymodel);

        % complete routing
        series_route(A, 1, sink_end, 1, mymodel);
        series_route(sub1, 1, sink_mid, 1, mymodel);
        H = connect_route({A, beta, sub1}, sub1.tf.InputName{1}, A.tf.OutputName);

    case 5 

        % create constant as 2nd input
        add_block('simulink/Sources/Constant', mymodel + "/const1");
        set_param(mymodel + "/const1", 'Value', num2str(0));

        % assign sources and sinks
        sine1 = SourceClass("sine1", "voltage", mymodel);
        const1 = SourceClass("const1", "voltage", mymodel);
        sink_start = SinkClass("sink_start", "voltage", mymodel);
        sink_end = SinkClass("sink_end", "voltage", mymodel);
        sink_mid = SinkClass("sink_mid", "voltage", mymodel);

        % create soft cells
        Av = AvClass("Av", 1000, 1e6, mymodel);

        % subtract inputs from each other with offset
        sub1 = sumblk_route("sub1", '-', sine1, 1, const1, 1, Av, 1, mymodel);

        % finish routing testbench
        series_route(sine1, 1, sink_start, 1, mymodel);
        series_route(Av, 1, sink_end, 1, mymodel);
        series_route(sub1, 1, sink_mid, 1, mymodel);
        H = connect_route({Av, sub1}, sub1.tf.InputName{1}, Av.tf.OutputName);


    case 6

        % assign sources and sinks
        sine1 = SourceClass("sine1", "current", mymodel);
        sink_start = SinkClass("sink_start", "current", mymodel);
        sink_end = SinkClass("sink_end", "current", mymodel);
        sink_mid = SinkClass("sink_mid", "current", mymodel);

        % create soft cells
        A1 = AiClass("A1", 1, 1e6, mymodel);
        B1 = AiClass("B1", 1, 1e6, mymodel);
        B2 = AiClass("B2", 1, 1e6, mymodel);
        B3 = AiClass("B3", 1, 1e6, mymodel);
        A1.modify_Rin(1);
        A1.modify_Rout(1);
        B1.modify_Rin(1);
        B2.modify_Rin(1);
        B3.modify_Rin(1);
        
        % route input
        series_route(sine1, 1, sink_start, 1, mymodel);
        series_route(sine1, 1, A1, 1, mymodel);

        % feed A output into B's
        series_route(A1, 1, B1, 1, mymodel);
        series_route(A1, 1, B2, 1, mymodel);
        series_route(A1, 1, B3, 1, mymodel);

        % complete routing
        series_route(B1, 1, sink_end, 1, mymodel);
        series_route(B2, 1, sink_mid, 1, mymodel);
        H = connect_route({A1, B1, B2, B3}, A1.tf.InputName, B1.tf.OutputName, 1);
    
    otherwise 
        fprintf("Invalid Test Circuit Chosen!\n");

end

Simulink.BlockDiagram.arrangeSystem(mymodel);

% run Simulink time-domain simulation & retrieve results
out = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' ); 

% view frequency-domain response using bode plots
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h,'FreqUnits','Hz');

% plot time-domain response
figure();
hold on;
plot(out.tout, out.sig_in);
plot(out.tout, out.sig_out);
% plot(out.tout, out.sig_mid);
legend('Input', 'Output', 'Probe');
xlabel('Time (s)'); ylabel('Signal Amplitude');
title('Time Domain Response');
xlim([t_start t_stop]);
hold off;

return;

% plot time-domain noise response
figure();
plot(out.tout, out.noise_probe);
xlabel('Time (s)'); ylabel('Signal Amplitude');
title('Noise');
xlim([t_start t_stop]);
% is the avg power of noise really 0 as it should be?
mean(out.noise_probe, 'all')
