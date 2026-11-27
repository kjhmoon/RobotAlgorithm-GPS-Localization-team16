% -------------------------------------------------------------------------------------------
% [과제] 칼만 필터 식을 코드로 옮기기
%   칼만 필터 부분의 빈칸 #1 ~ #5 (____)를 채운다. 각 빈칸 바로 위 주석에 있는 식
%   * 수업에서 알고리즘 및 수식으로 배웠던 것을 코드로 작성해보는 시간
%   ** 빈칸을 다 채우기 전에는 실행되지 않음
%
% [파라미터 소개]
%     그림 기호          코드 변수        뜻
%     x̂_k, x̂_{k-1}       x_hat          추정값 (4×1) // [x; y; vx; vy]
%     x̂_k^-              x_hat_minus    예측 추정값 (4×1)
%     P_k, P_{k-1}       P              오차 공분산 (4×4)
%     P_k^-              P_minus        예측 오차 공분산 (4×4)
%     K_k                K              칼만 이득 (4×2)
%     z_k                z              센서 값 (2×1) // [x; y]
%     A                  A              상태 전이 행렬 (4×4)
%     Q                  Q              시스템 노이즈 공분산 (4×4)
%     R                  R              센서 노이즈 공분산 (2×2)
%     H                  H              관측 행렬 (2×4)
%
%   * MATLAB에서 A^T는 A', (M)^{-1}은 inv(M)로 쓴다.
% -------------------------------------------------------------------------------------------

clear all; close all; clc;
fprintf('실행 파일: %s\n', which('main'));

port     = 'COM5';                          % 아두이노 IDE에서 확인 가능
srcDir   = fileparts(mfilename('fullpath'));            % 이 파일이 있는 폴더 (상대 위치 기준)
mapFile  = fullfile(srcDir, 'campus.geojson');
viewSize = 200;
logFile  = '';                              % csv 파일 명 지정 (예: 'star_log.csv' -> 이 폴더에 저장)
if ~isempty(logFile)
    logFile = fullfile(srcDir, logFile);
end

sampleTime = 1;                             % 데이터 획득 주기(sec). 최솟값: 1

H = [1 0 0 0;                               % 관측 행렬 H
     0 1 0 0];

sensor_Std   = 3.0;                             % 센서 노이즈 표준편차
R = sensor_Std^2 * eye(2);                      % 센서 잡음 공분산 R


% 1) 화면: 지도
map = load_campus_map(mapFile);
scr = get(0, 'ScreenSize'); 
h = min(800, scr(4) - 110);
w = min(h, scr(3) - 40);
fig = figure('Name', 'GPS Kalman Filter', 'NumberTitle', 'off', 'Color', 'w', ...
             'Position', [20, 60, w, h]);
ax = axes('Parent', fig);
draw_campus_map(map, ax);
refLine = plot(ax, NaN, NaN, '-', 'Color', [0.25 0.25 0.25], 'LineWidth', 1);
kfLine  = plot(ax, NaN, NaN, '-', 'Color', [0.89 0.10 0.11], 'LineWidth', 1.5);
kfArea  = plot(ax, NaN, NaN, '-', 'Color', [0.89 0.10 0.11], 'LineWidth', 1);
sensorDots = plot(ax, NaN, NaN, '.', 'Color', [0.12 0.47 0.71], 'MarkerSize', 10);
kfHere  = plot(ax, NaN, NaN, 'o', 'MarkerSize', 10, 'LineWidth', 2, ... 
               'Color', [0.89 0.10 0.11]);
legend(ax, [refLine sensorDots kfLine kfArea], ...
       {'원래 GPS (기준)', '센서 (잡음 추가)', 'Kalman', '95% 범위'}, ...
       'Location', 'northwest', 'FontName', get(ax, 'FontName'));
title(ax, sprintf('%s 연결 중...', port));
drawnow;


% 2) sampleTime초마다 GPS를 읽고: 잡음 추가 -> 칼만 필터 -> 지도
gps = GpsLLA(port);
x_hat = [];
history = zeros(0, 9);  %   1, 2열: 원래 GPS 위치 x, y           gpsRef
                        %   3, 4열: 센서 값 x, y                 z
                        %   5, 6열: 칼만 추정 위치 x, y          x_hat(1), x_hat(2)
                        %      7열: 센서 오차                    z와 gpsRef 사이의 거리
                        %      8열: 칼만 추정 오차               추정 위치와 gpsRef 사이의 거리
                        %      9열: 추정 위치의 표준편차          sqrt((P(1,1) + P(2,2)) / 2)
                        
sampleTime = max(1, round(sampleTime));
tLast = tic;
noiseStd = 2.5;

