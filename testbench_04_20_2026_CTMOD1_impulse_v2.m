%% 4/20/2026
% extracting NTF of CT-MOD1 with impulse response

clear; clc; fclose('all');
cd 'C:\Users\sandr\Dropbox\brick\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');
% add delta-sigma model path
addpath('..\Aman_delta_sigma_models');

% only show custom warnings
warning('off', 'all');
warning('on', 'SoftCells:general');

%% parameters
% testbench parameters
Fs = 100e6;
amplitude = 0.9;
QTZ_b = 1;

N = 2^10; % number of samples
Mn = 17;
Tstop = (N - 1)/Fs;
Fin = Fs*Mn/N;
OSR = 32; % for the output LPF
near_bins = 5;
t = 0:1/Fs:(Tstop - 1/Fs);

% soft cell model parameters
VCM = 0.9; 
FSR = 1.8;
M = 2^QTZ_b - 1;

% integrators
% NOTE: for CS miller integrator, because Rin is small, Cc must be huge to
% establish low BW --> prefer 2-stage op-amp
k_factor = 1; % reduce integrator K's by this factor to avoid huge caps
Av_integ = 100;
fnd_integ = 3*Fs;
guess_Cin = 30e-15;

% comparator
comp_tp = 1/Fs/2;
comp_offset = 0.01;
output_CL = 1e-12;

% sum1
Rsum = 100;

%% create loop
array = [0 1]; %[0.1, 0.2, 0.5, 0.7, 0.9];
xlabel_name = "Ideal/Non-ideal";
internal_plot = 1;
sndr_log = 0;
mode = 0;

