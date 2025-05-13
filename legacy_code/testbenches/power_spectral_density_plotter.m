% 5/21/2024
% testing my flicker noise model
% run Simulink simulation for model 'noise_spectrum_test' manually first

fs = 1e6; dt = 1/fs;
t_out = out.noise_out.Time;
noise_out = out.noise_out.Data;
noisy = out.noisy.Data;
noiseless = out.noiseless.Data;

% code from MATLAB documentation
N = length(t_out);
freq = 0:fs/length(noise_out):fs/2;

noise_dft = fft(noise_out);
noise_dft = noise_dft(1:N/2+1);
nsdx = (1/(fs*N)) * abs(noise_dft).^2;
nsdx(2:end-1) = 2*nsdx(2:end-1);

noisy_dft = fft(noisy);
noisy_dft = noisy_dft(1:N/2+1);
noisy_dx = (1/(fs*N)) * abs(noisy_dft).^2;
noisy_dx(2:end-1) = 2*noisy_dx(2:end-1);

noiseless_dft = fft(noiseless);
noiseless_dft = noiseless_dft(1:N/2+1);
noiseless_dx = (1/(fs*N)) * abs(noiseless_dft).^2;
noiseless_dx(2:end-1) = 2*noiseless_dx(2:end-1);

figure();
hold on;
plot(log10(freq), pow2db(noisy_dx));
plot(log10(freq), pow2db(noiseless_dx));
plot(log10(freq), pow2db(nsdx));
legend("Noise + Signal", "Signal Only", "Noise Only");
grid on
title("Spectral Density");
xlabel("Log Frequency (Hz)");
ylabel("Power/Frequency (dB/Hz)");
yticks([-200:10:200]);
ylim([-100 30]);
xlim([0 5]);
hold off;

figure();
plot(out.noise_out.Time, noise_out);
