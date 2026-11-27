function [fig, ax] = draw_campus_map(map, ax)
%   캠퍼스 지도(건물·길)를 그린다. 
%   축 단위는 m (지도 중심 = 0).
%
%   map = load_campus_map('campus.geojson');
%   [fig, ax] = draw_campus_map(map);          % 새 창에 그린다
%   draw_campus_map(map, subplot(3, 3, 1:6));  % 이미 있는 축에 그린다
%   [x, y] = latlon_to_xy(map, lat, lon);  plot(ax, x, y, 'r.')     % 위에 점을 더 그린다

    bg = [0.97 0.96 0.94];
    edge = [0.54 0.50 0.43];

    if nargin < 2 || isempty(ax)
        fig = figure('Name', 'Campus GPS', 'NumberTitle', 'off', 'Color', 'w');
        ax = axes('Parent', fig);
    else
        fig = ancestor(ax, 'figure');
    end
    set(ax, 'Color', bg, 'Box', 'on', 'FontName', koreanFont());
    hold(ax, 'on');

    [x, y] = joinLines(map, map.roads);
    plot(ax, x, y, '-', 'Color', 'w', 'LineWidth', 3.5);
    plot(ax, x, y, '-', 'Color', [0.81 0.81 0.81], 'LineWidth', 0.6);
    [x, y] = joinLines(map, map.walks);
    plot(ax, x, y, '--', 'Color', [0.69 0.56 0.42], 'LineWidth', 0.8);

    drawPolygons(ax, map, map.buildings, [0.85 0.81 0.75], edge);
    drawPolygons(ax, map, map.holes, bg, edge);

    for k = 1:numel(map.labels)
        [x, y] = latlon_to_xy(map, map.labels(k).lat, map.labels(k).lon);
        text(ax, x, y, map.labels(k).name, 'FontName', koreanFont(), 'FontSize', 7, ...
             'Color', [0.23 0.20 0.15], 'HorizontalAlignment', 'center', 'Clipping', 'on');
    end

    [x0, y0] = latlon_to_xy(map, map.bbox(2), map.bbox(1));
    [x1, y1] = latlon_to_xy(map, map.bbox(4), map.bbox(3));
    axis(ax, 'equal');
    xlim(ax, [x0 x1]);
    ylim(ax, [y0 y1]);
    xlabel(ax, 'East (m)');
    ylabel(ax, 'North (m)');
    text(ax, 0.995, 0.005, 'Map data (c) OpenStreetMap contributors', 'Units', 'normalized', ...
         'HorizontalAlignment', 'right', 'VerticalAlignment', 'bottom', ...
         'FontSize', 7, 'Color', [0.33 0.33 0.33]);
end


function [x, y] = joinLines(map, lines)
    x = [];
    y = [];
    for k = 1:numel(lines)
        [lx, ly] = latlon_to_xy(map, lines{k}(:, 2), lines{k}(:, 1));
        x = [x; lx; NaN];
        y = [y; ly; NaN];
    end
end


function drawPolygons(ax, map, rings, faceColor, edgeColor)
    if isempty(rings)
        return
    end
    n = cellfun(@(r) size(r, 1), rings);
    V = zeros(sum(n), 2);
    F = NaN(numel(rings), max(n));
    k = 0;
    for i = 1:numel(rings)
        [x, y] = latlon_to_xy(map, rings{i}(:, 2), rings{i}(:, 1));
        V(k + 1:k + n(i), :) = [x y];
        F(i, 1:n(i)) = k + 1:k + n(i);
        k = k + n(i);
    end
    patch('Parent', ax, 'Faces', F, 'Vertices', V, 'FaceColor', faceColor, ...
          'EdgeColor', edgeColor, 'LineWidth', 0.5);
end


function name = koreanFont()
    persistent cached
    if ~isempty(cached)
        name = cached;
        return
    end
    name = get(groot, 'DefaultTextFontName');
    try
        fonts = listfonts;
        for c = {'Malgun Gothic', '맑은 고딕', 'NanumGothic', 'Noto Sans CJK KR', 'AppleGothic'}
            if any(strcmpi(fonts, c{1}))
                name = c{1};
                break
            end
        end
    catch
    end
    cached = name;
end
