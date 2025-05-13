%% 3.25.2024 Andrey Li
% This script controls a Simulink file that models all basic soft cells. 
% Transient behavior will be implemented in Simulink while AC response will
% be wrapped in MATLAB code.

% Instead of focusing on taking an input and producing an output every
% step, focus on producing a system in which we can send in an input and
% take a final output.
% https://www.mathworks.com/help/control/ref/dynamicsystem.connect.html
% https://www.mathworks.com/help/simulink/ug/approach-modeling-programmatically.html

% ^^We can 'connect' systems + build time domain model simultaneously
%       >> wrap 'connect' and 'sumblk' subroutines so that it also connects 
%       the time domain blocks in Simulink
%       >> 'connect' and 'sumblk' use signal names to make connections, so
%       need to name each system input and output uniquely (use inst_num)
%       >> actually, connect does not place any blocks but just routes
%       everything together after calling sumblk. therefore, i will combine
%       them into one summing subroutine
%       >> or maybe just call connect at the very end after all sumblks are
%       called and we can specify a particular input and output? and
%       connect doesn't have to be its own subroutine affecting the simulink
%       model but can just aggregate all tf models

%% Time & Frequency Domain Response Implementation

clear; clc; 

mymodel = 'temp_workspace';
open_system(mymodel); % load simulink model programmatically

% create Simulink testbench
input_freq = 1e6; % transient input frequency in Hz
Fs = 1000; % number of samples
t_start = 2/input_freq; t_stop = 6/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval

add_block('simulink/Sources/Sine Wave', mymodel + "/InputSinusoid");
set_param(mymodel + "/InputSinusoid", 'Frequency', num2str(input_freq) + "*2*pi");

add_block('simulink/Sinks/To Workspace', mymodel + "/Input_in");
set_param(mymodel + "/Input_in", 'VariableName', 'sig_in', 'SaveFormat', 'Array');

add_block('simulink/Sinks/To Workspace', mymodel + "/Output_in");
set_param(mymodel + "/Output_in", 'VariableName', 'sig_out', 'SaveFormat', 'Array');

% create blocks
% could place both system name and block path in a cell?
[Av1, Av1_path] = Av_H(100, 1e6, 1, mymodel);
[Gm1, Gm1_path] = Gm_H(100, 1e4, 1, mymodel);
[integ1, integ1_path] = integ_H(100, 1, mymodel);

% ROUTING WITH FUNCTIONS
[Av1_plus_Gm1, Av1_plus_Gm1_path] = series_route(Av1, Av1_path, 1, Gm1, Gm1_path, 1, mymodel);
[sum1, sum1_path] = sumblk_route(Av1_plus_Gm1, Av1_plus_Gm1_path, 1, integ1, integ1_path, 1, "Output_in/1", "-", 1, mymodel);

% MANUAL ROUTING (REQUIRED FOR BOTH INPUTS AND OUTPUTS)
% finish routing tf models with 'connect'
% here, specify the input and output from which to take the bode plot of
integ1.InputName = Av1.InputName;
H = connect(Av1, integ1, sum1, Av1_plus_Gm1.InputName, sum1.OutputName);

% finish routing simulink testbench
add_line(mymodel, "InputSinusoid/1", "Input_in/1");
add_line(mymodel, "InputSinusoid/1", Av1_path + "/1");
add_line(mymodel, "InputSinusoid/1", integ1_path + "/1");

Simulink.BlockDiagram.arrangeSystem(mymodel);

% test & plotin frequency domain
bode(H);

% test & plot in time domain
out = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't'); 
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
function [Av_sys, block_path] = Av_H(Av_gain, Av_BW, inst_num, mymodel)
    % Inputs:
    %   Av_gain: system DC gain
    %   Av_BW: system bandwidth in Hz
    %   inst_num: instance number of voltage gain cells in model
    %   mymodel: destination Simulink model name
    % Outputs:
    %   Av_sys: tf model object representing transfer function
    %   block_path: path/name of the associated Simulink block  

    % DEFINE TRANSFER FUNCTION
    s_BW = Av_BW.*2.*pi; % convert bandwidth to rad/s
    Av_sys = tf(Av_gain, [(1/s_BW) 1]);
    % models Av_H = Av_gain/(1 + s/s_BW)

    % name tf model input and output uniquely
    Av_sys.InputName = "Av_" + num2str(inst_num) + "_in";
    Av_sys.OutputName = "Av_" + num2str(inst_num) + "_out";

    % GENERATE SIMULINK MODEL
    block_path = "Voltage Gain" + " " + num2str(inst_num);
    add_block('analog_soft_cells/Voltage Gain', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'Av_gain', num2str(Av_gain));
    set_param(mymodel + "/" + block_path, 'Av_BW', num2str(Av_BW));

