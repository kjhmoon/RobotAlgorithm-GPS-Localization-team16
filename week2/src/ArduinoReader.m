classdef ArduinoReader < handle
    %   아두이노가 시리얼로 보내는 값을 한 줄씩 읽어온다. (MATLAB R2019b 이상)
    %
    %   ard = ArduinoReader();                 % 포트를 자동으로 찾는다
    %   ard = ArduinoReader('COM5');           % 포트를 직접 정할 수도 있다 (Linux는 '/dev/ttyACM0')
    %   line = ard.readLine();                 % 다음 줄이 올 때까지 기다린다
    %   line = ard.readLine(2);                % 2초 안에 없으면 ''
    %   line = ard.readLatestLine();           % 밀린 줄은 버리고 가장 최근 줄만 (실시간용)
    %   clear ard                              % 포트를 닫는다
    % -------------------------------------------------------------------------------------------------
    %   주의: Arduino IDE의 Serial Monitor가 열려 있으면 포트를 함께 쓸 수 없으니 먼저 닫는다.
    % -------------------------------------------------------------------------------------------------

    properties (SetAccess = private)
        PortName
    end

    properties (Access = private)
        Port
        Buffer = []
    end

    methods
        function obj = ArduinoReader(port, baud)
            if nargin < 1 || ((ischar(port) || isstring(port)) && isempty(char(port)))
                port = ArduinoReader.findPort();
            end
            if nargin < 2
                baud = 115200;
            end
            if ischar(port) || isstring(port)
                obj.PortName = char(port);
                obj.Port = serialport(obj.PortName, baud);
            else
                obj.PortName = '(test)';
                obj.Port = port;
            end
        end

        function line = readLine(obj, timeout_s)
            if nargin < 2
                timeout_s = Inf;
            end
            t0 = tic;
            while true
                k = find(obj.Buffer == 10, 1);
                if ~isempty(k)
                    line = strtrim(char(obj.Buffer(1:k - 1)));
                    obj.Buffer(1:k) = [];
                    if ~isempty(line)
                        return
                    end
                    continue
                end
                n = obj.Port.NumBytesAvailable;
                if n > 0
                    data = read(obj.Port, n, 'uint8');
                    obj.Buffer = [obj.Buffer, reshape(double(data), 1, [])];
                elseif toc(t0) > timeout_s
                    line = '';
                    return
                else
                    pause(0.005);
                end
            end
        end

        function line = readLatestLine(obj, timeout_s)
            if nargin < 2
                timeout_s = Inf;
            end
            line = obj.readLine(timeout_s);
            while ~isempty(line)
                newer = obj.readLine(0);
                if isempty(newer)
                    break
                end
                line = newer;
            end
        end

        function delete(obj)
            obj.Port = [];
        end
    end

    methods (Static)
        function port = findPort(ports)
            if nargin < 1
                ports = cellstr(serialportlist('available'));
            end
            if ~ispc
                isUsb = ~cellfun(@isempty, regexp(ports, 'ttyACM|ttyUSB|usbmodem|usbserial', 'once'));
                ports = ports(isUsb);
            end
            if numel(ports) == 1
                port = ports{1};
            elseif isempty(ports)
                error('ArduinoReader:noPort', '아두이노 포트를 찾지 못했습니다. USB 연결을 확인하세요.');
            else
                error('ArduinoReader:manyPorts', '포트가 여러 개입니다. 하나를 골라 정하세요: %s', strjoin(ports, ', '));
            end
        end
    end
end
