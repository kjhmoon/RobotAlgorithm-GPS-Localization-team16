function [lat, lon] = xy_to_latlon(map, x, y)
%  지도 좌표계 (x, y)를 위도·경도로 바꾼다. latlon_to_xy의 반대.

    a  = 6378137.0;
    e2 = 6.69437999014e-3; 
    s = sind(map.lat0);
    w = sqrt(1 - e2 * s^2);
    northPerDeg = pi / 180 * a * (1 - e2) / w^3;
    eastPerDeg  = pi / 180 * a / w * cosd(map.lat0);

    lat = map.lat0 + y / northPerDeg;
    lon = map.lon0 + x / eastPerDeg;
end
