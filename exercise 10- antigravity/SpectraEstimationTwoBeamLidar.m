% -----------------------------
% Script: Estimates the spectra of a two Beam Lidar,
% Exercise 10 of Master Course 
% "Controller Design for Wind Turbines and Wind Farms"
% ----------------------------------
%% 1. Initialization 
clearvars;close all;clc;

%% 2. Simulate lidar
% Generate a turbulent wind field using TurbSim
OutputFile = 'TurbSim2a.wnd';
if ~exist(OutputFile,'file') % only run TurbSim if out file does not exist
    dos('TurbSim_x64.exe TurbSim2a.inp');
end

% Read the wind field into Matlab with readBLgrid.m
[velocity, y, z, nz, ny, dz, dy, dt, zHub, z1, SummVars] = readBLgrid(OutputFile);

% extract values from Summary Variables
URef        = SummVars(3);

% time vector
T           = size(velocity,1)*dt;
t         	= [0:dt:T-dt];

% coordinates in Wind-Coordinate System
x_1         = -80;
x_2         = -80;
y_1         = 20;
y_2         = -20;
z_1         = 0;
z_2         = 0;

% backscattered laser vector
f_1         = norm([x_1 y_1 z_1]);
f_2         = norm([x_2 y_2 z_2]);
x_n_1       = -x_1/f_1;
x_n_2       = -x_2/f_2;
y_n_1       = -y_1/f_1;
y_n_2       = -y_2/f_2;
z_n_1       = -z_1/f_1;
z_n_2       = -z_2/f_2;

% extract wind from wind field
idx_y_1   	= y_1==y;
idx_z_1    	= z_1==y;
u_1      	= velocity(:,1,idx_y_1,idx_z_1);
v_1       	= velocity(:,2,idx_y_1,idx_z_1);
w_1      	= velocity(:,3,idx_y_1,idx_z_1);
idx_y_2    	= y_2==y;
idx_z_2   	= z_2==y;
u_2      	= velocity(:,1,idx_y_2,idx_z_2);
v_2      	= velocity(:,2,idx_y_2,idx_z_2);
w_2       	= velocity(:,3,idx_y_2,idx_z_2);

% calculate line-of-sight wind speeds
v_los_1   	= u_1*x_n_1+v_1*y_n_1+w_1*z_n_1; 
v_los_2   	= u_2*x_n_2+v_2*y_n_2+w_2*z_n_2;

%% 3. Reconstruction
% estimation of u component
u_1_est     = v_los_1/x_n_1;
u_2_est     = v_los_2/x_n_2;

% estimation of rotor-effective wind speed
v_0L        = 1/2*(u_1_est+u_2_est);

%% 4. Estimation of Spectrum from Data
signal               	= detrend(v_0L,'constant');
nBlocks                 = 16;
nOverlap                = [];   % default: nDataPerBlock/2;
SamplingFrequency       = 1/dt;
nDataPerBlock           = floor(size(signal,1)/nBlocks/2)*2; % should be even
nFFT                    = 2^nextpow2(nDataPerBlock);
vWindow                 = hamming(nDataPerBlock);

[S_LL_est,f_est]        = pwelch(signal,vWindow,nOverlap,nFFT,SamplingFrequency); 

%% 5. Definition of the Kaimal spectrum

% frequency
f_max       = 1/2*1/dt;
f_min       = 1/T;
df          = f_min;
f           = [f_min:df:f_max];

% from [IEC 61400-1 third edition 2005-08 Wind turbines - Part 1: Design requirements 2005]
L_1         = 8.1   *42;
L_2         = 2.7   *42;
L_3         = 0.66  *42;
sigma_1     = 0.16*(0.75*URef+5.6);
sigma_2     = sigma_1*0.8;
sigma_3     = sigma_1*0.5;

% Spectra
S_uu        = (4*L_1/URef./((1+6*f*L_1/URef).^(5/3))*sigma_1^2);
S_vv        = (4*L_2/URef./((1+6*f*L_2/URef).^(5/3))*sigma_2^2);
S_ww        = (4*L_3/URef./((1+6*f*L_3/URef).^(5/3))*sigma_3^2);

% Coherence
Distance    = sqrt((y_1-y_2)^2+(z_1-z_2)^2); % distance in y-z plane
kappa       = 12*((f/URef).^2+(0.12/L_1).^2).^0.5;
gamma_uu    = exp(-kappa.*Distance); % coherence between point 1 and 2 in u

%% 6. Analytic spectrum of rotor effective wind speed estimate
S_LL        = (1+gamma_uu)/2.*S_uu + 1/2*(y_n_1/x_n_1)^2*S_vv + 1/2*(z_n_1/x_n_1)^2*S_ww;

