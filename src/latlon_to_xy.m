function [x, y] = latlon_to_xy(map, lat, lon)
%   위도·경도를 지도 좌표계 (x, y)로 바꾼다.
%
%   [x, y] = latlon_to_xy(map, 37.2831872, 127.8999338)    % -> x = -474.6, y = 365.9
%

    a  = 6378137.0;
    e2 = 6.69437999014e-3;
    s = sind(map.lat0);
    w = sqrt(1 - e2 * s^2);
    northPerDeg = pi / 180 * a * (1 - e2) / w^3;
    eastPerDeg  = pi / 180 * a / w * cosd(map.lat0);

    x = (lon - map.lon0) * eastPerDeg;
    y = (lat - map.lat0) * northPerDeg;
end
