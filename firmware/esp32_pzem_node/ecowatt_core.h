// EcoWatt node logic with no Arduino headers, so firmware/test/ can compile
// and unit-test it with g++ on a PC. The sketch only wires these pieces to the
// PZEM, Wi-Fi, NTP and HTTPClient.
//
//   Median3       median-of-3 filter for voltage and power factor reads
//   cleanPower    sensor guard and noise floor for one power read
//   Averager      turns 1 Hz reads into one row per 8 s window
//   RowRing       memory ring of rows waiting for upload (full: oldest dropped)
//   formatIsoUtc  epoch seconds -> "YYYY-MM-DDTHH:MM:SSZ"
//   buildPayload  JSON body for ingest-telemetry (at most 60 rows)
//   Uploader      what to do after each POST (2xx, 429, 401/403, 5xx, no reply)
#pragma once

#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>

namespace ecowatt {

// One row covers 8 s, the REFIT sampling interval.
constexpr uint32_t kWindowSec = 8;
// Anything earlier (2023-11-14) means the clock has not been set by NTP yet.
constexpr uint32_t kMinValidEpoch = 1700000000UL;
// 900 rows x 8 s = 2 hours of rows kept while the upload path is down.
constexpr size_t kRingRows = 900;
// ingest-telemetry accepts at most 60 readings per request.
constexpr size_t kMaxRowsPerPost = 60;
// 60 rows of about 130 bytes each fit with room to spare.
constexpr size_t kPayloadBytes = 8192;
// One POST per window in steady state: 7.5 requests a minute, under the
// server's 15 per minute limit.
constexpr uint32_t kUploadIntervalMs = 8000;
constexpr uint32_t kRateLimitBackoffMs = 30000;
// This many 401/403 replies in a row wipe the stored token.
constexpr uint8_t kMaxAuthFailures = 5;

struct Row {
  uint32_t epoch;       // window start, UTC seconds, a multiple of kWindowSec
  float powerMeanW;     // mean of the valid power reads
  float powerMaxW;      // largest valid power read
  float voltageMeanV;   // NAN when the window had no voltage read
  float pfMean;         // NAN when the window had no power factor read
  uint16_t samples;     // valid power reads in the window
};

// ---------------------------------------------------------------------------
// Median3: rejects a single-read spike. Until three values have arrived it
// returns the newest one. A NAN read returns NAN and leaves the window as is.
class Median3 {
 public:
  float push(float x) {
    if (std::isnan(x)) return NAN;
    buf_[idx_] = x;
    idx_ = static_cast<uint8_t>((idx_ + 1) % 3);
    if (count_ < 3) {
      ++count_;
      if (count_ < 3) return x;
    }
    return median(buf_[0], buf_[1], buf_[2]);
  }

  void reset() { idx_ = 0; count_ = 0; }

  static float median(float a, float b, float c) {
    return std::fmax(std::fmin(a, b), std::fmin(std::fmax(a, b), c));
  }

 private:
  float buf_[3] = {0.0f, 0.0f, 0.0f};
  uint8_t idx_ = 0;
  uint8_t count_ = 0;
};

// ---------------------------------------------------------------------------
// cleanPower: NAN for a read the averager must skip (sensor error, negative,
// above the guard). A valid read below the noise floor becomes 0 W, so a quiet
// home still reports a row and a gap stays a gap. A floor of 0 turns it off.
inline float cleanPower(float powerW, float guardW, float noiseFloorW) {
  if (std::isnan(powerW) || powerW < 0.0f || powerW > guardW) return NAN;
  if (powerW < noiseFloorW) return 0.0f;
  return powerW;
}

// ---------------------------------------------------------------------------
// Averager: feed it one read a second. Windows are aligned to multiples of
// 8 s of UTC time, so a row's recorded_at is the window start. A window is
// closed by the first read of a later window; add() then returns true and
// fills `out`. A window without a valid power read gives no row.
class Averager {
 public:
  // epoch: UTC seconds from the synced clock, or 0 when NTP has not synced.
  // A read with a NAN power value is skipped whole (its voltage and power
  // factor are not counted). A NAN voltage or power factor only leaves that
  // field out of its mean.
  bool add(uint32_t epoch, float powerW, float voltageV, float pf, Row& out) {
    if (epoch < kMinValidEpoch) return false;  // clock not set: read dropped
    uint32_t start = epoch - epoch % kWindowSec;
    // The clock stepped back (NTP correction): keep the read in the open
    // window so two rows never share a timestamp.
    if (open_ && start < windowStart_) start = windowStart_;
    bool emitted = false;
    if (open_ && start != windowStart_) emitted = close(out);
    if (!open_) begin(start);
    if (std::isnan(powerW)) return emitted;
    pSum_ += powerW;
    if (n_ == 0 || powerW > pMax_) pMax_ = powerW;
    ++n_;
    if (!std::isnan(voltageV)) { vSum_ += voltageV; ++nV_; }
    if (!std::isnan(pf)) { pfSum_ += pf; ++nPf_; }
    return emitted;
  }