end

% TRANSCONDUCTANCE CELL
function [Gm_sys, block_path] = Gm_H(Gm_gain, Gm_BW, inst_num, mymodel)
    % Inputs:
    %   Gm_gain: system DC gain
    %   Gm_BW: system bandwidth in Hz
    %   inst_num: instance number of voltage gain cells in model
    %   mymodel: destination Simulink model name
    % Outputs:
    %   Gm_sys: tf model object representing transfer function
    %   block_path: path/name of the associated Simulink block 
 
    % DEFINE TRANSFER FUNCTION
    s_BW = Gm_BW.*2.*pi; % convert bandwidth to rad/s
    Gm_sys = tf(Gm_gain, [(1/s_BW) 1]);
    % models Gm_H = Gm_gain/(1 + s/s_BW)

    % name tf model input and output uniquely
    Gm_sys.InputName = "Gm_" + num2str(inst_num) + "_in";
    Gm_sys.OutputName = "Gm_" + num2str(inst_num) + "_out";

    % GENERATE SIMULINK MODEL
    block_path = "Transconductance" + " " + num2str(inst_num);
    add_block('analog_soft_cells/Transconductance', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'Gm_gain', num2str(Gm_gain));
    set_param(mymodel + "/" + block_path, 'Gm_BW', num2str(Gm_BW));

end

% TRANSIMPEDANCE CELL 
function [Rm_sys, block_path] = Rm_H(Rm_gain, Rm_BW, inst_num, mymodel)
    % Inputs:
    %   Rm_gain: system DC gain
    %   Rm_BW: system bandwidth in Hz
    %   inst_num: instance number of voltage gain cells in model
    %   mymodel: destination Simulink model name
    % Outputs:
    %   Rm_sys: tf model object representing transfer function
    %   block_path: path/name of the associated Simulink block 

    % DEFINE TRANSFER FUNCTION    
    s_BW = Rm_BW.*2.*pi; % convert bandwidth to rad/s
    Rm_sys = tf(Rm_gain, [(1/s_BW) 1]);
    % models Rm_H = Rm_gain/(1 + s/s_BW)

    % name tf model input and output uniquely
    Rm_sys.InputName = "Rm_" + num2str(inst_num) + "_in";
    Rm_sys.OutputName = "Rm_" + num2str(inst_num) + "_out";
    
    % GENERATE SIMULINK MODEL
    block_path = "Transimpedance" + " " + num2str(inst_num);
    add_block('analog_soft_cells/Transimpedance', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'Rm_gain', num2str(Rm_gain));
    set_param(mymodel + "/" + block_path, 'Rm_BW', num2str(Rm_BW));

end

% DIFFERENTIATOR
function [diff_sys, block_path] = diff_H(C, inst_num, mymodel)
    % Inputs:
    %   C: system DC gain
    %   inst_num: instance number of voltage gain cells in model
    %   mymodel: destination Simulink model name
    % Outputs:
    %   diff_sys: tf model object representing transfer function
    %   block_path: path/name of the associated Simulink block 

    % DEFINE TRANSFER FUNCTION
    diff_sys = tf([C 0], 1);
    % models diff_sys = sC

    % name tf model input and output uniquely
    diff_sys.InputName = "diff_" + num2str(inst_num) + "_in";
    diff_sys.OutputName = "diff_" + num2str(inst_num) + "_out";

    % GENERATE SIMULINK MODEL
    block_path = "Differentiator" + " " + num2str(inst_num);
    add_block('analog_soft_cells/Differentiator', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'C', num2str(C));

end

