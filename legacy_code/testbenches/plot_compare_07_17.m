% open textfile and extract strings
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump";

if 1
    %% comparison of output impedances
    net = "gain_vin_to_vout_mag";
    fid1 = fopen(fullfile(dump, net + ".txt"));
    C1 = textscan(fid1, '%s %s', 'headerlines', 2);
    % C: frequency (Hz)     output impedance (dB Ohms)
    fclose(fid1);
    
    % fid2 = fopen(fullfile(dump, net + "_graph.txt"));
    % C2 = textscan(fid2, '%s %s');
    % % C: frequency (Hz)     output impedance (dB Ohms)
    % fclose(fid2);
    
    fid3 = fopen(fullfile(dump, "schematic_" + net + ".txt"));
    C3 = textscan(fid3, '%s %s');
    % C: frequency (Hz)     output impedance (dB Ohms)
    fclose(fid3);
    
    f_C1 = C1{1}; o_C1 = C1{2};
    % f_C2 = C2{1}; o_C2 = C2{2};
    f_C3 = C3{1}; o_C3 = C3{2};
    
    num_matrix = size(f_C1);
    num = num_matrix(1);
    
    freq1 = zeros(num, 1); freq2 = freq1;
    z1 = zeros(num, 1); z2 = z1;
    
    for i = 1:1:num
        % convert spectre string to number
        freq1(i) = spectre2num(f_C1{i});
        z1(i) = spectre2num(o_C1{i});
    
        % convert string to number
        % freq2(i) = str2double(f_C2{i}); 
        % z2(i) = str2double(o_C2{i});
    end
    
    % schematic may have different size
    num_matrix_3 = size(f_C3);
    num3 = num_matrix_3(1);
    
    freq3 = zeros(num3, 1);
    z3 = zeros(num3, 1);
    
    for j = 1:1:num3
        % convert string to number
        freq3(j) = str2double(f_C3{j}); 
        z3(j) = str2double(o_C3{j});
    end
    
    figure();
    hold on
    plot(log10(freq1), z1);
    % plot(log10(freq2), z2);
    plot(log10(freq3), z3);
    legend("Netlist Simulation", "Schematic Simulation");
    xlabel("Log Frequency (Hz)");
    ylabel("Gain (dB)");
    title("Netlist vs. Schematic Gain Magnitude");
    hold off
else
    %% comparisons of gain
    fid1 = fopen(fullfile(dump, "dB_Av_gain.txt"));
    C1 = textscan(fid1, '%s %s %s');
    % C: frequency (Hz)     phase (deg)     gain (dB)
    fclose(fid1);
    
    fid2 = fopen(fullfile(dump, "dB_Av_gain_schematic.txt"));
    C2 = textscan(fid2, '%s %s %s');
    % C: frequency (Hz)     phase (deg)     gain (dB)
    fclose(fid2);
    
    f_C1 = C1{1}; ph_C1 = C1{2}; Av_C1 = C1{3};
    f_C2 = C2{1}; ph_C2 = C2{2}; Av_C2 = C2{3};
    
    num_matrix = size(f_C1);
    num = num_matrix(1);
    
    freq1 = zeros(num, 1);
    ph1 = zeros(num, 1);
    Av1 = zeros(num, 1);
    
    for i = 1:1:num
        % convert string to number
        freq1(i) = str2double(f_C1{i}); 
        ph1(i) = str2double(ph_C1{i});
        Av1(i) = str2double(Av_C1{i});
    end
    
    % schematic may have different size
    num_matrix_2 = size(f_C2);
    num2 = num_matrix_2(1);
    
    freq2 = zeros(num2, 1);
    ph2 = zeros(num2, 1);
    Av2 = zeros(num2, 1);
    
    for j = 1:1:num2
        % convert string to number
        freq2(j) = str2double(f_C2{j}); 
        ph2(j) = str2double(ph_C2{j});
        Av2(j) = str2double(Av_C2{j});
    end
    
    figure();
    hold on
    plot(log10(freq1), ph1);
    plot(log10(freq2), ph2);
    title('Netlist vs. Schematic OTA Phase');
    legend("Netlist Simulation", "Schematic Simulation");
    xlabel("Log Frequency (Hz)");
    ylabel("Phase (deg)");
    hold off

    figure();
    hold on
    plot(log10(freq1), Av1);
    plot(log10(freq2), Av2);
    title('Netlist vs. Schematic OTA Gain');
    legend("Netlist Simulation", "Schematic Simulation");
    xlabel("Log Frequency (Hz)");
    ylabel("Av Gain (dB)");
    hold off
end