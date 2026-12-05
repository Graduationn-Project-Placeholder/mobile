// Native unit tests for firmware/esp32_pzem_node/ecowatt_core.h.
// Build and run: make -C firmware/test   (g++, no other dependencies)

#include "../esp32_pzem_node/ecowatt_core.h"

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <ctime>
#include <string>
#include <vector>

using namespace ecowatt;

// ---------------------------------------------------------------------------
// Minimal test runner.
namespace {
struct TestCase {
  const char* name;
  void (*fn)();
};
std::vector<TestCase>& registry() {
  static std::vector<TestCase> tests;
  return tests;
}
struct Registrar {
  Registrar(const char* name, void (*fn)()) { registry().push_back({name, fn}); }
};
int g_checks = 0;
int g_failedChecks = 0;
bool g_currentFailed = false;

void checkImpl(bool ok, const char* expr, const char* file, int line) {
  ++g_checks;
  if (!ok) {
    ++g_failedChecks;
    g_currentFailed = true;
    std::printf("    FAIL %s:%d  %s\n", file, line, expr);
  }
}
void checkNear(double a, double b, double eps, const char* ea, const char* eb, const char* file,
               int line) {
  ++g_checks;
  if (!(std::fabs(a - b) <= eps)) {
    ++g_failedChecks;
    g_currentFailed = true;
    std::printf("    FAIL %s:%d  %s (%.6f) != %s (%.6f)\n", file, line, ea, a, eb, b);
  }
}
void checkStr(const std::string& a, const std::string& b, const char* ea, const char* file,
              int line) {
  ++g_checks;
  if (a != b) {
    ++g_failedChecks;
    g_currentFailed = true;
    std::printf("    FAIL %s:%d  %s\n      got:  %s\n      want: %s\n", file, line, ea, a.c_str(),
                b.c_str());
  }
}
}  // namespace

#define TEST(name)                                \
  static void name();                             \
  static const Registrar reg_##name(#name, name); \
  static void name()
#define CHECK(cond) checkImpl((cond), #cond, __FILE__, __LINE__)
#define CHECK_NEAR(a, b, eps) checkNear((a), (b), (eps), #a, #b, __FILE__, __LINE__)
#define CHECK_STR(a, b) checkStr((a), (b), #a, __FILE__, __LINE__)

// ---------------------------------------------------------------------------
// Helpers.
namespace {
constexpr uint32_t T0 = 1800000000UL;  // 2027-01-15T08:00:00Z, a multiple of 8

Row makeRow(uint32_t epoch, float mean = 100.0f, float max = 150.0f, float v = 230.0f,
            float pf = 0.9f) {
  Row r{};
  r.epoch = epoch;
  r.powerMeanW = mean;
  r.powerMaxW = max;
  r.voltageMeanV = v;
  r.pfMean = pf;
  r.samples = 8;
  return r;
}

size_t countOf(const std::string& hay, const std::string& needle) {
  size_t n = 0;
  for (size_t pos = hay.find(needle); pos != std::string::npos; pos = hay.find(needle, pos + 1)) ++n;
  return n;
}

// Strict enough JSON check: objects, arrays, strings, numbers, literals.
class JsonCheck {
 public:
  explicit JsonCheck(const char* s) : p_(s) {}
  bool valid() {
    ws();
    if (!value()) return false;
    ws();
    return *p_ == '\0';
  }

 private:
  void ws() {
    while (*p_ == ' ' || *p_ == '\n' || *p_ == '\t' || *p_ == '\r') ++p_;
  }
  bool lit(const char* w) {
    size_t n = std::strlen(w);
    if (std::strncmp(p_, w, n) != 0) return false;
    p_ += n;
    return true;
  }
  bool str() {
    if (*p_ != '"') return false;
    ++p_;
    while (*p_ && *p_ != '"') {
      if (static_cast<unsigned char>(*p_) < 0x20) return false;
      if (*p_ == '\\') ++p_;
      if (*p_) ++p_;
    }
    if (*p_ != '"') return false;
    ++p_;
    return true;
  }
  bool num() {
    const char* s = p_;
    if (*p_ == '-') ++p_;
    if (*p_ == '0') {
      ++p_;
    } else if (*p_ >= '1' && *p_ <= '9') {
      while (*p_ >= '0' && *p_ <= '9') ++p_;
    } else {
      return false;
    }
    if (*p_ == '.') {
      ++p_;
      if (!(*p_ >= '0' && *p_ <= '9')) return false;
      while (*p_ >= '0' && *p_ <= '9') ++p_;
    }
    if (*p_ == 'e' || *p_ == 'E') {
      ++p_;
      if (*p_ == '+' || *p_ == '-') ++p_;
      if (!(*p_ >= '0' && *p_ <= '9')) return false;
      while (*p_ >= '0' && *p_ <= '9') ++p_;
    }
    return p_ > s;
  }
  bool value() {
    ws();
    switch (*p_) {
      case '{': return object();
      case '[': return array();
      case '"': return str();
      case 't': return lit("true");
      case 'f': return lit("false");
      case 'n': return lit("null");
      default: return num();
    }
  }
  bool object() {
    ++p_;
    ws();
    if (*p_ == '}') { ++p_; return true; }
    for (;;) {
      ws();
      if (!str()) return false;
      ws();
      if (*p_ != ':') return false;
      ++p_;
      if (!value()) return false;
      ws();
      if (*p_ == ',') { ++p_; continue; }
      if (*p_ == '}') { ++p_; return true; }
      return false;
    }
  }
  bool array() {
    ++p_;
    ws();
    if (*p_ == ']') { ++p_; return true; }
    for (;;) {
      if (!value()) return false;
      ws();
      if (*p_ == ',') { ++p_; continue; }
      if (*p_ == ']') { ++p_; return true; }
      return false;
    }
  }
  const char* p_;
};

bool isIsoShape(const char* s) {
  // YYYY-MM-DDTHH:MM:SSZ
  static const char kShape[] = "dddd-dd-ddTdd:dd:ddZ";
  if (std::strlen(s) != kIsoLen) return false;
  for (size_t i = 0; i < kIsoLen; ++i) {
    if (kShape[i] == 'd') {
      if (s[i] < '0' || s[i] > '9') return false;
    } else if (s[i] != kShape[i]) {
      return false;
    }
  }
  return true;
}

std::string iso(uint32_t epoch) {
  char b[kIsoLen + 1];
  formatIsoUtc(epoch, b);
  return b;
}

std::string referenceIso(uint32_t epoch) {
  std::time_t t = static_cast<std::time_t>(epoch);
  std::tm u{};
  gmtime_r(&t, &u);
  char b[32];
  std::strftime(b, sizeof(b), "%Y-%m-%dT%H:%M:%SZ", &u);
  return b;
}
}  // namespace

