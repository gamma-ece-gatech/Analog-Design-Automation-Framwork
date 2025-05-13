clear; clc; 

% add function/class library
addpath('analog_auto_functions');
% add soft cells Simulink library
addpath('analog_soft_cell_library');

mymodel = 'slewing_testbench_v9';

% specify time-domain input signal
input_freq = 1e3; % transient input frequency in Hz
Fs = 5000; % number of samples
t_start = 0; % start on the 2nd period
t_stop = 2/input_freq; % stop at the last period
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

%% modeling gain function

% t = 0:0.001:1;
% % sBW = 2*2*pi*(t(2) - t(1));
% A = 10; SOH = 3; SOL = -2;sigma = 0.5; alpha = 1;
% in = sin(2.*pi.*t); 
% % out = zeros(1,length(t)); gaint = out;
% gaint = ((A-1)*alpha/2).*(erf((A.*in - SOL)/(sigma*sqrt(2))) - erf(((A.*in - SOH)/(sigma*sqrt(2))))) + 1;
% out_orig = A.*in;
% gaint_deriv = zeros(1, length(t));
% for i = 2:1:length(t)
%     gaint_deriv(i) = (gaint(i) - gaint(i-1))/(0.001);
% end
% out_deriv = in.*gaint_deriv;
% out = zeros(1, length(t)); out(1) = out_deriv(1);
% for i = 2:1:length(t)
%     out(i) = (out_deriv(i) + out(i-1))*0.1;
% end

% outz = 0;
% alpha = 5; VOL_minus_VQ = -2.5; VOH_minus_VQ = 2.5; A = 10;
% for i = 1:1:length(t)   
%     y1 = 1/(1 + exp(-alpha*(outz - VOL_minus_VQ/2)));
%     y2 = 1/(1 + exp(alpha*(outz - VOH_minus_VQ/2)));
%     gain = y1.*y2.*(A-1) + 1;  
%     gaint(i) = gain;
%     outz = in(i)*gain;
%     out(i) = outz; % we oscillate between triode and saturation between samples    
%     out = lowpass(out, sBW);
%     outz = out(i);
% end

% vout = -5:0.01:5;
% gain = ((A-1)*alpha/2).*(erf((vout - SOL)/(sigma*sqrt(2))) - erf((vout - SOH)/(sigma*sqrt(2)))) + 1;
% 
% figure();
% hold on;
% plot(t, in);
% plot(t, out)
% plot(t, out_orig);
% plot(t, gaint);
% plot(t, out_deriv);
% legend('in', 'out', 'out (small sig)', 'gain', 'out (deriv)');
% hold off;
% 
% figure();
% hold on;
% plot(vout, gain);
% yline(0.5*A);
% legend('gain', '1/2 gain');
% xlabel('vout = A*vin');
% ylabel('voltage gain');
% hold off;
% 
% return

% run Simulink time-domain simulation & retrieve results
out = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't'); 

% plot time-domain response
figure();
hold on;
plot(out.tout, out.sig_in);
plot(out.tout, out.sig_out);
% plot(out.tout, out.probe);
% plot(out.tout, out.probe1);
% plot(out.tout, out.probe2); 
% plot(out.tout, out.probe3);
% plot(out.tout, out.probe4);
% plot(out.tout, out.probe5);
legend('Input', 'Output', 'Small Signal & Triode', 'Slewing+', 'Slewing-', 'Probe3', 'Probe4', 'Probe5');
xlabel('Time (s)'); ylabel('Signal Amplitude');
title('Time Domain Response');
xlim([t_start t_stop]);
hold off;