fn = 5000;
f = linspace(0, 2*Fs, fn);
fx = linspace(0, 0.5, N/2);
sim_num = length(array);
NTFz_c2d_arr = zpk(zeros(1, 1, sim_num));
NTFz_sim_arr = zpk(zeros(1, 1, sim_num));
STFf_c2d_arr = zeros(fn, sim_num);
STFf_sim_arr = zeros(fn, sim_num);
tran_arr = zeros(N, sim_num);
fit_arr = zeros(1, sim_num);
for c = 1:1:sim_num
    mode = array(c);

    %% create system
    if mode
        mymodel = "dsm_model";
        dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
        try
            open_system(new_system(mymodel)); % create new simulink file programmatically
        catch
            close_system(mymodel, 0);
            open_system(new_system(mymodel));
        end

        % create soft cells
        sine1 = ImpulseSource("sine1", Fs, N, VCM, "current", 1, mymodel);
        ut_sink = IVSink("ut_sink", "current", Inf, 0, 1, mymodel);
        yt_sink = IVSink("yt_sink", "voltage", Inf, 0, 1, mymodel);
        vt_sink = IVSink("vt_sink", "current", Inf, 0, 1, mymodel);
        sum_sink = IVSink("sum_sink", "current", Inf, 0, 1, mymodel);
        integ1 = integIVzClass("integ1", -Fs*k_factor, -Av_integ, fnd_integ, guess_Cin, 1, mymodel);
        sum1 = CurrentSumClass("sum1", Rsum, 0, 1, mymodel);
        
        % soft cell routing
        series_route(sine1, 1, ut_sink, 1, mymodel);
        series_route(sine1, 1, sum1, 1, mymodel);
        series_route(sum1, 1, integ1, 1, mymodel);
        series_route(sum1, 1, sum_sink, 1, mymodel);
        series_route(integ1, 1, yt_sink, 1, mymodel);
        
        % create QTZ
        rdac = RdacClass("rdac", QTZ_b, FSR, Rsum, 1, mymodel);
        series_route(rdac, 1, sum1, 2, mymodel);
        series_route(rdac, 1, vt_sink, 1, mymodel);
        [vref, comp, vn_sink] = generate_nbit_flash(QTZ_b, VCM, Fs, comp_tp, comp_offset, output_CL + rdac.Cout, mymodel);
        for i = 1:1:M
            series_route(integ1, 1, comp{i}, 1, mymodel);
            series_route(comp{i}, 1, rdac, i, mymodel);
        end
        
        % complete tf routing
        sum1.set_Ai(sum1.Ai(1)/Rsum, 1); % since input is now an impulse
        connect_route([{sum1, integ1, rdac}, comp], sum1, 1, comp{1}, 1);
    
        % disconnect loop
        for i = 1:1:M
            delete_line(mymodel, integ1.unique_name + "/1", comp{i}.unique_name + "/1");
        end
    else
        mymodel = "First_Order_modified";
        open_system(fullfile("..\Aman_delta_sigma_models\", mymodel));
    end
    
    %% simulate response
    SQNR_max = 10*log10(9*(M^2)*OSR^3/2/pi^2);

    % SIMULATE TRANSIENT
    % set_param(mymodel, ZeroCrossAlgorithm = "Adaptive");
    % simout = sim(mymodel, 'StartTime', '0', 'StopTime', num2str(Tstop), 'FixedStep', num2str(1/Fs));
    simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
    tout = simout.tout;
    if mode
        ut = simout.ut_sink;
        yt = -1.*simout.yt_sink;
    else
        ut = simout.ut_sink.Data;
        yt = -1.*simout.yt_sink.Data;
    end
    tran_arr(:, c) = yt;
    
    % get NTF from loop filter AC Model
    if mode
        Ls = -1*sum1.tf.Numerator{1}*integ1.tf; % to account for the fact that the input "impulse" is a voltage
    else
        Ls = tf(Fs, [1 0]);
    end
    L1z = c2d(Ls, 1/Fs, 'zoh');
    % NTFz = 1/(1 + L1z);
    NTFz = feedback(1, L1z);
    NTFz_c2d_arr(:, :, c) = NTFz;

    % get NTF assuming IIR
    data = iddata(yt, ut, 1/Fs);
    sys = arx(data, [1 1 1]);
    if internal_plot
        figure()
        compare(data, sys)
    end
    [~, fit, ~] = compare(data, sys);
    fit_arr(c) = fit;
    Lzr = zpk(sys);
    NTFz_id = feedback(1, Lzr);
    NTFz_sim_arr(:, :, c) = NTFz_id;

    % use a linearized approximation of the simulink model to get AC Model
    if mode
        io(1) = linio(mymodel + "/" + sine1.unique_name, 1, "input"); % input at sine1 output 1
        io(2) = linio(mymodel + "/" + integ1.unique_name, 1, "output"); % output at integ1 output 1; loop already opened
    else
        io(1) = linio("First_Order_modified/Sum", 1, "input"); 
        io(2) = linio("First_Order_modified/Fs", 1, "output");
    end
    Ls_lin = linearize(mymodel, io);
    [Lb, La] = ss2tf(Ls_lin.A, Ls_lin.B, Ls_lin.C, Ls_lin.D);
    Ls_lin = tf(Lb, La);
    Ls_lin = -1*Ls_lin;

    figure()
    ntfz = bodeplot(Ls_lin, Ls);
    setoptions(ntfz, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
    legend("Simulink", "AC Model")
    grid on
    title("L(f)");
    
    if internal_plot
        figure()
        ntfz = bodeplot(NTFz_id, NTFz); % stops around Fs/2
        setoptions(ntfz, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
        legend("Simulink", "AC Model")
        grid on
        title("NTF(z)");
    end
    
    % calculate STFs
    NTFf = freqz(NTFz.Numerator{1}, NTFz.Denominator{1}, f, Fs);
    Lf = freqs(Ls.Numerator{1}, Ls.Denominator{1}, 2.*pi.*f);
    STFf = Lf.*NTFf;
    STFf_c2d_arr(:, c) = STFf;

    [b_id, a_id] = tfdata(NTFz_id, 'v');
    NTFf_id = freqz(b_id, a_id, f, Fs);
    Lf_lin = freqs(Ls_lin.Numerator{1}, Ls_lin.Denominator{1}, 2.*pi.*f);
    STFf_sim = Lf_lin.*NTFf_id;
    STFf_sim_arr(:, c) = STFf_sim;
    
    if internal_plot
        figure()
        hold on
        plot(f./Fs, 20*log10(abs(Lf)))
        plot(f./Fs, 20*log10(abs(NTFf)))
        plot(f./Fs, 20*log10(abs(STFf)), 'linewidth', 2);
        hold off
        legend("L(f)", "NTF(f)", "STF(f)")
        title("STF(f) (Loop filter c2d Method)");
        xlabel('Normalized Frequency (f/fs)')
        ylabel('Magnitude (dB)')

        figure()
        hold on
        plot(f./Fs, 20*log10(abs(Lf_lin)))
        plot(f./Fs, 20*log10(abs(NTFf_id)))
        plot(f./Fs, 20*log10(abs(STFf_sim)), 'linewidth', 2);
        hold off
        legend("L(f)", "NTF(f)", "STF(f)")
        title("STF(f) (Linearization + Impulse Method)");
        xlabel('Normalized Frequency (f/fs)')
        ylabel('Magnitude (dB)')

        figure()
        ntfz = bodeplot(Ls_lin, Ls);
        setoptions(ntfz, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
        legend("Simulink", "AC Model")
        grid on
        title("L(f)");

        figure()
        hold on
        plot(f./Fs, 20*log10(abs(STFf)))
        plot(f./Fs, 20*log10(abs(STFf_sim)))
        hold off
        legend("Simulink", "AC Model")
        title("STF(f) (Method Comparison)");
        xlabel('Normalized Frequency (f/fs)')
        ylabel('Magnitude (dB)')
    end

    % % close simulink model
    % close_system(mymodel, 0);
end

if sim_num > 1
    figure()
    hold on
    grid on
    legendCell = cell(1, sim_num);
    for d = 1:1:sim_num
        ntfz = bodeplot(NTFz_c2d_arr(:, :, d)); % stops around Fs/2
        setoptions(ntfz, 'FreqUnits', 'Hz');
        legendCell{d} = sprintf("n=%s", num2spectre(array(d)));
    end
    hold off
    legend(legendCell);
    title(sprintf("AC Model NTF(z) vs. %s", xlabel_name));
    
    figure()
    hold on
    grid on
    for d = 1:1:sim_num
        ntfz = bodeplot(NTFz_sim_arr(:, :, d)); % stops around Fs/2
        setoptions(ntfz, 'FreqUnits', 'Hz');
    end
    hold off
    legend(legendCell);
    title(sprintf("Simulink NTF(z) vs. %s", xlabel_name));
    
    figure()
    hold on
    hold on
    title(sprintf('Impulse Response vs. %s', xlabel_name));
    scatter(tout, tran_arr, 'filled');
    scatter(tout, ut, 'filled');
    legend([legendCell, 'Impulse']);
    hold off
    xlabel('Time (s)');
    ylabel('Simulink')
    hold off
    
    figure()
    title(sprintf("AC Model STF(f) vs. %s", xlabel_name));
    hold on
    plot(f./Fs, 20*log10(abs(STFf_c2d_arr)));
    legend(legendCell);
    xlabel('Normalized Frequency (f/fs)')
    ylabel('|STF(f)| (dB)')
    hold off
    
    figure()
    title(sprintf("Simulink STF(f) vs. %s", xlabel_name));
    hold on
    plot(f./Fs, 20*log10(abs(STFf_sim_arr)));
    legend(legendCell);
    xlabel('Normalized Frequency (f/fs)')
    ylabel('|STF(f)| (dB)')
    hold off

    figure()
    hold on
    title("Arx Fit")
    c = linspace(1,10,length(array));
    scatter(array, fit_arr, 40, c, 'filled');
    xlabel(xlabel_name);
    ylabel("Fit Goodness (%)");
    grid on
    hold off
end