// ===========================================================================
// Median3
TEST(median3_first_two_reads_pass_through) {
  Median3 m;
  CHECK(m.push(230.0f) == 230.0f);
  CHECK(m.push(240.0f) == 240.0f);
}

TEST(median3_third_read_gives_median) {
  Median3 m;
  m.push(230.0f);
  m.push(250.0f);
  CHECK(m.push(240.0f) == 240.0f);
}

TEST(median3_rejects_single_spike) {
  Median3 m;
  m.push(230.0f);
  m.push(400.0f);
  CHECK(m.push(231.0f) == 231.0f);
  CHECK(m.push(232.0f) == 232.0f);  // 400 still in the window, still rejected
}

TEST(median3_window_rolls) {
  Median3 m;
  m.push(1.0f);
  m.push(2.0f);
  m.push(3.0f);
  CHECK(m.push(10.0f) == 3.0f);   // window 10, 2, 3
  CHECK(m.push(11.0f) == 10.0f);  // window 10, 11, 3
  CHECK(m.push(12.0f) == 11.0f);  // window 10, 11, 12
}

TEST(median3_nan_read_ignored) {
  Median3 m;
  m.push(0.90f);
  m.push(0.92f);
  m.push(0.91f);
  CHECK(std::isnan(m.push(NAN)));
  CHECK(m.push(0.93f) == 0.92f);  // window 0.93, 0.92, 0.91: the NAN never entered
}

TEST(median3_nan_first_read) {
  Median3 m;
  CHECK(std::isnan(m.push(NAN)));
  CHECK(m.push(229.0f) == 229.0f);
}

TEST(median3_reset) {
  Median3 m;
  m.push(1.0f);
  m.push(2.0f);
  m.push(3.0f);
  m.reset();
  CHECK(m.push(50.0f) == 50.0f);
}

TEST(median3_static_median_all_orders) {
  CHECK(Median3::median(1, 2, 3) == 2);
  CHECK(Median3::median(1, 3, 2) == 2);
  CHECK(Median3::median(2, 1, 3) == 2);
  CHECK(Median3::median(2, 3, 1) == 2);
  CHECK(Median3::median(3, 1, 2) == 2);
  CHECK(Median3::median(3, 2, 1) == 2);
  CHECK(Median3::median(5, 5, 1) == 5);
}

// ===========================================================================
// cleanPower
TEST(clean_power_rejects_nan_negative_and_over_guard) {
  CHECK(std::isnan(cleanPower(NAN, 15000.0f, 0.0f)));
  CHECK(std::isnan(cleanPower(-0.1f, 15000.0f, 0.0f)));
  CHECK(std::isnan(cleanPower(15000.5f, 15000.0f, 0.0f)));
}

TEST(clean_power_guard_is_inclusive) {
  CHECK(cleanPower(15000.0f, 15000.0f, 0.0f) == 15000.0f);
  CHECK(cleanPower(0.0f, 15000.0f, 0.0f) == 0.0f);
}

TEST(clean_power_noise_floor_zero_is_off) {
  CHECK(cleanPower(0.4f, 15000.0f, 0.0f) == 0.4f);
}

TEST(clean_power_noise_floor_maps_low_reads_to_zero) {
  CHECK(cleanPower(4.9f, 15000.0f, 5.0f) == 0.0f);
  CHECK(cleanPower(5.0f, 15000.0f, 5.0f) == 5.0f);
  CHECK(cleanPower(800.0f, 15000.0f, 5.0f) == 800.0f);
}

// ===========================================================================
// Averager
TEST(averager_no_row_inside_one_window) {
  Averager a;
  Row r{};
  for (uint32_t s = 0; s < 8; ++s) CHECK(!a.add(T0 + s, 100.0f, 230.0f, 0.9f, r));
  CHECK(a.pendingSamples() == 8);
}

TEST(averager_full_window_means) {
  Averager a;
  Row r{};
  for (uint32_t s = 0; s < 8; ++s) {
    a.add(T0 + s, 100.0f * static_cast<float>(s + 1), 220.0f + static_cast<float>(s),
          0.80f + 0.02f * static_cast<float>(s), r);
  }
  CHECK(a.add(T0 + 8, 1.0f, 230.0f, 0.9f, r));
  CHECK(r.epoch == T0);
  CHECK(r.samples == 8);
  CHECK_NEAR(r.powerMeanW, 450.0, 1e-4);
  CHECK_NEAR(r.powerMaxW, 800.0, 1e-4);
  CHECK_NEAR(r.voltageMeanV, 223.5, 1e-4);
  CHECK_NEAR(r.pfMean, 0.87, 1e-5);
}

TEST(averager_empty_window_gives_no_row) {
  Averager a;
  Row r{};
  for (uint32_t s = 0; s < 8; ++s) CHECK(!a.add(T0 + s, NAN, NAN, NAN, r));
  CHECK(!a.add(T0 + 8, 100.0f, 230.0f, 0.9f, r));  // closes the empty window: nothing
  for (uint32_t s = 9; s < 16; ++s) a.add(T0 + s, 100.0f, 230.0f, 0.9f, r);
  CHECK(a.add(T0 + 16, 100.0f, 230.0f, 0.9f, r));  // next window has rows
  CHECK(r.epoch == T0 + 8);
  CHECK(r.samples == 8);
}

