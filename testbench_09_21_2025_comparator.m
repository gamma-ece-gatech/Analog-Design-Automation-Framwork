%% 11.01.2025
% Simulating entire LDO model

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

amplitude = 1;
frequency = 1e5;
p1 = 2*pi*1e5;
p2 = 2*pi*1e7;
Av = 10;
SR = 1e6;
vin_SR = 0.25;
VOH = 100; VOL = -100;
t_start = 0;
t_stop = 2/frequency;
t = linspace(0, t_stop, 10000);

mymodel = 'comparator_test';
open_system(mymodel);

out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
out = out1.vout.Data; in = out1.vin.Data; 
slew_out = out1.slew_out.Data; lin_out = out1.lin_out.Data;
Av_out = out1.golden.Data;
figure()
title("Linear Response")
hold on
plot(out1.tout, in);
plot(out1.tout, out);
plot(out1.tout, slew_out);
plot(out1.tout, lin_out);
plot(out1.tout, Av_out);
ylabel("Signal (V)");
xlabel("Time (s)");
legend('Vin', 'Vout', 'Vout (SR)', 'Vout (Lin.)', 'Vout (No tp)');
hold off