  bool windowOpen() const { return open_; }
  uint32_t windowStart() const { return windowStart_; }
  uint16_t pendingSamples() const { return n_; }

 private:
  void begin(uint32_t start) {
    open_ = true;
    windowStart_ = start;
    pSum_ = vSum_ = pfSum_ = 0.0;
    pMax_ = 0.0f;
    n_ = nV_ = nPf_ = 0;
  }

  bool close(Row& out) {
    open_ = false;
    if (n_ == 0) return false;
    out.epoch = windowStart_;
    out.powerMeanW = static_cast<float>(pSum_ / n_);
    out.powerMaxW = pMax_;
    out.voltageMeanV = nV_ ? static_cast<float>(vSum_ / nV_) : NAN;
    out.pfMean = nPf_ ? static_cast<float>(pfSum_ / nPf_) : NAN;
    out.samples = n_;
    return true;
  }

  bool open_ = false;
  uint32_t windowStart_ = 0;
  double pSum_ = 0.0, vSum_ = 0.0, pfSum_ = 0.0;
  float pMax_ = 0.0f;
  uint16_t n_ = 0, nV_ = 0, nPf_ = 0;
};

// ---------------------------------------------------------------------------
// RowRing: fixed-size FIFO in RAM. Nothing survives a reboot; a power cut
// also switches off the loads being measured.
template <size_t N>
class RowRing {
  static_assert(N > 0, "RowRing needs room for at least one row");

 public:
  static constexpr size_t capacity() { return N; }
  size_t size() const { return count_; }
  bool empty() const { return count_ == 0; }
  bool full() const { return count_ == N; }
  // Rows lost to overflow since start-up.
  uint32_t droppedTotal() const { return dropped_; }

  // Adds a row at the back. When the ring is full the oldest row is dropped
  // first and true is returned.
  bool push(const Row& row) {
    bool dropped = false;
    if (count_ == N) {
      head_ = (head_ + 1) % N;
      --count_;
      ++dropped_;
      dropped = true;
    }
    rows_[(head_ + count_) % N] = row;
    ++count_;
    return dropped;
  }

  // i = 0 is the oldest row. i must be below size().
  const Row& at(size_t i) const { return rows_[(head_ + i) % N]; }

  // Removes up to n rows from the front (oldest first) and returns how many.
  size_t dropFront(size_t n) {
    if (n > count_) n = count_;
    head_ = (head_ + n) % N;
    count_ -= n;
    return n;
  }

  void clear() { head_ = 0; count_ = 0; }