TEST(averager_skips_nan_power_reads) {
  Averager a;
  Row r{};
  a.add(T0 + 0, 100.0f, 230.0f, 0.9f, r);
  a.add(T0 + 1, NAN, 999.0f, 0.1f, r);  // whole read skipped, its V and PF too
  a.add(T0 + 2, 300.0f, 232.0f, 0.7f, r);
  a.add(T0 + 3, NAN, NAN, NAN, r);
  CHECK(a.add(T0 + 8, 0.0f, 230.0f, 0.9f, r));
  CHECK(r.samples == 2);
  CHECK_NEAR(r.powerMeanW, 200.0, 1e-4);
  CHECK_NEAR(r.powerMaxW, 300.0, 1e-4);
  CHECK_NEAR(r.voltageMeanV, 231.0, 1e-4);
  CHECK_NEAR(r.pfMean, 0.8, 1e-5);
}

TEST(averager_single_sample_window) {
  Averager a;
  Row r{};
  a.add(T0 + 5, 742.5f, 228.0f, 0.95f, r);
  CHECK(a.add(T0 + 9, 1.0f, 228.0f, 0.95f, r));
  CHECK(r.epoch == T0);
  CHECK(r.samples == 1);
  CHECK(r.powerMeanW == 742.5f);
  CHECK(r.powerMaxW == 742.5f);
  CHECK(r.voltageMeanV == 228.0f);
  CHECK(r.pfMean == 0.95f);
}

TEST(averager_tracks_max) {
  Averager a;
  Row r{};
  const float reads[8] = {120.0f, 2150.0f, 130.0f, 125.0f, 2140.0f, 0.0f, 118.0f, 121.0f};
  for (uint32_t s = 0; s < 8; ++s) a.add(T0 + s, reads[s], 230.0f, 0.9f, r);
  CHECK(a.add(T0 + 8, 0.0f, 230.0f, 0.9f, r));
  CHECK(r.powerMaxW == 2150.0f);
}

TEST(averager_max_when_all_reads_zero) {
  Averager a;
  Row r{};
  for (uint32_t s = 0; s < 8; ++s) a.add(T0 + s, 0.0f, 230.0f, 0.9f, r);
  CHECK(a.add(T0 + 8, 0.0f, 230.0f, 0.9f, r));
  CHECK(r.powerMaxW == 0.0f);
  CHECK(r.powerMeanW == 0.0f);
}

TEST(averager_max_first_read_largest) {
  Averager a;
  Row r{};
  a.add(T0, 900.0f, 230.0f, 0.9f, r);
  a.add(T0 + 1, 10.0f, 230.0f, 0.9f, r);
  CHECK(a.add(T0 + 8, 0.0f, 230.0f, 0.9f, r));
  CHECK(r.powerMaxW == 900.0f);
}

TEST(averager_missing_voltage_only_drops_voltage) {
  Averager a;
  Row r{};
  for (uint32_t s = 0; s < 8; ++s) a.add(T0 + s, 50.0f, NAN, 0.9f, r);
  CHECK(a.add(T0 + 8, 50.0f, 230.0f, 0.9f, r));
  CHECK(r.samples == 8);
  CHECK(std::isnan(r.voltageMeanV));
  CHECK_NEAR(r.pfMean, 0.9, 1e-6);
}

TEST(averager_missing_pf_only_drops_pf) {
  Averager a;
  Row r{};
  for (uint32_t s = 0; s < 8; ++s) a.add(T0 + s, 50.0f, 230.0f, NAN, r);
  CHECK(a.add(T0 + 8, 50.0f, 230.0f, 0.9f, r));
  CHECK(std::isnan(r.pfMean));
  CHECK(r.voltageMeanV == 230.0f);
}

TEST(averager_partial_voltage_mean_uses_valid_reads_only) {
  Averager a;
  Row r{};
  a.add(T0, 50.0f, 220.0f, 0.9f, r);
  a.add(T0 + 1, 50.0f, NAN, 0.9f, r);
  a.add(T0 + 2, 50.0f, 240.0f, 0.9f, r);
  CHECK(a.add(T0 + 8, 50.0f, 230.0f, 0.9f, r));
  CHECK(r.samples == 3);
  CHECK_NEAR(r.voltageMeanV, 230.0, 1e-4);
}

TEST(averager_windows_aligned_to_8s_epoch) {
  Averager a;
  Row r{};
  a.add(T0 + 13, 100.0f, 230.0f, 0.9f, r);  // window T0+8 .. T0+15
  CHECK(a.windowStart() == T0 + 8);
  CHECK(a.add(T0 + 16, 100.0f, 230.0f, 0.9f, r));
  CHECK(r.epoch == T0 + 8);
  CHECK(r.epoch % kWindowSec == 0);
}

TEST(averager_consecutive_windows) {
  Averager a;
  Row r{};
  std::vector<Row> out;
  for (uint32_t s = 0; s <= 24; ++s) {
    if (a.add(T0 + s, static_cast<float>(s), 230.0f, 0.9f, r)) out.push_back(r);
  }
  CHECK(out.size() == 3);
  CHECK(out[0].epoch == T0);
  CHECK(out[1].epoch == T0 + 8);
  CHECK(out[2].epoch == T0 + 16);
  CHECK_NEAR(out[1].powerMeanW, 11.5, 1e-4);  // reads 8..15
}

TEST(averager_drops_reads_before_clock_sync) {
  Averager a;
  Row r{};
  CHECK(!a.add(0, 100.0f, 230.0f, 0.9f, r));
  CHECK(!a.add(12345, 100.0f, 230.0f, 0.9f, r));
  CHECK(!a.add(kMinValidEpoch - 1, 100.0f, 230.0f, 0.9f, r));
  CHECK(!a.windowOpen());
  CHECK(!a.add(T0, 200.0f, 230.0f, 0.9f, r));  // first synced read opens a window
  CHECK(a.windowOpen());
  CHECK(a.add(T0 + 8, 0.0f, 230.0f, 0.9f, r));
  CHECK(r.samples == 1);  // the pre-sync reads never reached a row
  CHECK(r.powerMeanW == 200.0f);
}

