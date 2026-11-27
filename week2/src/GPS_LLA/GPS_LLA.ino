#include <Arduino.h>

/*
  M5Stack GPS/BDS Unit v1.1 (AT6668) + Arduino Mega 2560, 115200 bps

  ##### Arduino Mega ##### 
  GPS TXD -> D19 (RX1)     GPS가 보내는 NMEA를 받는다
  GPS RXD -> D18 (TX1)     이 스케치는 GPS로 아무것도 보내지 않는다
  GPS 5V  -> 5V
  GPS GND -> GND

  ##### OUTPUTS #####
  [37.2831872, 127.8999338, 236.34]      // [위도, 경도, 고도]
  [NaN, NaN, NaN]                        // GPS와 연결 안된 상태

  
*/

#define BAUD             115200 
#define NO_DATA_MS       2000
#define LINE_SIZE        128
#define MAX_FIELDS       16

#if !defined(HAVE_HWSERIAL1)
  #error "Serial1(D18, D19)이 없는 보드입니다. 도구 > 보드에서 Arduino Mega 2560을 고르세요."
#endif
#define GNSS_SERIAL      Serial1  // GPS: RX1 = D19, TX1 = D18

char line[LINE_SIZE];              // 수신 중인 한 줄
uint8_t lineLen = 0;
bool lineOverflow = false;
char* f[MAX_FIELDS];               // 콤마로 나눈 필드
unsigned long lastPrintMs = 0;

int8_t hexVal(char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  return -1;
}

// '$'와 '*' 사이의 XOR이 '*' 뒤 두 자리와 같으면 '*'에서 끊고 true
bool checkAndStrip(char* s) {
  if (*s != '$') return false;
  uint8_t sum = 0;
  char* p = s + 1;
  for (; *p && *p != '*'; p++) sum ^= (uint8_t)*p;
  if (*p != '*') return false;
  int8_t hi = hexVal(p[1]);
  if (hi < 0) return false;
  int8_t lo = hexVal(p[2]);
  if (lo < 0 || sum != (uint8_t)((hi << 4) | lo)) return false;
  *p = '\0';
  return true;
}

// 콤마를 '\0'으로 바꿔 f[]에 필드를 담는다. 없는 필드는 빈 문자열.
uint8_t splitFields(char* s) {
  uint8_t n = 0;
  f[n++] = s;
  for (; *s; s++) {
    if (*s == ',') {
      *s = '\0';
      if (n < MAX_FIELDS) f[n++] = s + 1;
    }
  }
  for (uint8_t i = n; i < MAX_FIELDS; i++) f[i] = s;
  return n;
}

// "ddmm.mmmmm" -> 1e-7 도. AVR의 float는 7자리뿐이라 정수로 계산한다.
bool parseDeg(const char* raw, char hemi, long& out) {
  const char* dot = strchr(raw, '.');
  if (!dot || !hemi || dot - raw < 3 || dot - raw > 5) return false;

  long whole = 0;                              // ddmm
  for (const char* p = raw; p < dot; p++) {
    if (!isDigit(*p)) return false;
    whole = whole * 10 + (*p - '0');
  }
  long minInt = whole % 100;
  if (minInt >= 60) return false;

  long minFrac = 0;                            // 분의 소수부 5자리
  const char* p = dot + 1;
  for (uint8_t i = 0; i < 5; i++) {
    minFrac *= 10;
    if (*p) {
      if (!isDigit(*p)) return false;
      minFrac += *p++ - '0';
    }
  }
  while (*p) if (!isDigit(*p++)) return false;

  out = (whole / 100) * 10000000L + ((minInt * 100000L + minFrac) * 5L + 1L) / 3L;   // 분 / 60
  if (hemi == 'S' || hemi == 'W') out = -out;
  return true;
}

// 고도 문자열이 숫자인지 ("236.34", "-12.0")
bool isNumber(const char* s) {
  if (*s == '-') s++;
  bool digit = false;
  for (; *s; s++) {
    if (isDigit(*s)) digit = true;
    else if (*s != '.') return false;
  }
  return digit;
}

void printDeg(long v) {
  if (v < 0) {
    Serial.print('-');
    v = -v;
  }
  long frac = v % 10000000L;
  Serial.print(v / 10000000L);
  Serial.print('.');
  for (long d = 1000000L; d > 1 && frac < d; d /= 10) Serial.print('0');
  Serial.print(frac);
}

// GGA: 2~5=위도·경도, 6=fix quality(0=무효), 9=고도
void printGGA() {
  long lat, lon;
  if (f[6][0] && strcmp(f[6], "0") && isNumber(f[9]) &&
      parseDeg(f[2], f[3][0], lat) && parseDeg(f[4], f[5][0], lon)) {
    Serial.print('[');
    printDeg(lat);
    Serial.print(F(", "));
    printDeg(lon);
    Serial.print(F(", "));
    Serial.print(f[9]);
    Serial.println(']');
  } else {
    Serial.println(F("[NaN, NaN, NaN]"));
  }
  lastPrintMs = millis();
}

void processLine() {
  if (!checkAndStrip(line)) return;
  if (splitFields(line) < 2 || strlen(f[0]) != 6) return;
  if (!strcmp(f[0] + 3, "GGA")) printGGA();    // "$GNGGA"의 "GGA"
}

void feedByte(char c) {
  if (c == '\r') return;
  if (c != '\n') {
    if (lineLen < LINE_SIZE - 1) line[lineLen++] = c;
    else lineOverflow = true;                  // 너무 긴 줄은 버린다
    return;
  }
  line[lineLen] = '\0';
  if (!lineOverflow && lineLen > 0) processLine();
  lineLen = 0;
  lineOverflow = false;
}

void setup() {
  Serial.begin(BAUD);        // PC (USB)
  GNSS_SERIAL.begin(BAUD);   // GPS (D18, D19)
  lastPrintMs = millis();
}

void loop() {
  while (GNSS_SERIAL.available() > 0) feedByte(GNSS_SERIAL.read());

  if (millis() - lastPrintMs >= NO_DATA_MS) {  // GPS에서 GGA 문장이 오지 않을 때
    Serial.println(F("[NaN, NaN, NaN]"));
    lastPrintMs = millis();
  }
}