%% 7. Analytic spectrum of rotor effective wind speed
R                   = 63;
[Y,Z]               = meshgrid(-64:4:64,-64:4:64);
DistanceToHub       = (Y(:).^2+Z(:).^2).^0.5;
nPoint              = length(DistanceToHub);
IsInRotorDisc       = DistanceToHub<=R;
nPointInRotorDisc   = sum(IsInRotorDisc);

% loop over ...
SUM_gamma_uu       	= zeros(size(f));       % allocation
for iPoint=1:1:nPoint                       % ... all iPoints
    if IsInRotorDisc(iPoint)
        for jPoint=1:1:nPoint               % ... all jPoints
            if IsInRotorDisc(jPoint)
                Distance        = ((Y(jPoint)-Y(iPoint))^2+(Z(jPoint)-Z(iPoint))^2)^0.5;
                SUM_gamma_uu    = SUM_gamma_uu + exp(-kappa.*Distance);
            end
        end
     end
end

% spectra rotor-effective wind speed
S_RR                = SUM_gamma_uu.*S_uu/nPointInRotorDisc^2;

%% 8. Analytic cross-spectrum 
% cross-spectra rotor-effective wind speed and its lidar estimate
SUM_gamma_RL        = zeros(size(f));       % allocation
for iPoint=1:1:nPoint
    if IsInRotorDisc(iPoint)
        Distance_1   = sqrt((Y(iPoint)-y_1)^2 + (Z(iPoint)-z_1)^2);
        Distance_2   = sqrt((Y(iPoint)-y_2)^2 + (Z(iPoint)-z_2)^2);
        SUM_gamma_RL = SUM_gamma_RL + exp(-kappa.*Distance_1) + exp(-kappa.*Distance_2);
    end
end
S_RL                = SUM_gamma_RL.*S_uu / (2 * nPointInRotorDisc);

%% 9. Coherence
gamma_Sq_RL         = abs(S_RL).^2 ./ (S_RR .* S_LL);
k                   = 2*pi*f/URef;
MCB                 = interp1(gamma_Sq_RL, k, 0.5);
SDES                = 2*pi/MCB;

%% 10. Filter design and buffer time
% transfer function from lidar estimate to rotor-effective wind speed
G_RL                = abs(S_RL)./S_LL;

% cutoff frequency of a first-order low pass: -3 dB compared to low-frequency value
f_cutoff            = interp1(G_RL, f, G_RL(1)/sqrt(2));

% buffer time
ScanTime            = 1;                % [s]
ActuatorTime        = 0.4;              % [s]
PreviewTime         = abs(x_1)/URef;    % [s]
tau                 = 1/(2*pi*f_cutoff);
T_buffer            = PreviewTime - 1/2*ScanTime - ActuatorTime - tau;

%% 11. Plots
% time
figure('Name','Time')
hold all; grid on; box on
plot(t,v_los_1,'.-')
plot(t,v_los_2,'.-')
plot(t,v_0L,'.-')
xlim([0 30])
xlabel('time [s]')
ylabel('wind speeds [m/s]')
legend('v_{los,1}','v_{los,2}','v_{0L}')

% frequency
figure('Name','Spectra')
hold all; grid on; box on
plot(f_est,S_LL_est)
plot(f,S_LL)
plot(f,S_uu)
plot(f,S_RR)
xlim([1e-3 1e0])
set(gca,'xScale','log')
set(gca,'yScale','log')
xlabel('frequency [Hz]')
ylabel('spectra [(m/s)^2/Hz]')
legend('S_{LL,est}','S_{LL}','S_{uu}','S_{RR}')

% coherence
figure('Name','Coherence')
hold all; grid on; box on
plot(k,gamma_Sq_RL)
plot([1e-3 1e0],[0.5 0.5])
plot(MCB,0.5,'o')
xlim([1e-3 1e0])
set(gca,'xScale','log')
xlabel('wavenumber [rad/m]')
ylabel('coherence [-]')

% transfer function
figure('Name','TransferFunction')
hold all; grid on; box on
plot(f,20*log10(G_RL))
plot(f,20*log10(G_RL(1))+20*log10(abs(1./(1+1i*f/f_cutoff))))
plot(f_cutoff,20*log10(G_RL(1)/sqrt(2)),'o')
xlim([1e-3 1e0])
ylim([-40 5])
set(gca,'xScale','log')
xlabel('frequency [Hz]')
ylabel('magnitude [dB]')
legend('|G_{RL}|','first-order low pass','f_{cutoff}')