TEST(averager_accepts_min_valid_epoch) {
  Averager a;
  Row r{};
  CHECK(!a.add(kMinValidEpoch, 10.0f, 230.0f, 0.9f, r));
  CHECK(a.windowOpen());
}

TEST(averager_gap_closes_window_with_its_own_reads) {
  Averager a;
  Row r{};
  a.add(T0, 100.0f, 230.0f, 0.9f, r);
  a.add(T0 + 1, 300.0f, 230.0f, 0.9f, r);
  CHECK(a.add(T0 + 600, 5.0f, 230.0f, 0.9f, r));  // 10 minutes later
  CHECK(r.epoch == T0);
  CHECK(r.samples == 2);
  CHECK_NEAR(r.powerMeanW, 200.0, 1e-4);
  CHECK(a.windowStart() == T0 + 600);
}

TEST(averager_clock_step_back_stays_in_open_window) {
  Averager a;
  Row r{};
  std::vector<Row> out;
  const uint32_t epochs[] = {T0 + 8, T0 + 9, T0 + 7, T0 + 10, T0 + 16};  // NTP steps back 2 s
  for (uint32_t e : epochs) {
    if (a.add(e, 100.0f, 230.0f, 0.9f, r)) out.push_back(r);
  }
  CHECK(out.size() == 1);
  CHECK(out[0].epoch == T0 + 8);
  CHECK(out[0].samples == 4);
}

TEST(averager_missed_reads_shrink_sample_count) {
  Averager a;
  Row r{};
  a.add(T0, 100.0f, 230.0f, 0.9f, r);
  a.add(T0 + 6, 100.0f, 230.0f, 0.9f, r);  // a blocking POST ate five seconds
  CHECK(a.add(T0 + 8, 100.0f, 230.0f, 0.9f, r));
  CHECK(r.samples == 2);
}

// ===========================================================================
// RowRing
TEST(ring_starts_empty_with_900_rows_of_room) {
  TelemetryRing ring;
  CHECK(ring.size() == 0);
  CHECK(ring.empty());
  CHECK(!ring.full());
  CHECK(TelemetryRing::capacity() == 900);
  CHECK(ring.droppedTotal() == 0);
}

TEST(ring_holds_two_hours_of_8s_rows) {
  CHECK(kRingRows * kWindowSec == 2 * 3600);
}

TEST(ring_fills_to_capacity_without_drops) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 900; ++i) CHECK(!ring.push(makeRow(T0 + 8 * i)));
  CHECK(ring.full());
  CHECK(ring.size() == 900);
  CHECK(ring.droppedTotal() == 0);
  CHECK(ring.at(0).epoch == T0);
  CHECK(ring.at(899).epoch == T0 + 8 * 899);
}

TEST(ring_overflow_drops_oldest) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 900; ++i) ring.push(makeRow(T0 + 8 * i));
  CHECK(ring.push(makeRow(T0 + 8 * 900)));
  CHECK(ring.size() == 900);
  CHECK(ring.droppedTotal() == 1);
  CHECK(ring.at(0).epoch == T0 + 8);
  CHECK(ring.at(899).epoch == T0 + 8 * 900);
}

TEST(ring_long_overflow_keeps_newest_900_in_order) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 2500; ++i) ring.push(makeRow(T0 + 8 * i));
  CHECK(ring.size() == 900);
  CHECK(ring.droppedTotal() == 1600);
  bool ordered = true;
  for (size_t i = 0; i < ring.size(); ++i) {
    if (ring.at(i).epoch != T0 + 8 * (1600 + static_cast<uint32_t>(i))) ordered = false;
  }
  CHECK(ordered);
}

TEST(ring_wraps_around_storage) {
  RowRing<4> ring;
  for (uint32_t i = 0; i < 4; ++i) ring.push(makeRow(i));
  CHECK(ring.dropFront(3) == 3);
  ring.push(makeRow(4));
  ring.push(makeRow(5));
  ring.push(makeRow(6));
  CHECK(ring.size() == 4);
  CHECK(ring.at(0).epoch == 3);
  CHECK(ring.at(1).epoch == 4);
  CHECK(ring.at(2).epoch == 5);
  CHECK(ring.at(3).epoch == 6);
  CHECK(ring.push(makeRow(7)));  // wrapped and full: oldest (3) dropped
  CHECK(ring.at(0).epoch == 4);
  CHECK(ring.at(3).epoch == 7);
}

TEST(ring_drain_partial_keeps_order) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 100; ++i) ring.push(makeRow(T0 + 8 * i));
  CHECK(ring.dropFront(60) == 60);
  CHECK(ring.size() == 40);
  CHECK(ring.at(0).epoch == T0 + 8 * 60);
  CHECK(ring.at(39).epoch == T0 + 8 * 99);
}

TEST(ring_drain_more_than_size_empties) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 3; ++i) ring.push(makeRow(T0 + 8 * i));
  CHECK(ring.dropFront(60) == 3);
  CHECK(ring.empty());
  CHECK(ring.dropFront(1) == 0);
}

TEST(ring_drain_zero_is_noop) {
  TelemetryRing ring;
  ring.push(makeRow(T0));
  CHECK(ring.dropFront(0) == 0);
  CHECK(ring.size() == 1);
}

TEST(ring_push_after_full_drain_starts_clean) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 905; ++i) ring.push(makeRow(T0 + 8 * i));
  ring.dropFront(900);
  CHECK(ring.empty());
  ring.push(makeRow(T0 + 8 * 1000));
  CHECK(ring.size() == 1);
  CHECK(ring.at(0).epoch == T0 + 8 * 1000);
}

TEST(ring_clear) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 10; ++i) ring.push(makeRow(T0 + 8 * i));
  ring.clear();
  CHECK(ring.empty());
  ring.push(makeRow(T0));
  CHECK(ring.at(0).epoch == T0);
}

TEST(ring_capacity_one) {
  RowRing<1> ring;
  CHECK(!ring.push(makeRow(1)));
  CHECK(ring.push(makeRow(2)));
  CHECK(ring.size() == 1);
  CHECK(ring.at(0).epoch == 2);
}

