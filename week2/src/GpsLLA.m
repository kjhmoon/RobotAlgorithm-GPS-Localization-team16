classdef GpsLLA < ArduinoReader
    %   아두이노(GPS_LLA.ino)가 보내는 [위도, 경도, 고도]를 실시간으로 읽는다. (MATLAB R2019b 이상)
    %
    %   gps = GpsLLA('COM5');          % 포트 이름은 Arduino IDE의 도구 > 포트, 또는 MATLAB의 serialportlist
    %   lla = gps.read();              % [위도 경도 고도]  (도, 도, m). 값이 올 때까지 기다린다
    %   lla = gps.read(3);             % 3초 안에 아무것도 안 오면 []
    %   clear gps                      % 포트를 닫는다
    %
    methods
        function obj = GpsLLA(varargin)
            obj@ArduinoReader(varargin{:});
        end

        function lla = read(obj, timeout_s)
            if nargin < 2
                timeout_s = Inf;
            end
            lla = [];
            t0 = tic;
            while true
                remaining = timeout_s - toc(t0);
                if remaining < 0
                    return
                end
                line = obj.readLatestLine(remaining);
                if isempty(line)
                    return
                end
                lla = GpsLLA.parse(line);
                if ~isempty(lla)
                    return
                end
            end
        end
    end

    methods (Static)
        function lla = parse(line)   % '[0, 0, 0]' -> [0 0 0]
            lla = [];
            line = strtrim(char(line));
            if numel(line) < 7 || line(1) ~= '[' || line(end) ~= ']'
                return
            end
            parts = regexp(line(2:end - 1), ',', 'split');
            if numel(parts) ~= 3
                return
            end
            v = zeros(1, 3);
            for k = 1:3
                text = strtrim(parts{k});
                if strcmpi(text, 'NaN')
                    v(k) = NaN;
                else
                    v(k) = str2double(text);
                    if isnan(v(k))
                        return
                    end
                end
            end
            lla = v;
        end
    end
end