 private:
  Row rows_[N];
  size_t head_ = 0;
  size_t count_ = 0;
  uint32_t dropped_ = 0;
};

using TelemetryRing = RowRing<kRingRows>;

// ---------------------------------------------------------------------------
// formatIsoUtc: writes "YYYY-MM-DDTHH:MM:SSZ" and a NUL (21 bytes). Days to
// civil date uses Howard Hinnant's public-domain civil_from_days algorithm.
constexpr size_t kIsoLen = 20;

inline void formatIsoUtc(uint32_t epoch, char out[kIsoLen + 1]) {
  const uint32_t days = epoch / 86400UL;
  const uint32_t secs = epoch % 86400UL;
  const uint32_t z = days + 719468UL;
  const uint32_t era = z / 146097UL;
  const uint32_t doe = z - era * 146097UL;
  const uint32_t yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  const uint32_t doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
  const uint32_t mp = (5 * doy + 2) / 153;
  const uint32_t day = doy - (153 * mp + 2) / 5 + 1;
  const uint32_t month = mp < 10 ? mp + 3 : mp - 9;
  const uint32_t year = yoe + era * 400 + (month <= 2 ? 1 : 0);
  const uint32_t parts[6] = {year, month, day, secs / 3600, (secs / 60) % 60, secs % 60};
  const char seps[6] = {'-', '-', 'T', ':', ':', 'Z'};
  size_t pos = 0;
  for (int i = 0; i < 6; ++i) {
    const int width = i == 0 ? 4 : 2;
    uint32_t v = parts[i];
    for (int d = width - 1; d >= 0; --d) {
      out[pos + static_cast<size_t>(d)] = static_cast<char>('0' + v % 10);
      v /= 10;
    }
    pos += static_cast<size_t>(width);
    out[pos++] = seps[i];
  }
  out[pos] = '\0';
}

// ---------------------------------------------------------------------------
// buildPayload: {"readings":[{recorded_at, active_power_w, max_power_w,
// voltage_v, power_factor}, ...]} from the oldest rows of the ring.
// voltage_v is left out when the window had no voltage read. power_factor is
// left out when missing or outside 0.1..1, so the server does not reject a
// whole row over its power factor. Only whole rows are written; the return
// value is how many (0 when nothing fits). The ring is not changed.
inline int formatRow(const Row& r, bool leadingComma, char* out, size_t cap) {
  char ts[kIsoLen + 1];
  formatIsoUtc(r.epoch, ts);
  int len = std::snprintf(out, cap,
                          "%s{\"recorded_at\":\"%s\",\"active_power_w\":%.2f,\"max_power_w\":%.2f",
                          leadingComma ? "," : "", ts, static_cast<double>(r.powerMeanW),
                          static_cast<double>(r.powerMaxW));
  if (len < 0 || static_cast<size_t>(len) >= cap) return -1;
  if (std::isfinite(r.voltageMeanV)) {
    const int k = std::snprintf(out + len, cap - static_cast<size_t>(len), ",\"voltage_v\":%.2f",
                                static_cast<double>(r.voltageMeanV));
    if (k < 0 || static_cast<size_t>(len + k) >= cap) return -1;
    len += k;
  }
  if (std::isfinite(r.pfMean) && r.pfMean >= 0.1f && r.pfMean <= 1.0f) {
    const int k = std::snprintf(out + len, cap - static_cast<size_t>(len), ",\"power_factor\":%.3f",
                                static_cast<double>(r.pfMean));
    if (k < 0 || static_cast<size_t>(len + k) >= cap) return -1;
    len += k;
  }
  if (static_cast<size_t>(len) + 1 >= cap) return -1;
  out[len++] = '}';
  out[len] = '\0';
  return len;
}

template <size_t N>
size_t buildPayload(const RowRing<N>& ring, char* out, size_t cap,
                    size_t maxRows = kMaxRowsPerPost) {
  static const char kHead[] = "{\"readings\":[";
  static const char kTail[] = "]}";
  const size_t headLen = sizeof(kHead) - 1;
  const size_t tailLen = sizeof(kTail) - 1;
  if (out == nullptr || cap < headLen + tailLen + 1) {
    if (out != nullptr && cap > 0) out[0] = '\0';
    return 0;
  }
  if (maxRows > kMaxRowsPerPost) maxRows = kMaxRowsPerPost;
  std::memcpy(out, kHead, headLen);
  size_t len = headLen;
  size_t rows = 0;
  char item[320];  // fits any finite float in every field
  while (rows < ring.size() && rows < maxRows) {
    const int k = formatRow(ring.at(rows), rows > 0, item, sizeof(item));
    if (k < 0 || len + static_cast<size_t>(k) + tailLen + 1 > cap) break;
    std::memcpy(out + len, item, static_cast<size_t>(k));
    len += static_cast<size_t>(k);
    ++rows;
  }
  std::memcpy(out + len, kTail, tailLen);
  len += tailLen;
  out[len] = '\0';
  return rows;
}

// ---------------------------------------------------------------------------
// Uploader: when to POST and what each reply means for the ring.
//   2xx           rows sent are removed
//   429           rows kept, next try after 30 s
//   401 / 403     rows kept; 5 in a row wipe the token and stop uploads
//   400/413/422   the server refused these exact bytes, so resending cannot
//                 help: rows sent are removed
//   5xx, others   rows kept, retried next interval
//   <= 0          no HTTP reply (Wi-Fi drop, TLS or timeout): rows kept,
//                 the 401/403 streak is left as it was
// No Wi-Fi: shouldAttempt() is false and nothing changes.
enum class UploadResult : uint8_t {
  Accepted,
  RateLimited,
  AuthRejected,
  TokenWiped,
  BatchRejected,
  RetryLater,
  NoResponse,
};

inline const char* resultName(UploadResult r) {
  switch (r) {
    case UploadResult::Accepted: return "accepted";
    case UploadResult::RateLimited: return "rate limited";
    case UploadResult::AuthRejected: return "token rejected";
    case UploadResult::TokenWiped: return "token wiped";
    case UploadResult::BatchRejected: return "batch rejected";
    case UploadResult::RetryLater: return "retry later";
    case UploadResult::NoResponse: return "no response";
  }
  return "unknown";
}

struct UploadAction {
  UploadResult result;
  size_t dropRows;  // remove this many rows from the front of the ring
  bool wipeToken;   // forget the stored device token
};

class Uploader {
 public:
  bool shouldAttempt(uint32_t nowMs, bool wifiConnected, size_t pendingRows) const {
    if (stopped_ || !wifiConnected || pendingRows == 0) return false;
    return !waiting_ || reached(nowMs, nextAttemptMs_);
  }