// ===========================================================================
// formatIsoUtc
TEST(iso_known_dates) {
  CHECK_STR(iso(0), "1970-01-01T00:00:00Z");
  CHECK_STR(iso(T0), "2027-01-15T08:00:00Z");
  CHECK_STR(iso(1700000000UL), "2023-11-14T22:13:20Z");
  CHECK_STR(iso(951782400UL), "2000-02-29T00:00:00Z");
  CHECK_STR(iso(4294967295UL), "2106-02-07T06:28:15Z");
}

TEST(iso_shape_is_utc_with_z) {
  CHECK(isIsoShape(iso(T0 + 12345).c_str()));
  CHECK(iso(T0).back() == 'Z');
}

TEST(iso_matches_gmtime_over_whole_uint32_range) {
  int mismatches = 0;
  for (uint64_t e = 0; e <= 0xFFFFFFFFULL; e += 99991ULL) {
    if (iso(static_cast<uint32_t>(e)) != referenceIso(static_cast<uint32_t>(e))) ++mismatches;
  }
  CHECK(mismatches == 0);
}

TEST(iso_matches_gmtime_at_month_and_year_edges) {
  int mismatches = 0;
  for (int year = 1970; year < 2106; ++year) {
    for (int month = 0; month < 12; ++month) {
      std::tm t{};
      t.tm_year = year - 1900;
      t.tm_mon = month;
      t.tm_mday = 1;
      const int64_t first = static_cast<int64_t>(timegm(&t));
      for (int64_t e : {first - 1, first, first + 86399}) {
        if (e < 0 || e > 0xFFFFFFFFLL) continue;
        if (iso(static_cast<uint32_t>(e)) != referenceIso(static_cast<uint32_t>(e))) ++mismatches;
      }
    }
  }
  CHECK(mismatches == 0);
}

// ===========================================================================
// buildPayload
TEST(payload_empty_ring) {
  TelemetryRing ring;
  char buf[kPayloadBytes];
  CHECK(buildPayload(ring, buf, sizeof(buf)) == 0);
  CHECK_STR(buf, "{\"readings\":[]}");
}

TEST(payload_single_row_exact_text) {
  TelemetryRing ring;
  ring.push(makeRow(T0, 123.25f, 250.5f, 229.5f, 0.875f));
  char buf[kPayloadBytes];
  CHECK(buildPayload(ring, buf, sizeof(buf)) == 1);
  CHECK_STR(buf,
            "{\"readings\":[{\"recorded_at\":\"2027-01-15T08:00:00Z\",\"active_power_w\":123.25,"
            "\"max_power_w\":250.50,\"voltage_v\":229.50,\"power_factor\":0.875}]}");
}

TEST(payload_field_names_match_contract) {
  TelemetryRing ring;
  ring.push(makeRow(T0));
  char buf[kPayloadBytes];
  buildPayload(ring, buf, sizeof(buf));
  const std::string s = buf;
  CHECK(s.rfind("{\"readings\":[", 0) == 0);
  CHECK(countOf(s, "\"recorded_at\":") == 1);
  CHECK(countOf(s, "\"active_power_w\":") == 1);
  CHECK(countOf(s, "\"max_power_w\":") == 1);
  CHECK(countOf(s, "\"voltage_v\":") == 1);
  CHECK(countOf(s, "\"power_factor\":") == 1);
  CHECK(countOf(s, "\":") == 6);  // "readings" + the five fields, nothing else
}

TEST(payload_recorded_at_is_iso_utc) {
  TelemetryRing ring;
  ring.push(makeRow(T0 + 8 * 1234));
  char buf[kPayloadBytes];
  buildPayload(ring, buf, sizeof(buf));
  const std::string s = buf;
  const size_t at = s.find("\"recorded_at\":\"") + std::strlen("\"recorded_at\":\"");
  CHECK(isIsoShape(s.substr(at, kIsoLen).c_str()));
  CHECK_STR(s.substr(at, kIsoLen), referenceIso(T0 + 8 * 1234));
}

TEST(payload_optional_fields_absent_when_missing) {
  TelemetryRing ring;
  ring.push(makeRow(T0, 10.0f, 12.0f, NAN, NAN));
  char buf[kPayloadBytes];
  CHECK(buildPayload(ring, buf, sizeof(buf)) == 1);
  CHECK_STR(buf,
            "{\"readings\":[{\"recorded_at\":\"2027-01-15T08:00:00Z\",\"active_power_w\":10.00,"
            "\"max_power_w\":12.00}]}");
}

TEST(payload_voltage_absent_pf_present) {
  TelemetryRing ring;
  ring.push(makeRow(T0, 10.0f, 12.0f, NAN, 0.5f));
  char buf[kPayloadBytes];
  buildPayload(ring, buf, sizeof(buf));
  const std::string s = buf;
  CHECK(countOf(s, "voltage_v") == 0);
  CHECK(countOf(s, "\"power_factor\":0.500") == 1);
}

TEST(payload_pf_outside_0_1_to_1_left_out) {
  TelemetryRing ring;
  ring.push(makeRow(T0, 50.0f, 60.0f, 230.0f, 0.05f));
  ring.push(makeRow(T0 + 8, 50.0f, 60.0f, 230.0f, 0.1f));
  ring.push(makeRow(T0 + 16, 50.0f, 60.0f, 230.0f, 1.0f));
  ring.push(makeRow(T0 + 24, 50.0f, 60.0f, 230.0f, 1.2f));
  ring.push(makeRow(T0 + 32, 50.0f, 60.0f, 230.0f, -0.5f));
  char buf[kPayloadBytes];
  CHECK(buildPayload(ring, buf, sizeof(buf)) == 5);
  const std::string s = buf;
  CHECK(countOf(s, "\"power_factor\"") == 2);
  CHECK(countOf(s, "\"power_factor\":0.100") == 1);
  CHECK(countOf(s, "\"power_factor\":1.000") == 1);
  CHECK(countOf(s, "\"voltage_v\"") == 5);
}

