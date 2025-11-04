s = tf('s');
ideal_tf = 10e12/s;
real_tf = 1000/(s/(2*pi*10e6) + 1);

s = logspace(1, 9);
slog = log10(s);
w = s*2*pi;
[real_mag, real_phase, ~] = bode(real_tf, w);
[ideal_mag, ideal_phase, ~] = bode(ideal_tf, w);
ideal_mag = 20.*log10(ideal_mag);

% plot the comparison
figure()
title("Real vs. Ideal Integrator")
hold on
yyaxis left
plot(slog, squeeze(ideal_mag));
plot(slog, squeeze(real_mag));
ylim([0, 225]);
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, squeeze(ideal_phase));
plot(slog, squeeze(real_phase));
ylabel("Phase (deg)");
ylim([-100, 0]);
xlabel("Log Frequency (Hz)");
legend('Ideal Gain', 'Real Gain', 'Ideal Phase', 'Real Phase');
hold off