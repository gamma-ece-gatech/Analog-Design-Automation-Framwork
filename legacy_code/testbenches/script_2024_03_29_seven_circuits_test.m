%% 3.29.2024 Andrey Li
% This script controls a Simulink file that models all basic soft cells. 
% Transient behavior will be implemented in Simulink while AC response will
% be wrapped in MATLAB code.

% Instead of focusing on taking an input and producing an output every
% step, focus on producing a system in which we can send in an input and
% take a final output.

%% Next Steps: Verify performance mathematically

%% Time & Frequency Domain Response Implementation

% NOTE:
%   To route Simulink blocks, use add_line(). To route tf models
%   accordingly, just change their input/output net names to match. They
%   will all be routed together at the end with connect().

clear; clc; 

mymodel = 'temp_workspace';
open_system(mymodel); % load simulink model programmatically


% create Simulink testbench
input_freq = 1e3; % transient input frequency in Hz
Fs = 1000; % number of samples
t_start = 2/input_freq; t_stop = 6/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval

add_block('simulink/Sources/Sine Wave', mymodel + "/InputSinusoid");
set_param(mymodel + "/InputSinusoid", 'Frequency', num2str(input_freq) + "*2*pi");

add_block('simulink/Sinks/To Workspace', mymodel + "/Input_in");
set_param(mymodel + "/Input_in", 'VariableName', 'sig_in', 'SaveFormat', 'Array');

add_block('simulink/Sinks/To Workspace', mymodel + "/Output_in");
set_param(mymodel + "/Output_in", 'VariableName', 'sig_out', 'SaveFormat', 'Array');

%% PICK TEST CIRCUIT FROM 1-4:
%   1.  Basic series connection
%   2.  Basic summation
%   3.  Feedforward path
%   4.  Feedback path

circ_num = 3;

switch circ_num
    
    case 1 % verified!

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

        Simulink.BlockDiagram.arrangeSystem(mymodel);
       
    case 2 % verified!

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
        Simulink.BlockDiagram.arrangeSystem(mymodel);

    case 3 % verified!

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

    case 4 % verified!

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
        Simulink.BlockDiagram.arrangeSystem(mymodel); 

    otherwise 
        fprintf("Invalid Test Circuit Chosen!\n");

end

% test & plotin frequency domain
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h,'FreqUnits','Hz');
% from a range of 10 Hz to 10 GHz

% test & plot in time domain
out = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' ); 
figure();
hold on;
plot(out.tout, out.sig_in);
plot(out.tout, out.sig_out);
legend('Input', 'Output');
xlabel('Time (s)'); ylabel('Signal Amplitude');
xlim([t_start t_stop]);
hold off;

%% soft cell functions

% this library contains functions that create a system transfer function +
% simulink model for different soft cells without any routing

% VOLTAGE GAIN CELL
function [Av_sys, block_path] = Av_H(unique_name, Av_gain, Av_BW, mymodel)
    % Inputs:
    %   unique_name: a string defining a unique name for the system
    %   Av_gain: system DC gain
    %   Av_BW: system bandwidth in Hz
    %   mymodel: destination Simulink model name
    % Outputs:
    %   Av_sys: tf model object representing transfer function
    %   block_path: path/name of the associated Simulink block  

    % DEFINE TRANSFER FUNCTION
    s_BW = Av_BW.*2.*pi; % convert bandwidth to rad/s
    Av_sys = tf(Av_gain, [(1/s_BW) 1]);
    % models Av_H = Av_gain/(1 + s/s_BW)

    % name tf model input and output uniquely
    Av_sys.InputName = unique_name + "_in";
    Av_sys.OutputName = unique_name + "_out";

    % GENERATE SIMULINK MODEL
    block_path = unique_name;
    add_block('analog_soft_cells/Voltage Gain', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'Av_gain', num2str(Av_gain));
    set_param(mymodel + "/" + block_path, 'Av_BW', num2str(Av_BW));

end

% TRANSCONDUCTANCE CELL
function [Gm_sys, block_path] = Gm_H(unique_name, Gm_gain, Gm_BW, mymodel)
    % Inputs:
    %   unique_name: a string defining a unique name for the system
    %   Gm_gain: system DC gain
    %   Gm_BW: system bandwidth in Hz
    %   mymodel: destination Simulink model name
    % Outputs:
    %   Gm_sys: tf model object representing transfer function
    %   block_path: path/name of the associated Simulink block 
 
    % DEFINE TRANSFER FUNCTION
    s_BW = Gm_BW.*2.*pi; % convert bandwidth to rad/s
    Gm_sys = tf(Gm_gain, [(1/s_BW) 1]);
    % models Gm_H = Gm_gain/(1 + s/s_BW)

    % name tf model input and output uniquely
    Gm_sys.InputName = unique_name + "_in";
    Gm_sys.OutputName = unique_name + "_out";

    % GENERATE SIMULINK MODEL
    block_path = unique_name;
    add_block('analog_soft_cells/Transconductance', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'Gm_gain', num2str(Gm_gain));
    set_param(mymodel + "/" + block_path, 'Gm_BW', num2str(Gm_BW));

end