TEST(payload_infinite_optional_values_left_out) {
  TelemetryRing ring;
  ring.push(makeRow(T0, 50.0f, 60.0f, INFINITY, INFINITY));
  char buf[kPayloadBytes];
  buildPayload(ring, buf, sizeof(buf));
  const std::string s = buf;
  CHECK(countOf(s, "inf") == 0);
  CHECK(countOf(s, "voltage_v") == 0);
  CHECK(JsonCheck(buf).valid());
}

TEST(payload_number_rounding) {
  TelemetryRing ring;
  ring.push(makeRow(T0, 100.0f + 1.0f / 3.0f, 0.0f, 229.876f, 0.91234f));
  char buf[kPayloadBytes];
  buildPayload(ring, buf, sizeof(buf));
  const std::string s = buf;
  CHECK(countOf(s, "\"active_power_w\":100.33,") == 1);
  CHECK(countOf(s, "\"max_power_w\":0.00,") == 1);
  CHECK(countOf(s, "\"voltage_v\":229.88,") == 1);
  CHECK(countOf(s, "\"power_factor\":0.912}") == 1);
}

TEST(payload_caps_at_60_rows_oldest_first) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 100; ++i) ring.push(makeRow(T0 + 8 * i));
  char buf[kPayloadBytes];
  CHECK(buildPayload(ring, buf, sizeof(buf)) == 60);
  const std::string s = buf;
  CHECK(countOf(s, "\"recorded_at\"") == 60);
  CHECK(countOf(s, iso(T0)) == 1);                 // oldest row first
  CHECK(countOf(s, iso(T0 + 8 * 59)) == 1);        // 60th row included
  CHECK(countOf(s, iso(T0 + 8 * 60)) == 0);        // 61st row waits
  CHECK(s.find(iso(T0)) < s.find(iso(T0 + 8)));
  CHECK(JsonCheck(buf).valid());
}

TEST(payload_exactly_60_rows) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 60; ++i) ring.push(makeRow(T0 + 8 * i));
  char buf[kPayloadBytes];
  CHECK(buildPayload(ring, buf, sizeof(buf)) == 60);
}

TEST(payload_max_rows_argument_never_exceeds_60) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 100; ++i) ring.push(makeRow(T0 + 8 * i));
  char buf[kPayloadBytes];
  CHECK(buildPayload(ring, buf, sizeof(buf), 5) == 5);
  CHECK(countOf(buf, "\"recorded_at\"") == 5);
  CHECK(buildPayload(ring, buf, sizeof(buf), 500) == 60);
}

TEST(payload_60_worst_case_rows_fit_the_buffer) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 60; ++i) ring.push(makeRow(T0 + 8 * i, 15000.0f, 15000.0f, 260.0f, 1.0f));
  char buf[kPayloadBytes];
  CHECK(buildPayload(ring, buf, sizeof(buf)) == 60);
  CHECK(std::strlen(buf) < kPayloadBytes);
  CHECK(JsonCheck(buf).valid());
}

TEST(payload_small_buffer_keeps_whole_rows_only) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 10; ++i) ring.push(makeRow(T0 + 8 * i));
  char one[512];
  buildPayload(ring, one, sizeof(one), 1);
  const size_t oneRowLen = std::strlen(one);  // head + one row + tail
  std::vector<char> buf(oneRowLen * 2);       // room for two rows, not three
  const size_t rows = buildPayload(ring, buf.data(), buf.size());
  CHECK(rows == 2);
  CHECK(JsonCheck(buf.data()).valid());
  CHECK(std::string(buf.data()).substr(std::strlen(buf.data()) - 2) == "]}");
}

TEST(payload_buffer_too_small_for_any_row) {
  TelemetryRing ring;
  ring.push(makeRow(T0));
  char buf[40];
  CHECK(buildPayload(ring, buf, sizeof(buf)) == 0);
  CHECK_STR(buf, "{\"readings\":[]}");
  char tiny[8];
  CHECK(buildPayload(ring, tiny, sizeof(tiny)) == 0);
  CHECK(tiny[0] == '\0');
  CHECK(buildPayload(ring, nullptr, 100) == 0);
}

TEST(payload_does_not_change_the_ring) {
  TelemetryRing ring;
  for (uint32_t i = 0; i < 70; ++i) ring.push(makeRow(T0 + 8 * i));
  char buf[kPayloadBytes];
  buildPayload(ring, buf, sizeof(buf));
  CHECK(ring.size() == 70);
  CHECK(ring.at(0).epoch == T0);
}

TEST(payload_is_valid_json_for_mixed_rows) {
  TelemetryRing ring;
  ring.push(makeRow(T0, 0.0f, 0.0f, NAN, NAN));
  ring.push(makeRow(T0 + 8, 2200.5f, 2310.0f, 221.0f, 0.99f));
  ring.push(makeRow(T0 + 16, 3.0f, 4.0f, 230.0f, 0.02f));
  char buf[kPayloadBytes];
  CHECK(buildPayload(ring, buf, sizeof(buf)) == 3);
  CHECK(JsonCheck(buf).valid());
  CHECK(!JsonCheck("{\"readings\":[{\"a\":1,}]}").valid());  // the checker itself rejects junk
  CHECK(!JsonCheck("{\"readings\":[{\"a\":nan}]}").valid());
}

// ===========================================================================
// Uploader
TEST(uploader_first_attempt_is_immediate) {
  Uploader u;
  CHECK(u.shouldAttempt(0, true, 1));
  CHECK(u.shouldAttempt(123456, true, 1));
}

TEST(uploader_no_wifi_means_no_attempt_and_no_change) {
  Uploader u;
  CHECK(!u.shouldAttempt(1000, false, 900));
  CHECK(u.authFailures() == 0);
  CHECK(!u.stopped());
  CHECK(u.shouldAttempt(1000, true, 900));  // Wi-Fi back: try at once
}

TEST(uploader_nothing_pending_no_attempt) {
  Uploader u;
  CHECK(!u.shouldAttempt(1000, true, 0));
}