while ishandle(fig)
    while ishandle(fig) && toc(tLast) < sampleTime - 0.5
        pause(0.05);
    end
    if ~ishandle(fig)
        break
    end
    while ~isempty(gps.readLine(0))
    end
    lla = gps.read(2);                      % [위도 경도 고도].
    if ~ishandle(fig)
        break
    end
    dt = toc(tLast);
    tLast = tic;

    hasFix = ~isempty(lla) && ~any(isnan(lla));
    gpsRef = [NaN; NaN];
    z = [NaN; NaN];
    if hasFix
        [gpsRef(1), gpsRef(2)] = latlon_to_xy(map, lla(1), lla(2));
        z = gpsRef + noiseStd * randn(2, 1);
    end

    % ======================= 칼만 필터 (Fill Your Codes) =======================
    if isempty(x_hat)
        if ~hasFix
            if isempty(lla)
                msg = '아두이노에서 값이 오지 않습니다. 스케치와 포트를 확인하세요.';
            else
                msg = '아직 위치를 잡지 못했습니다.';
            end
            title(ax, sprintf('%s   %s', datestr(now, 'HH:MM:SS'), msg));
            drawnow;
            continue
        end
        % 0. 초기값 설정: x̂_0, P_0
        x_hat = [z; 0; 0];
        P = diag([sensor_Std^2, sensor_Std^2, 1, 1]);
    else
        A = [1 0 dt 0;                              % 상태 전이 행렬 A: 등속 모델(위치 = 위치 + 속도 * dt)
             0 1 0 dt;
             0 0 1  0;
             0 0 0  1];

        system_Std   = 0.5;                         % 시스템 노이즈 표준편차
        G = [dt^2 / 2, 0;
             0, dt^2 / 2;
             dt, 0;
             0, dt];
        Q = G * G' * system_Std^2;                  % 시스템 노이즈 공분산


        % I. 추정값과 오차 공분산 예측
        %   x̂_k^- = A x̂_{k-1}
        x_hat_minus = A * x_hat;                    % #1
        %   P_k^- = A P_{k-1} A^T + Q
        P_minus = A * P * A' + Q;                   % #2

        if hasFix                                   % 센서 값 z_k가 있을 때만 II ~ IV
            % II. 칼만 이득 계산
            %   K_k = P_k^- H^T (H P_k^- H^T + R)^{-1}
            K = P_minus * H' * inv(H * P_minus * H' + R);   % #3

            % III. 추정값 계산
            %   x̂_k = x̂_k^- + K_k (z_k - H x̂_k^-)
            x_hat = x_hat_minus + K * (z - H * x_hat_minus);  % #4

            % IV. 오차 공분산 계산
            %   P_k = P_k^- - K_k H P_k^-
            P = P_minus - K * H * P_minus;          % #5
        else                                        % 센서 값이 없으면 예측값을 그대로 쓴다
            x_hat = x_hat_minus;
            P = P_minus;
        end
    end
    % ==============================================================================

    % history 기록
    x = x_hat(1);
    y = x_hat(2);
    Pxy = (P(1:2, 1:2) + P(1:2, 1:2)') / 2;
    sd = sqrt(trace(Pxy) / 2);
    history(end + 1, :) = [gpsRef', z', x, y, norm(z - gpsRef), norm([x; y] - gpsRef), sd];

    % 지도
    set(refLine,    'XData', history(:, 1), 'YData', history(:, 2));
    set(sensorDots, 'XData', history(:, 3), 'YData', history(:, 4));
    set(kfLine,     'XData', history(:, 5), 'YData', history(:, 6));
    set(kfHere,     'XData', x, 'YData', y);
    [V, D] = eig(Pxy);
    t = linspace(0, 2 * pi, 60);
    e = V * sqrt(max(D, 0)) * [cos(t); sin(t)] * sqrt(5.991);
    set(kfArea, 'XData', x + e(1, :), 'YData', y + e(2, :));
    xlim(ax, x + [-1 1] * viewSize / 2);
    ylim(ax, y + [-1 1] * viewSize / 2);

    % 제목: 원래 GPS와의 거리 (지금 / 지금까지 RMSE)
    ok = ~isnan(history(:, 7));
    rmseSensor = sqrt(mean(history(ok, 7) .^ 2));
    rmseKalman = sqrt(mean(history(ok, 8) .^ 2));
    if hasFix
        line2 = sprintf('원래 GPS와 거리: 센서 %.1f m, Kalman %.1f m   (RMSE 센서 %.1f m, Kalman %.1f m)', ...
                        history(end, 7), history(end, 8), rmseSensor, rmseKalman);
    else
        line2 = sprintf('GPS 위치 없음, 예측만   (RMSE 센서 %.1f m, Kalman %.1f m)', rmseSensor, rmseKalman);
    end
    [latK, lonK] = xy_to_latlon(map, x, y);
    line1 = sprintf('%s   추정 위도 %.7f  경도 %.7f  (±%.1f m)   잡음 %.1f m, %d초마다', ...
                    datestr(now, 'HH:MM:SS'), latK, lonK, sd, noiseStd, sampleTime);
    title(ax, {line1, line2});

    if ~isempty(logFile)
        isNew = ~exist(logFile, 'file');
        fid = fopen(logFile, 'a');
        if isNew
            fprintf(fid, 'time,gps_lat,gps_lon,altitude,sensor_lat,sensor_lon,kf_lat,kf_lon,kf_std_m\n');
        end
        a = [NaN NaN NaN];
        latZ = NaN;
        lonZ = NaN;
        if hasFix
            a = lla;
            [latZ, lonZ] = xy_to_latlon(map, z(1), z(2));
        end
        fprintf(fid, '%s,%.7f,%.7f,%.2f,%.7f,%.7f,%.7f,%.7f,%.2f\n', datestr(now, 'HH:MM:SS'), ...
                a(1), a(2), a(3), latZ, lonZ, latK, lonK, sd);
        fclose(fid);
    end

    drawnow;
end

clear gps
