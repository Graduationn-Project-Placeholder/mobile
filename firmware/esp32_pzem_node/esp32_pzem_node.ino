/*
 * EcoWatt ESP32 + PZEM-004T V3 Firmware
 * Hardware: PZEM TX (5V) -> 1k/2k divider -> GPIO16 (3.3V); 470-1000uF + 100nF on 5V VIN
 * Retrieve project root CA via: openssl s_client -showcerts -connect <project-ref>.supabase.co:443
 *
 * Reads the PZEM once a second and uploads one row per 8 s window (P mean,
 * P max, V mean, PF mean). Rows wait in a 900-row memory ring (about 2 hours);
 * when it is full the oldest row is dropped. Nothing is kept across a reboot:
 * a power cut also switches off the loads being measured. Reads taken before
 * the first NTP sync are dropped. The logic lives in ecowatt_core.h and is
 * unit-tested on a PC (firmware/test/).
 */
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <WiFiManager.h>
#include <Preferences.h>
#include <PZEM004Tv30.h>
#include <time.h>
#include <math.h>

#include "ecowatt_core.h"

#define PZEM_RX_PIN 16
#define PZEM_TX_PIN 17
#define SAMPLE_MS 1000
#define NTP_RETRY_MS 15000
#define WIFI_RETRY_MS 10000
#define HTTP_TIMEOUT_MS 5000
// Sensor guard. The server flags anything above the home's max_power_w
// (default 15000 W), so the device uses the same default instead of a looser value.
#define MAX_POWER_GUARD_W 15000.0f
// Noise floor: reads below this many watts are stored as 0 W (never dropped,
// so a gap is still a gap). The design doc does not define the value yet, so it
// ships disabled (0). Set it only after the bench test settles it.
#define NOISE_FLOOR_W 0.0f

// Paste PEM root CA from: openssl s_client -showcerts -connect <project-ref>.supabase.co:443
static const char* SUPABASE_ROOT_CA = nullptr;

PZEM004Tv30 pzem(Serial2, PZEM_RX_PIN, PZEM_TX_PIN);
Preferences prefs;

ecowatt::Median3 vFilter, pfFilter;
ecowatt::Averager averager;
ecowatt::TelemetryRing ring;     // 900 rows, about 22 KB of RAM
ecowatt::Uploader uploader;
char payload[ecowatt::kPayloadBytes];

bool ntpSynced = false;
bool ntpTried = false;
unsigned long lastNtpTryMs = 0;
unsigned long lastWiFiRetryMs = 0;
unsigned long lastSampleMs = 0;
String sbUrl, devTok;
String apSsid, apPass;

void saveCb() { prefs.putBool("save", true); }

void initDeviceCredentials() {
  uint64_t chipId = ESP.getEfuseMac();
  char idHex[17];
  snprintf(idHex, sizeof(idHex), "%012llX", (unsigned long long)chipId);
  apSsid = String("EcoWatt-") + String(idHex).substring(6);
  // The setup password is random, made once per device and kept in flash. It is
  // not derived from the MAC address, which anyone nearby can read from the BSSID.
  apPass = prefs.getString("appw", "");
  if (apPass.length() < 10) {
    const char cs[] = "abcdefghjkmnpqrstuvwxyz23456789";
    apPass = "";
    for (int i = 0; i < 12; i++) apPass += cs[esp_random() % (sizeof(cs) - 1)];
    prefs.putString("appw", apPass);
  }
}

// The technician pairs the meter at install through the WiFiManager portal:
// home Wi-Fi, the Supabase URL and the one-time device token.
void setupProvisioning() {
  prefs.begin("ecowatt", false);
  sbUrl = prefs.getString("url", "");
  devTok = prefs.getString("tok", "");
  initDeviceCredentials();

  WiFi.mode(WIFI_STA);
  if (!sbUrl.isEmpty() && !devTok.isEmpty()) {
    WiFi.begin();
    return;
  }

  WiFiManager wm;
  wm.setConfigPortalTimeout(180);
  wm.setSaveConfigCallback(saveCb);
  WiFiManagerParameter pUrl("url", "Supabase URL", sbUrl.c_str(), 128);
  WiFiManagerParameter pTok("tok", "One-Time Device Token", "", 128);
  wm.addParameter(&pUrl);
  wm.addParameter(&pTok);
  wm.startConfigPortal(apSsid.c_str(), apPass.c_str());  // blocks until saved or timeout

  if (prefs.getBool("save", false)) {
    String u = String(pUrl.getValue()); u.trim();
    String t = String(pTok.getValue()); t.trim();
    if (!u.isEmpty()) { sbUrl = u; prefs.putString("url", sbUrl); }
    if (!t.isEmpty()) { devTok = t; prefs.putString("tok", devTok); }
    prefs.putBool("save", false);
  }
  // Pairing not finished (portal timed out): reboot into the setup network again.
  if (sbUrl.isEmpty() || devTok.isEmpty()) {
    delay(500);
    ESP.restart();
  }
}

