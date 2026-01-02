% 12.5.2025
% Compute equations for Gm and Rout for self-biased differential amplifier
% small signal model.
syms gm12 gm34 gm5 gm6 ro12 ro34 ro5 ro6
syms vid vout vx1 vx2 vx4 iout
syms Gm Rout

% solve for Gm: vout --> 0
% kcl_1 = gm6*vx2 + vx1/ro6 + gm34*(vx1 - vid/2) + (vx1 - vx2)/ro34 + vx1/ro34 + gm34*(vx1 + vid/2) == 0;
% kcl_2 = -gm34*(vx1 - vid/2) + (vx2 - vx1)/ro34 + (vx2 - vx4)/ro12 + gm12*(vid/2 - vx4) == 0;
% kcl_3 = -vx1/ro34 - gm34*(vx1 + vid/2) - vx4/ro12 + gm12*(-vid/2 - vx4) == iout;
% kcl_4 = gm6*vx2 + vx1/ro6 == gm5*vx2 + vx4/ro5;

% ignore ro's for Gm calculation
% kcl_1 = gm6*vx2 + gm34*(vx1 - vid/2) + gm34*(vx1 + vid/2) == 0;
% kcl_2 = -gm34*(vx1 - vid/2) + gm12*(vid/2 - vx4) == 0;
% kcl_3 = -gm34*(vx1 + vid/2) + gm12*(-vid/2 - vx4) == iout;
% kcl_4 = gm6*vx2 == gm5*vx2;

% solve for Rout: vp and vm --> 0
kcl_1 = gm6*vx2 + vx1/ro6 + gm34*vx1 + (vx1 - vx2)/ro34 + (vx1 - vout)/ro34 + gm34*vx1 == 0;
kcl_2 = -gm34*vx1 + (vx2 - vx1)/ro34 + (vx2 - vx4)/ro12 - gm12*vx4 == 0;
kcl_3 = (vout - vx1)/ro34 - gm34*vx1 + (vout - vx4)/ro12 - gm12*vx4 == iout;
kcl_4 = gm6*vx2 + vx1/ro6 == gm5*vx2 + vx4/ro5;

% solve
Svx1 = solve(kcl_1, vx1);
Svx4 = solve(kcl_3, vx4);
Svx4 = subs(Svx4, vx1, Svx1);
kcl_4 = subs(kcl_4, vx1, Svx1);
kcl_4 = subs(kcl_4, vx4, Svx4);
Svx2 = solve(kcl_4, vx2);
kcl_2 = subs(kcl_2, vx1, Svx1);
kcl_2 = subs(kcl_2, vx4, Svx4);
kcl_2 = subs(kcl_2, vx2, Svx2);
Siout = solve(kcl_2, vout);

% simplify Rout
Siout = subs(Siout, ro34 + gm12*ro12*ro34, gm12*ro12*ro34);
Siout = subs(Siout, 2*ro6 + ro34 + 2*gm34*ro6*ro34, 2*gm34*ro6*ro34);
Siout = subs(Siout, ro6 - gm6*ro6*ro34, -gm6*ro6*ro34);
Siout = subs(Siout, gm6*ro12/2/gm34 + gm6*ro12*ro34/2, gm6*ro12*ro34/2);
Siout = subs(Siout, 1/2/gm34/ro6/ro34 - (ro12/2 + ro34 - ro12/2/gm34/ro34)/gm12/ro5/ro12/ro34, -(ro12/2 + ro34 - ro12/2/gm34/ro34)/gm12/ro5/ro12/ro34);
Siout = subs(Siout, gm5 - gm6 + gm6/2/gm12/ro5 + gm6/2/gm34/ro6, gm5 - gm6);
Siout = subs(Siout, iout*ro6/(gm12*ro5*(gm5 - gm6)) - gm6*iout*ro6*ro34/(gm12*ro5*(gm5 - gm6)), -gm6*iout*ro6*ro34/(gm12*ro5*(gm5 - gm6)));
Siout = subs(Siout, ro12/2 - ro12/2/gm34/ro34, ro12/2);
Siout = subs(Siout, -ro12*(ro6 + gm6*ro6*(ro12/2 + ro34)/gm12/ro5/ro12/(gm5 - gm6) - ro6*(ro12/2 + ro34)/gm12/ro5/ro12/ro34/(gm5 - gm6))/2/ro6 - ro12*(ro6 + gm6*ro6*(ro12/2 + ro34)/gm12/ro5/ro12/(gm5 - gm6) - ro6*(ro12/2 + ro34)/gm12/ro5/ro12/ro34/(gm5 - gm6))/2/gm34/ro6/ro34, ...
    -ro12*(ro6 + gm6*ro6*(ro12/2 + ro34)/gm12/ro5/ro12/(gm5 - gm6) - ro6*(ro12/2 + ro34)/gm12/ro5/ro12/ro34/(gm5 - gm6))/2/ro6)
pretty(Siout)
