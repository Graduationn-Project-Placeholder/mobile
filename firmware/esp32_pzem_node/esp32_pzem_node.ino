/*
 * EcoWatt ESP32 + PZEM-004T V3 Firmware
 * Hardware: PZEM TX (5V) -> 1k/2k divider -> GPIO16 (3.3V); 470-1000uF + 100nF on 5V VIN
 * Retrieve project root CA via: openssl s_client -showcerts -connect <project-ref>.supabase.co:443
 */
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <WiFiManager.h>
#include <Preferences.h>
#include <LittleFS.h>
#include <PZEM004Tv30.h>
#include <time.h>
#include <math.h>

#define PZEM_RX_PIN 16
#define PZEM_TX_PIN 17
#define SAMPLE_MS 1000
#define BATCH_MS 10000
#define FLASH_MS 30000
#define MAX_RING 3600
#define RAM_MAX 60
#define DRAIN_CHUNK 60          // server accepts at most 60 readings per request
#define NTP_RETRY_MS 15000
// Sensor guard. The server flags anything above the home's max_power_w
// (default 15000 W), so the device uses the same default instead of a looser value.
#define MAX_POWER_GUARD_W 15000.0f
// Noise floor: readings below this many watts are stored as 0 W (never dropped,
// so a gap is still a gap). The design doc does not define the value yet, so it
// ships disabled (0). Set it only after the bench test settles it.
#define NOISE_FLOOR_W 0.0f

// Paste PEM root CA from: openssl s_client -showcerts -connect <project-ref>.supabase.co:443
static const char* SUPABASE_ROOT_CA = nullptr;

PZEM004Tv30 pzem(Serial2, PZEM_RX_PIN, PZEM_TX_PIN);
Preferences prefs;

// epoch_sec is 0 when the row was taken before the clock was synced. Such a row
// keeps its uptime_ms and boot_id so it can be stamped after the first sync of
// the same boot. A row from a boot that never synced cannot be stamped and is dropped.
struct SampleRecord {
  int64_t  epoch_sec;
  float    active_power_w;
  float    voltage_v;
  float    power_factor;
  uint32_t uptime_ms;
  uint32_t boot_id;
};

SampleRecord ramBuf[RAM_MAX];
size_t ramCnt = 0;
bool ntpSynced = false;
int64_t bootEpochOffset = 0;   // epoch seconds at uptime 0 of this boot, set at first sync
uint32_t bootId = 0;
unsigned long lastNtpTryMs = 0;
bool ntpTried = false;
int lastHttpCode = 0;
bool uploadFailedRecently = false;
unsigned long backoffUntilMs = 0;
String sbUrl, devTok;
String apSsid, apPass;
uint8_t consecutiveAuthErrors = 0;
unsigned long lastWiFiRetryMs = 0;

float vWin[3] = {220.0f, 220.0f, 220.0f};
float pfWin[3] = {0.95f, 0.95f, 0.95f};
uint8_t wIdx = 0;

float median3(float a, float b, float c) {
  if ((a >= b && a <= c) || (a <= b && a >= c)) return a;
  if ((b >= a && b <= c) || (b <= a && b >= c)) return b;
  return c;
}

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

void setupProvisioning() {
  prefs.begin("ecowatt", false);
  bootId = prefs.getUInt("boot", 0) + 1;
  prefs.putUInt("boot", bootId);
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
  time_t now = time(nullptr);
  if (now > 1700000000) {
    ntpSynced = true;
    bootEpochOffset = (int64_t)now - (int64_t)(ms / 1000);
  }
}

// Epoch for a stored row, or 0 when it cannot be stamped honestly.
int64_t resolveEpoch(const SampleRecord& r) {
  if (r.epoch_sec > 1700000000) return r.epoch_sec;
  if (ntpSynced && r.boot_id == bootId) return bootEpochOffset + (int64_t)(r.uptime_ms / 1000);
  return 0;
}

void flushFlash() {
  if (ramCnt == 0) return;
  size_t existingCnt = 0;
  SampleRecord* all = nullptr;

  if (LittleFS.exists("/ring2.bin")) {
    File fr = LittleFS.open("/ring2.bin", FILE_READ);
    if (fr) {
      existingCnt = fr.size() / sizeof(SampleRecord);
      size_t keepExisting = existingCnt > MAX_RING ? MAX_RING : existingCnt;
      all = (SampleRecord*)malloc((keepExisting + ramCnt) * sizeof(SampleRecord));
      if (all) {
        if (existingCnt > keepExisting) {
          fr.seek((existingCnt - keepExisting) * sizeof(SampleRecord));
        }
        existingCnt = fr.read((uint8_t*)all, keepExisting * sizeof(SampleRecord)) / sizeof(SampleRecord);
      }
      fr.close();
    }
  } else {
    all = (SampleRecord*)malloc(ramCnt * sizeof(SampleRecord));
    existingCnt = 0;
  }

  if (all) {
    memcpy(all + existingCnt, ramBuf, ramCnt * sizeof(SampleRecord));
    size_t total = existingCnt + ramCnt;
    size_t startIdx = total > MAX_RING ? (total - MAX_RING) : 0;
    File fw = LittleFS.open("/ring2.bin", FILE_WRITE);
    if (fw) {
      fw.write((uint8_t*)(all + startIdx), (total - startIdx) * sizeof(SampleRecord));
      fw.close();
    }
    free(all);
  }
  ramCnt = 0;
}

String isoTime(int64_t ep) {
  time_t t = (time_t)ep; struct tm u; gmtime_r(&t, &u);
  char b[32]; strftime(b, sizeof(b), "%Y-%m-%dT%H:%M:%SZ", &u);
  return String(b);
}