void syncNtp() {
  if (ntpSynced) return;
  if (WiFi.status() != WL_CONNECTED) return;
  unsigned long ms = millis();
  if (!ntpTried || ms - lastNtpTryMs >= NTP_RETRY_MS) {
    configTime(0, 0, "pool.ntp.org", "time.nist.gov");   // called once per retry, not every loop
    ntpTried = true;
    lastNtpTryMs = ms;
  }
  if (time(nullptr) > (time_t)ecowatt::kMinValidEpoch) ntpSynced = true;
}

void sampleOnce() {
  float p = ecowatt::cleanPower(pzem.power(), MAX_POWER_GUARD_W, NOISE_FLOOR_W);
  float v = vFilter.push(pzem.voltage());
  float pf = pfFilter.push(pzem.pf());
  // 0 until NTP has synced: the averager drops those reads.
  uint32_t epoch = ntpSynced ? (uint32_t)time(nullptr) : 0;
  ecowatt::Row row;
  if (averager.add(epoch, p, v, pf, row) && ring.push(row)) {
    Serial.println("Buffer full: oldest row dropped");
  }
}

void uploadOnce() {
  size_t rows = ecowatt::buildPayload(ring, payload, sizeof(payload));
  if (rows == 0) {            // a row that cannot be encoded would block the ring
    ring.dropFront(1);
    return;
  }

  int code = -1;
  WiFiClientSecure cli;
  cli.setCACert(SUPABASE_ROOT_CA);
  HTTPClient http;
  if (http.begin(cli, sbUrl + "/functions/v1/ingest-telemetry")) {
    http.setConnectTimeout(HTTP_TIMEOUT_MS);
    http.setTimeout(HTTP_TIMEOUT_MS);
    http.addHeader("Content-Type", "application/json");
    http.addHeader("Authorization", "Bearer " + devTok);
    code = http.POST((uint8_t*)payload, strlen(payload));
    http.end();
  }

  ecowatt::UploadAction act = uploader.onResponse(code, rows, (uint32_t)millis());
  ring.dropFront(act.dropRows);
  Serial.printf("POST %u rows -> %d (%s), %u waiting\n", (unsigned)rows, code,
                ecowatt::resultName(act.result), (unsigned)ring.size());
  if (act.wipeToken) {
    prefs.remove("tok");
    devTok = "";
    Serial.println("Device token rejected 5 times in a row: wiped. Re-pair the meter.");
  }
}

void setup() {
  Serial.begin(115200);
  setupProvisioning();
  Serial.print("Setup AP SSID: ");
  Serial.println(apSsid);
  Serial.print("Setup AP password: ");
  Serial.println(apPass);
  if (SUPABASE_ROOT_CA == nullptr) {
    Serial.println("Uploads are disabled until a root CA is set in SUPABASE_ROOT_CA.");
  }
  syncNtp();
}

void loop() {
  unsigned long now = millis();
  bool wifiUp = WiFi.status() == WL_CONNECTED;
  if (!wifiUp && now - lastWiFiRetryMs >= WIFI_RETRY_MS) {
    lastWiFiRetryMs = now;
    WiFi.reconnect();
  }
  if (now - lastSampleMs >= SAMPLE_MS) {
    lastSampleMs = now;
    syncNtp();
    sampleOnce();
  }
  if (!devTok.isEmpty() && SUPABASE_ROOT_CA != nullptr &&
      uploader.shouldAttempt((uint32_t)now, wifiUp, ring.size())) {
    uploadOnce();
  }
}