  // httpStatus: the HTTP status, or <= 0 when no reply came back.
  UploadAction onResponse(int httpStatus, size_t rowsSent, uint32_t nowMs) {
    waiting_ = true;
    nextAttemptMs_ = nowMs + kUploadIntervalMs;
    if (httpStatus >= 200 && httpStatus < 300) {
      authFailures_ = 0;
      return {UploadResult::Accepted, rowsSent, false};
    }
    if (httpStatus == 401 || httpStatus == 403) {
      if (authFailures_ < kMaxAuthFailures) ++authFailures_;
      if (authFailures_ >= kMaxAuthFailures) {
        stopped_ = true;
        return {UploadResult::TokenWiped, 0, true};
      }
      return {UploadResult::AuthRejected, 0, false};
    }
    if (httpStatus <= 0) return {UploadResult::NoResponse, 0, false};
    authFailures_ = 0;
    if (httpStatus == 429) {
      nextAttemptMs_ = nowMs + kRateLimitBackoffMs;
      return {UploadResult::RateLimited, 0, false};
    }
    if (httpStatus == 400 || httpStatus == 413 || httpStatus == 422) {
      return {UploadResult::BatchRejected, rowsSent, false};
    }
    return {UploadResult::RetryLater, 0, false};
  }

  // After a new token is paired.
  void resume() {
    stopped_ = false;
    waiting_ = false;
    authFailures_ = 0;
  }

  bool stopped() const { return stopped_; }
  uint8_t authFailures() const { return authFailures_; }
  uint32_t nextAttemptMs() const { return nextAttemptMs_; }

 private:
  // millis() wraps every 49.7 days; the signed difference stays correct.
  static bool reached(uint32_t nowMs, uint32_t targetMs) {
    return static_cast<int32_t>(nowMs - targetMs) >= 0;
  }

  bool stopped_ = false;
  bool waiting_ = false;
  uint8_t authFailures_ = 0;
  uint32_t nextAttemptMs_ = 0;
};

}  // namespace ecowatt