bool uploadBatch(SampleRecord* recs, size_t cnt) {
  lastHttpCode = 0;
  if (cnt == 0 || WiFi.status() != WL_CONNECTED || !ntpSynced || SUPABASE_ROOT_CA == nullptr) return false;
  String json = "{\"readings\":[";
  size_t valid = 0;
  for (size_t i = 0; i < cnt; i++) {
    int64_t ts = resolveEpoch(recs[i]);
    if (ts <= 1700000000) continue;   // unstampable row from a boot that never synced
    if (valid > 0) json += ",";
    String item = "{\"recorded_at\":\"" + isoTime(ts) + "\",\"active_power_w\":" + String(recs[i].active_power_w, 2) +
                  ",\"voltage_v\":" + String(recs[i].voltage_v, 2);
    if (!isnan(recs[i].power_factor) && recs[i].power_factor >= 0.1f && recs[i].power_factor <= 1.0f) {
      item += ",\"power_factor\":" + String(recs[i].power_factor, 3);
    }
    item += "}";
    json += item;
    valid++;
  }
  json += "]}";
  if (valid == 0) return true;

  WiFiClientSecure cli;
  cli.setCACert(SUPABASE_ROOT_CA);
  HTTPClient http;
  if (!http.begin(cli, sbUrl + "/functions/v1/ingest-telemetry")) return false;
  http.addHeader("Content-Type", "application/json");
  http.addHeader("Authorization", "Bearer " + devTok);
  int code = http.POST(json);
  http.end();
  lastHttpCode = code;
  if (code == 429) backoffUntilMs = millis() + 30000;

  if (code == 401 || code == 403) {
    consecutiveAuthErrors++;
    if (consecutiveAuthErrors >= 5) {
      prefs.remove("tok");
      devTok = "";
    }
    return false;
  }
  if (code >= 200 && code < 300) {
    consecutiveAuthErrors = 0;
    return true;
  }
  return false;
}

void drainFlash() {
  if (!LittleFS.exists("/ring2.bin") || !ntpSynced || WiFi.status() != WL_CONNECTED) return;
  if (millis() < backoffUntilMs) return;
  File f = LittleFS.open("/ring2.bin", FILE_READ);
  if (!f) return;
  static SampleRecord chunk[DRAIN_CHUNK];
  size_t n = f.read((uint8_t*)chunk, sizeof(chunk)) / sizeof(SampleRecord);
  size_t rem = f.size() - f.position();
  uint8_t* tail = rem > 0 ? (uint8_t*)malloc(rem) : nullptr;
  if (rem > 0 && !tail) { f.close(); return; }   // not enough RAM: keep the file as is
  if (tail) f.read(tail, rem);
  f.close();

  if (n > 0 && uploadBatch(chunk, n)) {
    LittleFS.remove("/ring2.bin");
    if (tail && rem > 0) {
      File fw = LittleFS.open("/ring2.bin", FILE_WRITE);
      if (fw) { fw.write(tail, rem); fw.close(); }
    }
  }
  if (tail) free(tail);
}

void setup() {
  Serial.begin(115200);
  LittleFS.begin(true);
  LittleFS.remove("/ring.bin");   // old 24-byte record format, cannot be read by this version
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

unsigned long tSamp = 0, tUp = 0, tFl = 0;
void loop() {
  unsigned long now = millis();
  if (WiFi.status() != WL_CONNECTED && now - lastWiFiRetryMs >= 10000) {
    lastWiFiRetryMs = now;
    WiFi.reconnect();
  }
  if (now - tSamp >= SAMPLE_MS) {
    tSamp = now;
    syncNtp();
    float v = pzem.voltage(), p = pzem.power(), pf = pzem.pf();
    if (!isnan(v) && !isnan(p) && p >= 0.0f && p <= MAX_POWER_GUARD_W) {
      if (p < NOISE_FLOOR_W) p = 0.0f;
      vWin[wIdx] = v;
      bool pfValid = !isnan(pf);
      if (pfValid) {
        pfWin[wIdx] = pf;
      }
      wIdx = (wIdx + 1) % 3;
      time_t ep = ntpSynced ? time(nullptr) : 0;
      if (ramCnt >= RAM_MAX) flushFlash();   // never drop the newest sample: move the buffer to flash
      if (ramCnt < RAM_MAX) {
        ramBuf[ramCnt++] = {
          (int64_t)ep,
          p,
          median3(vWin[0], vWin[1], vWin[2]),
          pfValid ? median3(pfWin[0], pfWin[1], pfWin[2]) : NAN,
          (uint32_t)now,
          bootId
        };
      }
    }
  }
  if (now - tUp >= BATCH_MS) {
    tUp = now;
    if (!devTok.isEmpty() && ramCnt > 0 && now >= backoffUntilMs) {
      if (uploadBatch(ramBuf, ramCnt)) {
        ramCnt = 0;
        uploadFailedRecently = false;
        drainFlash();
      } else {
        // 5xx, 429, timeout or no sync yet: keep the rows on flash, not only in RAM.
        uploadFailedRecently = true;
        if (ramCnt >= 30) flushFlash();   // at most one flash write per 30 rows, to limit wear
      }
    } else if (!devTok.isEmpty() && ramCnt == 0) {
      drainFlash();
    }
  }
  if (now - tFl >= FLASH_MS) {
    tFl = now;
    if (ramCnt > 0 && (WiFi.status() != WL_CONNECTED || !ntpSynced || uploadFailedRecently)) {
      flushFlash();
    }
  }
}