TEST(uploader_2xx_drops_sent_rows) {
  for (int code : {200, 201, 204, 299}) {
    Uploader u;
    const UploadAction a = u.onResponse(code, 37, 1000);
    CHECK(a.result == UploadResult::Accepted);
    CHECK(a.dropRows == 37);
    CHECK(!a.wipeToken);
  }
}

TEST(uploader_waits_8s_between_posts) {
  Uploader u;
  u.onResponse(200, 1, 10000);
  CHECK(!u.shouldAttempt(10000, true, 1));
  CHECK(!u.shouldAttempt(17999, true, 1));
  CHECK(u.shouldAttempt(18000, true, 1));
}

TEST(uploader_429_keeps_rows_and_backs_off_30s) {
  Uploader u;
  const UploadAction a = u.onResponse(429, 60, 50000);
  CHECK(a.result == UploadResult::RateLimited);
  CHECK(a.dropRows == 0);
  CHECK(!a.wipeToken);
  CHECK(u.nextAttemptMs() == 80000);
  CHECK(!u.shouldAttempt(58000, true, 60));  // normal interval is not enough
  CHECK(!u.shouldAttempt(79999, true, 60));
  CHECK(u.shouldAttempt(80000, true, 60));
}

TEST(uploader_success_after_429_returns_to_8s) {
  Uploader u;
  u.onResponse(429, 60, 0);
  u.onResponse(200, 60, 30000);
  CHECK(u.shouldAttempt(38000, true, 1));
}

TEST(uploader_5xx_keeps_rows_and_retries_next_interval) {
  for (int code : {500, 502, 503, 504, 599}) {
    Uploader u;
    const UploadAction a = u.onResponse(code, 60, 1000);
    CHECK(a.result == UploadResult::RetryLater);
    CHECK(a.dropRows == 0);
    CHECK(!a.wipeToken);
    CHECK(!u.shouldAttempt(8999, true, 60));
    CHECK(u.shouldAttempt(9000, true, 60));
  }
}

TEST(uploader_no_response_keeps_rows) {
  for (int code : {0, -1, -4, -11}) {  // HTTPClient error codes are negative
    Uploader u;
    const UploadAction a = u.onResponse(code, 12, 1000);
    CHECK(a.result == UploadResult::NoResponse);
    CHECK(a.dropRows == 0);
    CHECK(!a.wipeToken);
    CHECK(u.shouldAttempt(9000, true, 12));
  }
}

TEST(uploader_other_codes_keep_rows) {
  for (int code : {100, 301, 302, 404, 405, 408, 409}) {
    Uploader u;
    const UploadAction a = u.onResponse(code, 12, 1000);
    CHECK(a.result == UploadResult::RetryLater);
    CHECK(a.dropRows == 0);
  }
}

TEST(uploader_refused_batch_is_dropped) {
  for (int code : {400, 413, 422}) {
    Uploader u;
    const UploadAction a = u.onResponse(code, 60, 1000);
    CHECK(a.result == UploadResult::BatchRejected);
    CHECK(a.dropRows == 60);
    CHECK(!a.wipeToken);
    CHECK(!u.stopped());
  }
}

TEST(uploader_401_and_403_keep_rows_and_count) {
  Uploader u;
  UploadAction a = u.onResponse(401, 5, 0);
  CHECK(a.result == UploadResult::AuthRejected);
  CHECK(a.dropRows == 0);
  CHECK(!a.wipeToken);
  CHECK(u.authFailures() == 1);
  a = u.onResponse(403, 5, 8000);
  CHECK(a.result == UploadResult::AuthRejected);
  CHECK(u.authFailures() == 2);
  CHECK(u.shouldAttempt(16000, true, 5));
}

TEST(uploader_token_wiped_after_5_consecutive_auth_errors) {
  Uploader u;
  uint32_t t = 0;
  for (int i = 0; i < 4; ++i, t += 8000) {
    const UploadAction a = u.onResponse(i % 2 ? 403 : 401, 5, t);
    CHECK(!a.wipeToken);
    CHECK(!u.stopped());
  }
  const UploadAction a = u.onResponse(401, 5, t);
  CHECK(a.result == UploadResult::TokenWiped);
  CHECK(a.wipeToken);
  CHECK(a.dropRows == 0);
  CHECK(u.stopped());
  CHECK(!u.shouldAttempt(t + 8000, true, 5));
  CHECK(!u.shouldAttempt(t + 3600000, true, 5));  // stays stopped
}

TEST(uploader_2xx_resets_the_auth_streak) {
  Uploader u;
  for (int i = 0; i < 4; ++i) u.onResponse(401, 5, 0);
  u.onResponse(200, 5, 0);
  CHECK(u.authFailures() == 0);
  for (int i = 0; i < 4; ++i) CHECK(!u.onResponse(401, 5, 0).wipeToken);
  CHECK(u.onResponse(401, 5, 0).wipeToken);
}

TEST(uploader_other_replies_break_the_auth_streak) {
  for (int code : {429, 500, 400, 404}) {
    Uploader u;
    for (int i = 0; i < 4; ++i) u.onResponse(403, 5, 0);
    u.onResponse(code, 5, 0);
    CHECK(u.authFailures() == 0);
    CHECK(!u.onResponse(403, 5, 0).wipeToken);
  }
}

TEST(uploader_no_response_does_not_break_the_auth_streak) {
  Uploader u;
  for (int i = 0; i < 4; ++i) u.onResponse(401, 5, 0);
  u.onResponse(-1, 5, 0);  // Wi-Fi dropped mid-request
  CHECK(u.authFailures() == 4);
  CHECK(u.onResponse(401, 5, 0).wipeToken);
}

TEST(uploader_resume_after_new_pairing) {
  Uploader u;
  for (int i = 0; i < 5; ++i) u.onResponse(401, 5, 0);
  CHECK(u.stopped());
  u.resume();
  CHECK(!u.stopped());
  CHECK(u.authFailures() == 0);
  CHECK(u.shouldAttempt(1, true, 5));
}

