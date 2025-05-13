%% 4.4.2024 Andrey Li
% This is a testbench to test the initial implementation of the analog soft
% cells library. Soft cells can be instantiated simultaneously in the time
% & frequency domains by calling soft cell functions. These soft cells will
% be routed together to create a linear system representing analog
% circuits. Afterwards, the time & frequency domain responses of the system
% may be simulated and plotted. 

% NOTE:
%   To route Simulink blocks, use add_line(). To route tf models
%   accordingly, just change their input/output net names to match. They
%   will all be routed together at the end with connect(). sumblk_route()
%   is a custom function that routes both the Simulink blocks and tf models
%   simultaneously and can handle complex feedback loops. 

clear; clc; 

% add function library
addpath('analog_auto_functions');
% add soft cells library
addpath('analog_soft_cell_library');

%% PICK TEST CIRCUIT FROM 1-4:
% Set circ_num to one of the following options:
%   1.  Basic series connection
%   2.  Basic summation
%   3.  Feedforward path
%   4.  Feedback path

circ_num = 3;

% specify time-domain input signal
input_freq = 1e3; % transient input frequency in Hz
Fs = 1000; % number of samples
t_start = 2/input_freq; % start on the 2nd period
t_stop = 6/input_freq; % stop at the 6th period
t = linspace(t_start, t_stop, Fs); % time interval

%% initialize testbench

mymodel = 'temp_workspace';
open_system(new_system(mymodel)); % create new simulink file programmatically

% add input signal in Simulink
add_block('simulink/Sources/Sine Wave', mymodel + "/InputSinusoid");
set_param(mymodel + "/InputSinusoid", 'Frequency', num2str(input_freq) + "*2*pi");

add_block('simulink/Sinks/To Workspace', mymodel + "/Input_in");
set_param(mymodel + "/Input_in", 'VariableName', 'sig_in', 'SaveFormat', 'Array');

add_block('simulink/Sinks/To Workspace', mymodel + "/Output_in");
set_param(mymodel + "/Output_in", 'VariableName', 'sig_out', 'SaveFormat', 'Array');


%% building the linear system programmatically

switch circ_num
    
    case 1 % correctness verified!

        % create soft cells
        [Gm1, Gm1_path] = Gm_H("Gm1", 100, 1e9, mymodel);
        [integ1, integ1_path] = integ_H("integ1", 100, mymodel);

        % route Gm & integrator in series
        add_line(mymodel, Gm1_path + "/1", integ1_path + "/1");
        Gm1.OutputName = integ1.InputName;
        H = connect(Gm1, integ1, Gm1.InputName, integ1.OutputName);

        % finish routing simulink testbench
        add_line(mymodel, "InputSinusoid/1", "Input_in/1");
        add_line(mymodel, "InputSinusoid/1", Gm1_path + "/1");
        add_line(mymodel, integ1_path + "/1", "Output_in/1");

    case 2 % correctness verified!

        % create soft cells
        [Gm1, Gm1_path] = Gm_H("Gm1", 100, 1e9, mymodel);
        [Gm2, Gm2_path] = Gm_H("Gm2", 100, 1e9, mymodel);
        [integ1, integ1_path] = integ_H("integ1", 100, mymodel);

        % add Gm1 & Gm2 and feed to integ1
        [sum1, sum1_path] = sumblk_route("sum1", Gm1, Gm1_path, 1, Gm2, Gm2_path, 1, integ1, integ1_path, 1, "+", mymodel);
        
        % route Gm1 and Gm2 to the input
        Gm2.InputName = Gm1.InputName;
        add_line(mymodel, "InputSinusoid/1", "Input_in/1");
        add_line(mymodel, "InputSinusoid/1", Gm1_path + "/1");
        add_line(mymodel, "InputSinusoid/1", Gm2_path + "/1");

        % route integ1 to the output
        add_line(mymodel, integ1_path + "/1", "Output_in/1");

        % complete routing
        H = connect(Gm1, Gm2, integ1, sum1, Gm1.InputName, integ1.OutputName);

    case 3 % correctness verified!

        % create soft cells
        [Av1, Av1_path] = Av_H("Av1", -10, 1e6, mymodel);
        [Av2, Av2_path] = Av_H("Av2", 10, 1.1e6, mymodel);
        [Av3, Av3_path] = Av_H("Av3", -100, 1.1e6, mymodel);

        % route Av1 and Av2 in series
        Av2.InputName = Av1.OutputName;
        add_line(mymodel, Av1_path + "/1", Av2_path + "/1");
        
        % add Av2 and Av3 and feed to output
        % sum doesn't feed any preexisting output tf net, so use "none"
        [sum1, sum1_path] = sumblk_route("sum1", Av2, Av2_path, 1, Av3, Av3_path, 1, "none", "Output_in", 1, "+", mymodel);

        % route Av1 and Av3 to the input
        Av3.InputName = Av1.InputName;
        add_line(mymodel, "InputSinusoid/1", "Input_in/1");
        add_line(mymodel, "InputSinusoid/1", Av1_path + "/1");
        add_line(mymodel, "InputSinusoid/1", Av3_path + "/1");

        % complete routing
        H = connect(Av1, Av2, Av3, sum1, Av1.InputName, sum1.OutputName);
        Simulink.BlockDiagram.arrangeSystem(mymodel);      

    case 4 % correctness verified!

        % create soft cells
        [A, A_path] = Av_H("A", 1000, 1e3, mymodel);
        [beta, beta_path] = Av_H("beta", 1, 1e10, mymodel);

        % route Av and beta in negative feedback
        [sub1, sub1_path] = sumblk_route("sub1", "none", "InputSinusoid", 1, beta, beta_path, 1, A, A_path, 1, "-", mymodel);

        % route A to the input
        add_line(mymodel, "InputSinusoid/1", "Input_in/1");

        % feed A output into beta
        beta.InputName = A.OutputName;
        add_line(mymodel, A_path + "/1", beta_path + "/1");

        % complete routing
        add_line(mymodel, A_path + "/1", "Output_in/1");
        H = connect(A, beta, sub1, sub1.InputName{1}, A.OutputName);

    otherwise 
        fprintf("Invalid Test Circuit Chosen!\n");

end

% automatically organize Simulink block diagram
Simulink.BlockDiagram.arrangeSystem(mymodel);

% view frequency-domain response using bode plots
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h,'FreqUnits','Hz');

% run Simulink time-domain simulation & retrieve results
out = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' ); 

% plot time-domain response
figure();
hold on;
plot(out.tout, out.sig_in);
plot(out.tout, out.sig_out);
legend('Input', 'Output');
xlabel('Time (s)'); ylabel('Signal Amplitude');
xlim([t_start t_stop]);
hold off;