% TRANSIMPEDANCE CELL 
function [Rm_sys, block_path] = Rm_H(unique_name, Rm_gain, Rm_BW, mymodel)
    % Inputs:
    %   unique_name: a string defining a unique name for the system
    %   Rm_gain: system DC gain
    %   Rm_BW: system bandwidth in Hz
    %   mymodel: destination Simulink model name
    % Outputs:
    %   Rm_sys: tf model object representing transfer function
    %   block_path: path/name of the associated Simulink block 

    % DEFINE TRANSFER FUNCTION    
    s_BW = Rm_BW.*2.*pi; % convert bandwidth to rad/s
    Rm_sys = tf(Rm_gain, [(1/s_BW) 1]);
    % models Rm_H = Rm_gain/(1 + s/s_BW)

    % name tf model input and output uniquely
    Rm_sys.InputName = unique_name + "_in";
    Rm_sys.OutputName = unique_name + "_out";
    
    % GENERATE SIMULINK MODEL
    block_path = unique_name;
    add_block('analog_soft_cells/Transimpedance', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'Rm_gain', num2str(Rm_gain));
    set_param(mymodel + "/" + block_path, 'Rm_BW', num2str(Rm_BW));

end

% DIFFERENTIATOR
function [diff_sys, block_path] = diff_H(unique_name, C, mymodel)
    % Inputs:
    %   unique_name: a string defining a unique name for the system
    %   C: system DC gain
    %   mymodel: destination Simulink model name
    % Outputs:
    %   diff_sys: tf model object representing transfer function
    %   block_path: path/name of the associated Simulink block 

    % DEFINE TRANSFER FUNCTION
    diff_sys = tf([C 0], 1);
    % models diff_sys = sC

    % name tf model input and output uniquely
    diff_sys.InputName = unique_name + "_in";
    diff_sys.OutputName = unique_name + "_out";

    % GENERATE SIMULINK MODEL
    block_path = unique_name;
    add_block('analog_soft_cells/Differentiator', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'C', num2str(C));

end

% INTEGRATOR
function [integ_sys, block_path] = integ_H(unique_name, K, mymodel)
    % Inputs:
    %   unique_name: a string defining a unique name for the system
    %   K: system DC gain
    %   mymodel: destination Simulink model name
    % Outputs:
    %   integ_sys: tf model object representing transfer function
    %   block_path: path/name of the associated Simulink block 

    % DEFINE TRANSFER FUNCTION
    integ_sys = tf(K, [1 0]);
    % models int_sys = K/s

    % name tf model input and output uniquely
    integ_sys.InputName = unique_name + "_in";
    integ_sys.OutputName = unique_name + "_out";

    % GENERATE SIMULINK MODEL
    block_path = unique_name;
    add_block('analog_soft_cells/Integrator', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'K', num2str(K));

end


%% routing functions

% this library contains functions for routing pre-instantiated soft cells

function [sum_sys, block_path] = sumblk_route(unique_name, in1_tf, in1_blockpath, in1_num, ...
    in2_tf, in2_blockpath, in2_num, out_tf, out_blockpath, out_num, opstring, mymodel)
    % This function is a wrapper for the 'sumblk' function that also routes
    % the associated soft cells in Simulink accordingly using a sum block.
    % Currently handles two inputs maximum. Second input is either added to
    % or subtracted from the first input.
    % Default path in Simulink is assumed to be the 'mymodel' path.

    % Inputs:
    %   unique_name: a string defining a unique name for the system
    %   in1_tf: tf model of first input
    %       **if the sum doesn't feed any tf model, use "none"
    %   in1_blockpath: path/name of Simulink block feeding 1st input
    %   in1_num: relevant output number/port number of the first input
    %   in2_tf: tf model of second input
    %       input2_port = in2_blockpath + "/" + num2str(in2_num);
    %   in2_blockpath: path/name of Simulink block feeding 2nd input
    %   in2_num: relevant output number/port number of the second input
    %   out_tf: tf model of the output
    %       **if the sum doesn't feed any tf model, use "none"
    %   out_num: relevant input number/port number of the output
    %   out_blockpath: path/name of Simulink block receiving sum signal
    %   opstring: string control variable that determines whether addition
    %       or substraction is performed between inputs.
    %       "+" = addition; "-" = subtraction
    %   inst_num: instance number of summation block
    %   mymodel: destination Simulink model name
    % Outputs:
    %   sum_sys: tf model object resulting from 'sumblk'
    %   block_path: full path of resulting Simulink sum block

    % generate string expresion for sumblk()
    % if there is no prexisting tf model for any inputs/outputs, create a
    % new route name instead of using their input/output net names
    if class(in1_tf) ~= "tf"
        input1_route = unique_name + "_in1";
    else
        input1_route = in1_tf.OutputName{in1_num};
    end

    if class(in2_tf) ~= "tf"
        input2_route = unique_name + "_in2";
    else
        input2_route = in2_tf.OutputName{in2_num};
    end

    if class(out_tf) ~= "tf"
        output_route = unique_name + "_out";
    else
        output_route = out_tf.InputName{out_num};
    end

    sumblk_expression = output_route + " = " + input1_route + " " + opstring + " " + input2_route;
    sum_sys = sumblk(sumblk_expression);

    % place sum block in Simulink
    block_path = unique_name;
    add_block('simulink/Math Operations/Sum', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'Inputs', "|+" + opstring);
    % routing the sum block in Simulink
    input1_port = in1_blockpath + "/" + num2str(in1_num);
    input2_port = in2_blockpath + "/" + num2str(in2_num);
    output_port = out_blockpath + "/" + num2str(out_num);
    add_line(mymodel, input1_port, block_path + "/1");
    add_line(mymodel, input2_port, block_path + "/2");
    add_line(mymodel, block_path + "/1", output_port);

    Simulink.BlockDiagram.arrangeSystem(mymodel);

end