% INTEGRATOR
function [integ_sys, block_path] = integ_H(K, inst_num, mymodel)
    % Inputs:
    %   K: system DC gain
    %   inst_num: instance number of voltage gain cells in model
    %   mymodel: destination Simulink model name
    % Outputs:
    %   integ_sys: tf model object representing transfer function
    %   block_path: path/name of the associated Simulink block 

    % DEFINE TRANSFER FUNCTION
    integ_sys = tf(1, [K 0]);
    % models int_sys = K/s

    % name tf model input and output uniquely
    integ_sys.InputName = "integ_" + num2str(inst_num) + "_in";
    integ_sys.OutputName = "integ_" + num2str(inst_num) + "_out";

    % GENERATE SIMULINK MODEL
    block_path = "Integrator" + " " + num2str(inst_num);
    add_block('analog_soft_cells/Integrator', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'K', num2str(K));

end


%% routing functions

% this library contains functions for routing pre-instantiated soft cells

function [sum_sys, block_path] = sumblk_route(in1_tf, in1_blockpath, in1_num, in2_tf, in2_blockpath, in2_num, out_port, opstring, inst_num, mymodel)
    % This function is a wrapper for the 'sumblk' function that also routes
    % the associated soft cells in Simulink accordingly using a sum block.
    % Currently handles two inputs maximum. Second input is either added to
    % or subtracted from the first input.
    % Default path in Simulink is assumed to be the 'mymodel' path.

    % Inputs:
    %   in1_tf: tf model of first input
    %   in1_blockpath: path/name of Simulink block feeding 1st input
    %   in1_num: relevant output number/port number of the first input
    %   in2_tf: tf model of second input
    %   in2_blockpath: path/name of Simulink block feeding 2nd input
    %   in2_num: relevant output number/port number of the second input
    %   output_port: name of Simulink port receiving summed signal
    %   opstring: string control variable that determines whether addition
    %       or substraction is performed between inputs.
    %       "+" = addition; "-" = subtraction
    %   inst_num: instance number of summation block
    %   mymodel: destination Simulink model name
    % Outputs:
    %   sum_sys: tf model object resulting from 'sumblk'
    %   block_path: full path of resulting Simulink sum block

    % generate string expresion for sumblk()
    input1_route = in1_tf.OutputName{in1_num}; input2_route = in2_tf.OutputName{in2_num};
    sumblk_expression = "sum_" + num2str(inst_num) + "_out = " + input1_route + " " + opstring + " " + input2_route;
    sum_sys = sumblk(sumblk_expression);

    % place sum block in Simulink
    block_path = "Sum" + " " + num2str(inst_num);
    add_block('simulink/Math Operations/Sum', mymodel + "/" + block_path);
    set_param(mymodel + "/" + block_path, 'Inputs', "|+" + opstring);
    % routing the sum block in Simulink
    input1_port = in1_blockpath + "/" + num2str(in1_num);
    input2_port = in2_blockpath + "/" + num2str(in2_num);
    add_line(mymodel, input1_port, block_path + "/1");
    add_line(mymodel, input2_port, block_path + "/2");
    add_line(mymodel, block_path + "/1", out_port);

    Simulink.BlockDiagram.arrangeSystem(mymodel);

end

function [series_sys, block_path] = series_route(input_tf, input_blockpath, input_num, output_tf, output_blockpath, output_num, mymodel)
    % This function is a wrapper for the 'series' function that also routes
    % the associated soft cells in Simulink accordingly.
    % Default path in Simulink is assumed to be the 'mymodel' path.

    % Inputs:
    %   input_tf: tf model of preceeding block
    %   input_blockpath: path/name of Simulink block first in series
    %   input_num: output/port number of block first in series
    %   output_tf: tf model of succeeding block
    %   output_blockpath: path/name of Simulink block next in series
    %   output_num: output/port number of block next in series
    %   mymodel: destination Simulink model name
    % Outputs:
    %   series_sys: tf model object of combined series transfer functions

    % connect tf models in series
    series_sys = series(input_tf, output_tf, input_num, output_num);
    % make sure series connection has 1 net name
    input_tf.OutputName{input_num} = output_tf.InputName{output_num};

    % place Simulink blocks in series
    input_port = input_blockpath + "/" + num2str(input_num);
    output_port = output_blockpath + "/" + num2str(output_num);
    add_line(mymodel, input_port, output_port);
    Simulink.BlockDiagram.arrangeSystem(mymodel);

    % return output path name for function consistency
    block_path = output_blockpath;

end