// Feeds a tick CSV (t_ms,bid,ask,day) through one registry module exactly as
// the EA does (history add, module OnQuote, Reset on a new day) and prints
// one line per signal: ordinal_in_file,direction,sl_ticks,tp_ticks.
#include "mql5_shim.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include "TSM_Str03.mqh"
#include "TSM_Str04.mqh"
#include "TSM_Str05.mqh"
#include "TSM_Str16.mqh"
#include "TSM_SessionClock.mqh"

static CTsmHistory g_h;
static CTsmStr03 g_s3;
static CTsmStr04 g_s4;
static CTsmStr05 g_s5;
static CTsmStr16 g_s16;

int main(int argc, char **argv) {
  if (argc >= 2 && !std::strcmp(argv[1], "CLOCK")) {   // utc_ms per line -> mask,blackout,weekday
    long u;
    while (std::scanf("%ld", &u) == 1)
      std::printf("%d,%d,%d\n", TSM_ActiveSessions(u), TSM_InUsReleaseBlackout(u) ? 1 : 0, TSM_UtcWeekday(u));
    return 0;
  }
  if (argc < 4) { std::fprintf(stderr, "usage: driver module tick params...\n"); return 2; }
  if (!std::strcmp(argv[1], "STR16")) {   // params: period dev lwma tf_min filt gate -> setup,gate,lower,upper per quote
    double tk = std::atof(argv[2]);
    g_s16.Configure(std::atoi(argv[3]), std::atof(argv[4]), std::atoi(argv[5]) != 0, std::atoi(argv[6]),
                    std::atof(argv[7]), std::atof(argv[8]));
    g_s16.ResetState(tk);
    long t; double bid, ask; long day;
    while (std::scanf("%ld,%lf,%lf,%ld", &t, &bid, &ask, &day) == 4) {
      bool g = false;
      int d = g_s16.OnQuote(t, bid, ask, day, g);
      if (g_s16.m_bands_valid) std::printf("%d,%d,%.17g,%.17g\n", d, g ? 1 : 0, g_s16.m_lower, g_s16.m_upper);
      else std::printf("%d,%d,nan,nan\n", d, g ? 1 : 0);
    }
    return 0;
  }
  const char *mod = argv[1];
  double tick = std::atof(argv[2]);
  auto P = [&](int k) { return std::atof(argv[3 + k]); };
  if (!std::strcmp(mod, "STR03")) g_s3.Configure((long)P(0), P(1), P(2), P(3), P(4), P(5));
  else if (!std::strcmp(mod, "STR04")) g_s4.Configure((int)P(0), P(1), P(2), P(3), P(4) != 0.0, P(5), P(6));
  else if (!std::strcmp(mod, "STR05")) g_s5.Configure((long)P(0), P(1), P(2), P(3));
  else { std::fprintf(stderr, "unknown module\n"); return 2; }
  long t; double bid, ask; long day, prev_day = -1, n = 0;
  while (std::scanf("%ld,%lf,%lf,%ld", &t, &bid, &ask, &day) == 4) {
    if (day != prev_day) {
      g_h.Reset(tick); g_s3.ResetState(tick); g_s4.ResetState(tick); g_s5.ResetState(tick);
      prev_day = day;
    }
    long i = g_h.Add(t, bid, ask);
    STsmSignal s;
    if (!std::strcmp(mod, "STR03")) g_s3.OnQuote(g_h, i, s);
    else if (!std::strcmp(mod, "STR04")) g_s4.OnQuote(g_h, i, s);
    else g_s5.OnQuote(g_h, i, s);
    if (s.direction != 0) std::printf("%ld,%d,%.17g,%.17g\n", n, s.direction, s.sl_ticks, s.tp_ticks);
    n++;
  }
  return 0;
}