TEST(uploader_handles_millis_wraparound) {
  Uploader u;
  const uint32_t nearWrap = 0xFFFFFFFFUL - 5000;  // 49.7 days of uptime
  u.onResponse(429, 1, nearWrap);                  // retry time wraps past 0
  CHECK(!u.shouldAttempt(0xFFFFFFFFUL, true, 1));
  CHECK(!u.shouldAttempt(24998, true, 1));
  CHECK(u.shouldAttempt(24999, true, 1));
  u.onResponse(200, 1, 0xFFFFFFF0UL);
  CHECK(!u.shouldAttempt(7000, true, 1));
  CHECK(u.shouldAttempt(7984, true, 1));
}

TEST(uploader_result_names) {
  CHECK_STR(resultName(UploadResult::Accepted), "accepted");
  CHECK_STR(resultName(UploadResult::RateLimited), "rate limited");
  CHECK_STR(resultName(UploadResult::AuthRejected), "token rejected");
  CHECK_STR(resultName(UploadResult::TokenWiped), "token wiped");
  CHECK_STR(resultName(UploadResult::BatchRejected), "batch rejected");
  CHECK_STR(resultName(UploadResult::RetryLater), "retry later");
  CHECK_STR(resultName(UploadResult::NoResponse), "no response");
}

// ===========================================================================
// Whole pipeline, one simulated second at a time: reads -> averager -> ring
// -> payload -> uploader, with a pre-sync start and a 2.5 hour Wi-Fi outage.
TEST(pipeline_outage_overflow_then_drain) {
  Averager avg;
  TelemetryRing ring;
  Uploader up;
  static char buf[kPayloadBytes];

  const uint32_t syncAt = 30;                  // NTP syncs 30 s after boot
  const uint32_t outageStart = 600;            // Wi-Fi drops at 10 min
  const uint32_t outageEnd = 600 + 9000;       // and returns 2.5 h later
  const uint32_t total = outageEnd + 900;      // run 15 min more
  const uint32_t bootEpoch = T0 + 3;           // not window aligned on purpose

  std::vector<uint32_t> received;
  size_t emitted = 0;
  size_t posts = 0;
  size_t maxRowsInPost = 0;
  uint32_t drainedAt = 0;

  for (uint32_t s = 0; s < total; ++s) {
    const uint32_t ms = s * 1000;
    const uint32_t epoch = s >= syncAt ? bootEpoch + s : 0;
    Row r{};
    if (avg.add(epoch, 100.0f + static_cast<float>(s % 7), 230.0f, 0.9f, r)) {
      ++emitted;
      ring.push(r);
    }
    const bool wifi = s < outageStart || s >= outageEnd;
    if (up.shouldAttempt(ms, wifi, ring.size())) {
      const size_t n = buildPayload(ring, buf, sizeof(buf));
      CHECK(JsonCheck(buf).valid());
      for (size_t i = 0; i < n; ++i) received.push_back(ring.at(i).epoch);
      const UploadAction a = up.onResponse(200, n, ms);
      ring.dropFront(a.dropRows);
      ++posts;
      if (n > maxRowsInPost) maxRowsInPost = n;
      if (s > outageEnd && drainedAt == 0 && ring.size() <= 1) drainedAt = s;
    }
  }

  // Every row is accounted for: delivered, dropped by overflow, or waiting.
  CHECK(received.size() + ring.droppedTotal() + ring.size() == emitted);
  // 9000 s of outage = 1125 windows; the ring keeps 900 of them.
  CHECK(ring.droppedTotal() >= 224 && ring.droppedTotal() <= 226);
  CHECK(maxRowsInPost == kMaxRowsPerPost);
  // 900 backlog rows drain in 15 posts of 60, one per 8 s: about 2 minutes.
  CHECK(drainedAt > outageEnd && drainedAt - outageEnd <= 150);

  bool increasing = true;
  bool aligned = true;
  for (size_t i = 0; i < received.size(); ++i) {
    if (received[i] % kWindowSec != 0) aligned = false;
    if (i > 0 && received[i] <= received[i - 1]) increasing = false;
  }
  CHECK(increasing);  // no duplicates, no reordering
  CHECK(aligned);
  CHECK(!received.empty() && received.front() >= bootEpoch + syncAt - kWindowSec);
  CHECK(posts > 0);
}

TEST(pipeline_server_errors_lose_nothing) {
  Averager avg;
  TelemetryRing ring;
  Uploader up;
  static char buf[kPayloadBytes];
  std::vector<uint32_t> received;
  size_t emitted = 0;
  const int replies[] = {503, -1, 429, 500, 200};
  size_t replyIdx = 0;

  for (uint32_t s = 0; s < 1800; ++s) {
    Row r{};
    if (avg.add(T0 + s, 500.0f, 230.0f, 0.9f, r)) {
      ++emitted;
      ring.push(r);
    }
    if (up.shouldAttempt(s * 1000, true, ring.size())) {
      const size_t n = buildPayload(ring, buf, sizeof(buf));
      const int code = replies[replyIdx % 5];
      ++replyIdx;
      if (code == 200) {
        for (size_t i = 0; i < n; ++i) received.push_back(ring.at(i).epoch);
      }
      ring.dropFront(up.onResponse(code, n, s * 1000).dropRows);
    }
  }
  CHECK(ring.droppedTotal() == 0);
  CHECK(received.size() + ring.size() == emitted);
  bool increasing = true;
  for (size_t i = 1; i < received.size(); ++i) {
    if (received[i] <= received[i - 1]) increasing = false;
  }
  CHECK(increasing);
}

// ===========================================================================
int main() {
  int failedTests = 0;
  for (const TestCase& t : registry()) {
    g_currentFailed = false;
    t.fn();
    std::printf("%s %s\n", g_currentFailed ? "FAIL" : "ok  ", t.name);
    if (g_currentFailed) ++failedTests;
  }
  std::printf("\n%zu tests, %d checks, %d failed tests, %d failed checks\n", registry().size(),
              g_checks, failedTests, g_failedChecks);
  return failedTests == 0 ? 0 : 1;
}
