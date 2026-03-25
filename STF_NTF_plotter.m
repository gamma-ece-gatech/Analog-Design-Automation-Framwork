% Plotting the effects of non-ideal integrators on the STF & NTF
s = tf('s');
A = 1000; % integrator gain
BW = 100; % integrator BW
ideal_ntf = 1 - exp(-s);
ideal_stf = ideal_ntf/s;

figure()
b = bodeplot(ideal_stf, ideal_ntf, {(0.1*2*pi), ((10)*2*pi)});
setoptions(b, 'FreqUnits', 'Hz');
legend("STF", "NTF")