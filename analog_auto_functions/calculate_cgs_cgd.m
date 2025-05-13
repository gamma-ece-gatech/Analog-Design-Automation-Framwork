function [cgs, cgd] = calculate_cgs_cgd(W, L, cgso, tox)
    % This is a function that mimics the calculation for cgs & cgd
    % for the 180nm bsim3v3 model of a particular transistor.

    % Inputs:
    %   W: channel width of transistor
    %   L: channel length of transistor
    %   cgso: overlap capacitance per unit channel length
    %   tox: oxide thickness

    % Outputs:
    %   cgs: gate-source capacitance, assuming transistor is in saturation
    %   cgd: gate-drain capacitance, assuming transistor is in saturation

    % technology constants
    epsilon0 = 8.854e-12;
    epsilonr = 3.9;
    Cox = epsilon0*epsilonr/tox; % F/m^2
    
    % assume saturation regime
    % using 50/50 charge part model:
    cgd = cgso.*L; % COL
    cgs = cgd + (2/3)*Cox*W*L; % COL + (2/3)*CCH
end