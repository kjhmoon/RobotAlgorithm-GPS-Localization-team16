function map = load_campus_map(file)
%   campus.geojson(건물·길)을 읽어 그리기 좋은 형태로 바꾼다.
%
%   map = load_campus_map('campus.geojson')
%
%   map.buildings      건물 외곽선. cell, 각 원소는 [경도 위도] N×2
%   map.holes          건물 안뜰 (외곽선 안의 빈 곳)
%   map.roads          차도. cell, 각 원소는 [경도 위도] N×2
%   map.walks          보행로·계단
%   map.labels         이름 있는 건물: name, lon, lat
%   map.bbox           [서 남 동 북] (도)
%   map.lat0, map.lon0 좌표 원점 = 지도 중심. latlon_to_xy가 이 점을 (0, 0) m로 둔다.

    fid = fopen(file, 'r', 'n', 'UTF-8');
    if fid < 0
        error('load_campus_map:file', '지도 파일을 열 수 없습니다: %s', file);
    end
    text = fread(fid, Inf, '*char')';
    fclose(fid);
    geo = jsondecode(text);

    features = geo.features;
    if isstruct(features)
        features = num2cell(features);
    end

    walkTypes = {'footway', 'path', 'pedestrian', 'steps', 'track'};
    map = struct('buildings', {{}}, 'holes', {{}}, 'roads', {{}}, 'walks', {{}}, ...
                 'labels', struct('name', {}, 'lon', {}, 'lat', {}));

    for i = 1:numel(features)
        g = features{i}.geometry;
        p = features{i}.properties;
        switch g.type
            case 'LineString'
                pts = asPoints(g.coordinates);
                if isfield(p, 'highway') && any(strcmp(p.highway, walkTypes))
                    map.walks{end + 1} = pts;
                else
                    map.roads{end + 1} = pts;
                end

            case {'Polygon', 'MultiPolygon'}
                if strcmp(g.type, 'Polygon')
                    polygons = {g.coordinates};
                else
                    polygons = splitLevel(g.coordinates);
                end
                for k = 1:numel(polygons)
                    rings = polygonRings(polygons{k});
                    map.buildings{end + 1} = asPoints(rings{1});
                    for r = 2:numel(rings)
                        map.holes{end + 1} = asPoints(rings{r});
                    end
                end
                if isfield(p, 'name') && ~isempty(p.name)
                    ring = map.buildings{end};
                    map.labels(end + 1) = struct('name', p.name, ...
                        'lon', mean(ring(1:end - 1, 1)), 'lat', mean(ring(1:end - 1, 2)));
                end
        end
    end

    if isfield(geo, 'bbox')
        map.bbox = reshape(geo.bbox, 1, 4);
    else
        all = vertcat(map.buildings{:}, map.roads{:}, map.walks{:});
        map.bbox = [min(all(:, 1)), min(all(:, 2)), max(all(:, 1)), max(all(:, 2))];
    end
    map.lon0 = (map.bbox(1) + map.bbox(3)) / 2;
    map.lat0 = (map.bbox(2) + map.bbox(4)) / 2;
end


function parts = splitLevel(v)
    if iscell(v)
        parts = reshape(v, 1, []);
        return
    end
    sz = size(v);
    inner = sz(2:end);
    if numel(inner) < 2
        inner(end + 1) = 1;
    end
    parts = cell(1, sz(1));
    for k = 1:sz(1)
        parts{k} = reshape(v(k, :), inner);
    end
end


function rings = polygonRings(c)
    if isnumeric(c) && ndims(c) == 2
        rings = {c};
    else
        rings = splitLevel(c);
    end
end


function pts = asPoints(v)
    if iscell(v)
        v = cell2mat(cellfun(@(p) reshape(p, 1, 2), v(:), 'UniformOutput', false));
    end
    pts = double(reshape(v, [], 2));
end
