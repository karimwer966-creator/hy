//+------------------------------------------------------------------+
//|                                  QuantumSMC_Gold_Unified.mq5     |
//|  XAUUSD: MTF map + Institutional SMC engine. Analysis only.      |
//|  Note: MTF map uses simple TR average ATR; chart uses Wilder ATR.|
//|  Backtest counters are In-Sample diagnostics, validate OOS.      |
//|  v16: Smart Breakout / Fakeout / Retest / Reversal engine.       |
//|  v17: Advanced Order Flow engine (delta streaks, stacked imbal-  |
//|       ances, effort/result VSA, climaxes, sweep-delta flips,     |
//|       Value Area VAH/VAL, EQH/EQL) + HCCE 10-check confirmation  |
//|       engine + expanded intelligence dashboard.                  |
//+------------------------------------------------------------------+
#property copyright "Quantum SMC Gold AI"
#property version   "17.00"
#property indicator_chart_window
#property indicator_buffers 12
#property indicator_plots   4
#property indicator_label1  "EMA Fast"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_label2  "EMA Slow"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrOrangeRed
#property indicator_width2  2
#property indicator_label3  "VWAP"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrGold
#property indicator_style3  STYLE_DOT
#property indicator_label4  "Est. Tick-Vol POC (Proxy)"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrAqua
#property indicator_style4  STYLE_DASH
#include <Arrays\ArrayObj.mqh>
#define DYN        "QSMC15_"
#define PNL        "QSMC15P_"
#define POC_BINS   15000
#define NTF        8
#define HIST_BLOCK 64
enum ENUM_ZONEVIEW   { VIEW_MTF, VIEW_CHART, VIEW_BOTH };
enum ENUM_DST_MODE   { DST_NONE, DST_US, DST_EU };
enum ENUM_ENTRY_MODE { MODE_REJECTION, MODE_MSS_FVG, MODE_HYBRID };
//================ INPUTS ================
input group "=== AI EXPORT ==="
input bool   InpEnableAIBridge        = true;
input string InpAIPayloadKey          = "P";
input group "=== MTF MAP ==="
input int    InpSwing                 = 3;      // MTF & External Swing strength
input int    InpInternalSwing         = 2;      // Internal M5 MSS Swing strength
input int    InpMapMinScore           = 25;     // Min MTF zone score
input double InpMergeATR              = 0.50;   // Merge gap (x ATR M15)
input double InpMaxWidth              = 1.00;   // Max zone width (x ATR H1)
input double InpRangeATR              = 4.0;    // Map range (x ATR D1)
input int    InpShowSide              = 3;      // MTF zones each side
input group "=== CHART ZONES & SCORE (Timeouts in M5-bar eq.) ==="
input int    InpMinGoldenScore        = 70;
input int    InpMinTradeScore         = 58;
input double InpScoreDenom            = 145.0;  // Raw points that map to score 100
input double InpMaxZoneDistATR        = 3.5;
input double InpVolumeImpulseMult     = 1.35;
input double InpImpulseBodyATR        = 0.80;
input double InpGoldPsychStep         = 10.0;
input double InpGoldMajorStep         = 50.0;
input bool   InpOBFullCandle          = false;
input bool   InpEnableBreakers        = true;
input bool   InpMitigationByClose     = true;
input int    InpMaxTestsBeforeDead    = 3;
input int    InpZoneMaxAge            = 500;    // Max zone age (M5-bar eq.)
input bool   InpLogScoreHistogram     = false;  // Print zone score distribution on rebuild
input group "=== ENTRY, RISK & COST MODEL ==="
input ENUM_ENTRY_MODE InpEntryMode    = MODE_HYBRID; // Entry Confirmation Mode
input double InpMinRejectionWickRatio = 0.38;
input double InpMinTriggerRangeATR    = 0.35;
input double InpMinRiskATR            = 0.45;
input double InpMaxRiskATR            = 3.20;
input double InpMinRR1                = 2.0;
input double InpRR2                   = 3.5;
input double InpSLBufferATR           = 0.25;
input bool   InpRequireRoom           = true;
input int    InpRetestTimeout         = 40;     // Retest / MSS timeout (M5-bar eq.)
input int    InpMaxTradeBars          = 90;     // Max trade duration (M5-bar eq.)
input int    InpMaxSpreadPoints       = 320;
input int    InpFallbackSpreadPts     = 20;     // Default spread pts if history spread == 0
input double InpPlanDistATR           = 8.0;
input double InpCommPriceRT           = 0.00;   // Round-trip commission in price (e.g. 0.07 = $7/lot XAU)
input double InpSlippagePoints        = 0.0;    // Expected slippage per fill (points)
input group "=== ORDER FLOW PROXY ==="
input double InpAbsorptionVolMult     = 1.50;
input double InpAbsorptionWickRatio   = 0.50;
input int    InpDivValidBars          = 12;     // Divergence validity (M5-bar eq.)
input group "=== ADVANCED ORDER FLOW & DASHBOARD (v17) ==="
input bool   InpOFAdvanced            = true;   // Enable Advanced Order Flow engine
input double InpClimaxVolMult         = 2.20;   // Climax: volume (x avg20)
input double InpClimaxRangeATR        = 1.60;   // Climax: range (x ATR)
input int    InpStackImbBars          = 2;      // Stacked delta imbalance: min bars
input double InpImbDeltaRatio         = 0.62;   // Imbalance: |delta|/volume per bar
input int    InpCvdSlopeBars          = 6;      // CVD regime slope window (closed bars)
input double InpVaPercent             = 70.0;   // Value Area percent (expansion around POC)
input int    InpDeltaFlipLookback     = 3;      // Bars after sweep for delta flip (closed bars)
input bool   InpShowVALines           = true;   // Draw VAH/VAL lines
input bool   InpShowOFPanel           = true;   // Show Order Flow dashboard section
input bool   InpShowConfEngine        = true;   // Show HCCE confirmation section
input group "=== DEAD TIME, DST & NEWS ==="
input bool   InpBlockInDeadTime       = true;
input bool   InpAutoGMTOffset         = true;
input int    InpServerGMTOffset       = 2;      // Winter base GMT offset (used in Tester / fallback)
input ENUM_DST_MODE InpHistDST        = DST_US; // Server DST schedule for historical alignment
input string InpDeadWindowsGMT        = "21:30-00:30,11:30-12:45";
input string InpKillzoneWindowsGMT    = "07:00-10:30,12:30-16:00";
input bool   InpUseEconomicCalendar   = true;
input string InpNewsEventsGMT         = "";     // "YYYY.MM.DD HH:MM;..."
input int    InpNewsBufferMin         = 25;
input double InpDeadVolRatio          = 0.50;
input group "=== SESSIONS (GMT) ==="
input int    InpAsianStartHour        = 0;
input int    InpAsianEndHour          = 7;
input int    InpLondonOpenGMT         = 7;
input int    InpLondonJudasEndGMT     = 11;
input int    InpNYOpenGMT             = 12;
input int    InpOffHourGMT            = 21;
input group "=== FILTERS ==="
input bool   InpStrictGoldSymbol      = true;   // Enforce XAU/GOLD symbol
input int    InpEMAFast               = 50;
input int    InpEMASlow               = 200;
input int    InpATRPeriod             = 14;
input int    InpADXPeriod             = 14;
input double InpADXChopLevel          = 17.5;
input ENUM_TIMEFRAMES InpHTF          = PERIOD_H4;
input bool   InpUseHTFBias            = true;
input int    InpHistoryBars           = 3000;
input group "=== DISPLAY & ALERTS ==="
input ENUM_ZONEVIEW InpZoneView       = VIEW_MTF; // Zones drawn on chart
input bool   InpShowDetails           = true;     // TF table and statistics
input int    InpPanelX                = 12;
input int    InpPanelY                = 20;
input bool   InpAlertConfirmed        = true;
input bool   InpAlertJudas            = true;
input bool   InpAlertScenario         = true;
input group "=== SMART BREAKOUT & REVERSAL ==="
input bool   InpBrxEnable             = true;
input double InpBrxBufferATR          = 0.10;   // Close beyond level to count as break (x ATR)
input int    InpBrxMinScore           = 60;     // Min rule score to publish a signal
input int    InpBrxHighScore          = 75;     // "HIGH" confidence threshold
input int    InpBrxFakeBars           = 15;     // Fakeout window (M5-bar eq.)
input int    InpBrxRetestBars         = 40;     // Retest window (M5-bar eq.)
input int    InpBrxMssBars            = 30;     // Reversal MSS confirmation window (M5-bar eq.)
input int    InpBrxLevelAge           = 576;    // Level max age (M5-bar eq.)
input bool   InpBrxDrawSignals        = true;
input bool   InpBrxAlerts             = true;
//================ TYPES ================
enum ENUM_STATE { ST_NONE, ST_READY, ST_RETEST, ST_WAIT_MSS, ST_WAIT_FVG, ST_CONFIRMED, ST_INVALID, ST_WIN, ST_LOSS, ST_PARTIAL };
class CZone : public CObject
{
public:
   string   id, type, origin, tags;
   bool     is_fvg, bull, dead, has_left, inside_prev, high_vol, sweep, absorb, diverg, judas, kz, mtf_conf, climax;
   int      bar, born, tests, score, peak_score, cooldown, generation, mtf_score;
   double   top, bot;
   CZone()
   {
      type = "OB"; origin = ""; tags = "";
      is_fvg = false; bull = true; dead = false; has_left = false; inside_prev = false;
      high_vol = false; sweep = false; absorb = false; diverg = false; judas = false; kz = false; mtf_conf = false; climax = false;
      bar = 0; born = 0; tests = 0; score = 0; peak_score = 0; cooldown = -100; generation = 0; mtf_score = 0;
      top = 0; bot = 0;
   }
};
class CLiq : public CObject
{
public:
   int    bar, swept_bar;
   double price;
   bool   is_high, swept;
};
struct SPlan
{
   bool   valid, tradeable, is_mtf;
   string id, note;
   bool   buy;
   double top, bot, entry, sl, tp1, room;
   int    score, ready;
};
struct SSetup
{
   bool       active, buy, tp1_hit, ambig_hit, is_mss_mode, is_mtf_level;
   ENUM_STATE state;
   string     zone_id, used_key, fvg_id;
   int        created, confirmed, conf, zone_score, zone_gen, leg_bar, mss_bar;
   double     top, bot, level_top, level_bot, sweep_ext, entry, sl, tp1, tp2, risk, spread_cost, cost, ambig_bonus;
};
struct SConf
{
   bool   active;
   int    dir, checks, score;
   string grade;
   bool   c[10];
};
struct Zone
{
   double bot;
   double top;
   int    score;
   int    tf;
   int    dir;    // +1 demand/support, -1 supply/resistance, 0 neutral (S/R Flip capable)
   string tag;
};
struct STFRates { MqlRates r[]; int n; };
struct STFRaw   { Zone items[]; };
struct SHighProbZone
{
   bool   valid;
   int    mtf_idx;
   double bot, top;
   int    tf;
   int    role;         // +1 = Support, -1 = Resistance
   bool   is_flip;
   bool   is_breakout;
   bool   has_chart_ob;
   int    chart_score;
   int    hp_score;
   double dist;
   double room_r;
   double inval_px;
   string tag;
   string react_txt;
   string play_mode;
   string reasons;
};
//================ BUFFERS & DATA ================
double BufEmaFast[], BufEmaSlow[], BufVWAP[], BufPOC[], BufDelta[], BufCVD[], BufATR[];
double BufSig[], BufEntry[], BufSL[], BufTP1[], BufADX[];
int    hEmaFast, hEmaSlow, hATR, hADX;
datetime gT[];
double   gO[], gH[], gL[], gC[], gATR[], gADX[], gEMAF[], gEMA[], gVW[], gCV[];
long     gV[];
int      gS[];
double   g_delta[], g_drp[];          // v17: per-bar directional delta proxy & delta/volume ratio
int      gN = 0, g_off = 0;
ulong    g_block_hashes[];
int      g_audit_cursor = 0, g_audit_ticks = 0;
ulong    g_last_rebuild_ms = 0;
CArrayObj m_zones, m_liq;
SSetup    g_set;
SPlan     g_pbuy, g_psell;
SConf     g_conf;
string    g_used[];
string    g_block = "", g_last_result = "NONE";
int      g_trend = 0, g_htf = 0, g_h1_trend = 0, g_ema_align = 0, g_bias = 0;
double   g_sw_hi = 0, g_sw_lo = 0;
int      g_sw_hi_bar = -1, g_sw_lo_bar = -1;
bool     g_hi_broken = false, g_lo_broken = false;
double   g_int_hi = 0, g_int_lo = 0;
int      g_int_hi_bar = -1, g_int_lo_bar = -1;
bool     g_int_hi_broken = false, g_int_lo_broken = false;
int      g_int_mss = 0, g_int_mss_bar = -1, g_int_mss_leg = -1;
int      g_brk[2], g_leg[2];
string   g_org[2];
bool     g_swp[2];
int      g_piv_lo = -1, g_piv_hi = -1, g_div = 0, g_div_bar = -1;
double   g_vp[];
long     g_vp_day = -1, g_vp_base = 0;
int      g_vp_best = -1;
double   g_poc = 0, g_pv = 0, g_vv = 0;
// v17 Advanced Order Flow state
double   g_vah = 0, g_val = 0, g_vp_total = 0;
int      g_clx_dir = 0, g_clx_bar = -1;
int      g_imb_dir = 0, g_imb_bars = 0;
int      g_dstreak = 0;             // consecutive same-sign delta bars
int      g_er_code = 0;             // last closed-bar effort/result code
string   g_er_txt = "NORMAL";
long     g_asia_day = -1;
double   g_asia_hi = 0, g_asia_lo = 0;
bool     g_asia_done = false;
int      g_judas = 0;
double   g_rng_hi = 0, g_rng_lo = 0;
int      g_rng_start = -1;
int      g_gmt = 0, g_gmt_winter = 0;
long     g_gofs_key = -1;
int      g_gofs_val = 0;
int      g_dw_a[16], g_dw_b[16], g_dw_n = 0;
int      g_kz_a[16], g_kz_b[16], g_kz_n = 0;
datetime g_news[];
datetime g_news_loaded = 0;
bool     g_tester = false;
// Signal Audit & Score Histogram counters
int      g_total_trades = 0, g_gross_wins = 0, g_net_wins = 0, g_ambig_count = 0;
double   g_gross_total_r = 0.0, g_net_total_r = 0.0, g_opt_total_r = 0.0;
int      g_n[3], g_w[3];
double   g_r[3], g_rg[3];       // Confidence buckets: >=78, 65-77, <65 (Net & Gross)
int      g_sn[4], g_sw[4];
double   g_sr[4], g_sgr[4];     // Sessions: AS, LD, NY, OFF (Net & Gross)
int      g_dn[2], g_dw[2];
double   g_dr[2], g_dgr[2];     // Direction: BUY(0), SELL(1) (Net & Gross)
int      g_zn[4], g_zw[4];
double   g_zr[4], g_zgr[4];     // Zone Score buckets: <70, 70-79, 80-89, 90+ (Net & Gross)
int      g_mn[2], g_mw[2];
double   g_mr[2], g_mgr[2];     // Entry Mode buckets: REJ(0), MSS+FVG(1)
int      g_score_hist[6];       // 0-19, 20-39, 40-57, 58-69, 70-84, 85-100
// MTF map
ENUM_TIMEFRAMES TFS[NTF] = {PERIOD_MN1,PERIOD_W1,PERIOD_D1,PERIOD_H4,PERIOD_H1,PERIOD_M30,PERIOD_M15,PERIOD_M5};
string TFN[NTF] = {"MN1","W1","D1","H4","H1","M30","M15","M5"};
int    TFW[NTF] = {40,35,30,24,18,12,8,0};
int    TFB[NTF] = {60,100,200,250,300,300,300,300};
Zone   raw[], zones[];
int    trend[NTF];
double atrTF[NTF];
double sAsiaH = 0, sAsiaL = 0, prevH = 0, prevL = 0;
int    curSess = -1, g_row = 0, g_prev_rows = 0, g_mbox_idx = 0, g_prev_mboxes = 0;
bool   g_map_ready = false, g_zones_are_live = false;
datetime g_map_time = 0;
string g_report = "", g_last_alert = "";
string g_last_conf_key = "";
// Historical MTF & HTF cache
STFRates g_hist_r[NTF];
STFRaw   g_tf_raw[NTF];
int      g_hist_cur[NTF], g_hist_trend[NTF];
double   g_tf_atr[NTF];
datetime g_tf_last_t[NTF], g_hist_last_closed[NTF];
int      g_tf_last_sess = -1;
MqlRates g_htf_r[];
int      g_htf_n = 0, g_htf_cur = -1;
datetime g_htf_last_closed = 0;
// Live M5/M15 cache for Render/Scenario
MqlRates g_live_m15[], g_live_m5[];
int      g_live_m15_n = 0, g_live_m5_n = 0;
datetime g_live_m15_t = 0, g_live_m5_t = 0;
SHighProbZone g_hp1, g_hp2;
//================ HELPERS ================
bool IsGoldSymbol()
{
   if(!InpStrictGoldSymbol) return true;
   string sym = _Symbol;
   StringToUpper(sym);
   return (StringFind(sym, "XAU") >= 0 || StringFind(sym, "GOLD") >= 0);
}
bool ValidateInputs(string &err)
{
   if(InpSwing < 2)                                               { err = "InpSwing must be >= 2"; return false; }
   if(InpInternalSwing < 1 || InpInternalSwing > InpSwing)        { err = "InpInternalSwing must be 1..InpSwing"; return false; }
   if(InpMapMinScore < 0 || InpMapMinScore > 100)                 { err = "InpMapMinScore must be 0..100"; return false; }
   if(InpMergeATR < 0 || InpMaxWidth <= 0 || InpRangeATR <= 0)    { err = "Invalid MTF ATR multipliers"; return false; }
   if(InpShowSide < 1)                                            { err = "InpShowSide must be >= 1"; return false; }
   if(InpMinGoldenScore < 0 || InpMinGoldenScore > 100)           { err = "InpMinGoldenScore must be 0..100"; return false; }
   if(InpMinTradeScore < 0 || InpMinTradeScore > 100)             { err = "InpMinTradeScore must be 0..100"; return false; }
   if(InpScoreDenom < 50.0 || InpScoreDenom > 220.0)              { err = "InpScoreDenom must be 50..220"; return false; }
   if(InpMaxZoneDistATR <= 0 || InpVolumeImpulseMult <= 0 || InpImpulseBodyATR <= 0)
                                                                  { err = "Invalid chart zone multipliers"; return false; }
   if(InpGoldPsychStep <= 0 || InpGoldMajorStep <= 0 || InpGoldMajorStep < InpGoldPsychStep)
                                                                  { err = "Invalid Gold psychological steps"; return false; }
   if(InpMaxTestsBeforeDead < 0 || InpZoneMaxAge < 10)            { err = "Invalid zone aging parameters"; return false; }
   if(InpMinRejectionWickRatio <= 0 || InpMinRejectionWickRatio > 1.0 || InpMinTriggerRangeATR <= 0)
                                                                  { err = "Invalid trigger parameters"; return false; }
   if(InpMinRiskATR <= 0 || InpMaxRiskATR < InpMinRiskATR)        { err = "Invalid risk ATR range"; return false; }
   if(InpMinRR1 <= 0 || InpRR2 < InpMinRR1 || InpSLBufferATR < 0) { err = "Invalid RR / SL buffer"; return false; }
   if(InpRetestTimeout < 1 || InpMaxTradeBars < 1 || InpMaxSpreadPoints < 0 || InpFallbackSpreadPts < 0 || InpPlanDistATR <= 0)
                                                                  { err = "Invalid timeout / spread / plan dist"; return false; }
   if(InpCommPriceRT < 0 || InpSlippagePoints < 0)                { err = "Invalid commission / slippage"; return false; }
   if(InpAbsorptionVolMult <= 0 || InpAbsorptionWickRatio <= 0 || InpAbsorptionWickRatio > 1.0 || InpDivValidBars < 1)
                                                                  { err = "Invalid order flow proxy parameters"; return false; }
   if(InpServerGMTOffset < -12 || InpServerGMTOffset > 14 || InpNewsBufferMin < 0 || InpDeadVolRatio < 0)
                                                                  { err = "Invalid GMT / news / dead vol parameters"; return false; }
   if(InpAsianStartHour < 0 || InpAsianStartHour >= InpAsianEndHour || InpAsianEndHour > 24 ||
      InpLondonOpenGMT < InpAsianEndHour || InpLondonOpenGMT >= InpLondonJudasEndGMT || InpLondonJudasEndGMT > 24 ||
      InpNYOpenGMT <= InpLondonOpenGMT || InpNYOpenGMT >= InpOffHourGMT || InpOffHourGMT > 24)
                                                                  { err = "Invalid session hour ordering"; return false; }
   if(InpEMAFast < 1 || InpEMASlow <= InpEMAFast || InpATRPeriod < 1 || InpADXPeriod < 1 || InpADXChopLevel < 0)
                                                                  { err = "Invalid indicator filter parameters"; return false; }
   if(InpHistoryBars < 300)                                       { err = "InpHistoryBars must be >= 300"; return false; }
   if(InpMinTradeScore > InpMinGoldenScore)                       { err = "InpMinTradeScore must be <= InpMinGoldenScore"; return false; }
   if(InpBrxBufferATR < 0 || InpBrxMinScore < 0 || InpBrxMinScore > 100 ||
      InpBrxHighScore < InpBrxMinScore || InpBrxHighScore > 100)  { err = "Invalid BRX score parameters"; return false; }
   if(InpBrxFakeBars < 1 || InpBrxRetestBars < 1 || InpBrxMssBars < 1 || InpBrxLevelAge < 1)
                                                                  { err = "Invalid BRX window parameters"; return false; }
   if(InpClimaxVolMult <= 0 || InpClimaxRangeATR <= 0 || InpStackImbBars < 1 ||
      InpImbDeltaRatio <= 0 || InpImbDeltaRatio > 1.0 || InpCvdSlopeBars < 1 ||
      InpVaPercent < 50.0 || InpVaPercent > 95.0 || InpDeltaFlipLookback < 1)
                                                                  { err = "Invalid advanced order flow parameters"; return false; }
   return true;
}
int BarsFromM5(const int m5_bars)
{
   int ps = PeriodSeconds(_Period);
   if(ps <= 0) ps = 300;
   return MathMax(1, (int)MathCeil((double)m5_bars * 300.0 / (double)ps));
}
double AtrAt(const int i)
{
   double a = (i >= 0 && i < gN) ? gATR[i] : 0.0;
   return (a > 0 && a != EMPTY_VALUE) ? a : _Point * 80.0;
}
long SpreadPointsAt(const int i, const bool live)
{
   long sp = live ? SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) : (long)gS[i];
   if(sp <= 0 && InpFallbackSpreadPts > 0) sp = InpFallbackSpreadPts;
   return MathMax(0L, sp);
}
double SpreadPriceAt(const int i, const bool live)
{
   return (double)SpreadPointsAt(i, live) * _Point;
}
long DayKey(const datetime t) { return (long)t / 86400; }
string Side(const int v) { return v > 0 ? "BULLISH" : (v < 0 ? "BEARISH" : "NEUTRAL"); }
string Dir(const int v)  { return v > 0 ? "UP" : (v < 0 ? "DOWN" : "NEUTRAL"); }
string ZoneUsedKey(CZone *z)
{
   return z.id + (z.generation > 0 ? "_G" + IntegerToString(z.generation) : "");
}
string MtfUsedKey(const Zone &z, const bool buy)
{
   double mid = (z.top + z.bot) * 0.5;
   return StringFormat("MTF_%s_%s_%s_%.0f", buy ? "B" : "S", TFN[z.tf], z.tag, MathRound(mid / (_Point * 50.0)));
}
CZone *FindZone(const string id)
{
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z.id == id) return z;
   }
   return NULL;
}
bool IsUsed(const string key)
{
   for(int k = ArraySize(g_used) - 1; k >= 0; k--)
      if(g_used[k] == key) return true;
   return false;
}
void MarkUsed(const string key)
{
   if(key == "" || IsUsed(key)) return;
   int n = ArraySize(g_used);
   ArrayResize(g_used, n + 1, 64);
   g_used[n] = key;
}
void RecordHistScore(const int sc)
{
   int b = (sc >= 85) ? 5 : (sc >= 70) ? 4 : (sc >= 58) ? 3 : (sc >= 40) ? 2 : (sc >= 20) ? 1 : 0;
   g_score_hist[b]++;
}
bool Fractal(const int i, const int n, const bool high)
{
   if(i - n < 0 || i + n >= gN) return false;
   for(int k = 1; k <= n; k++)
   {
      if(high  && (gH[i] <= gH[i - k] || gH[i] <= gH[i + k])) return false;
      if(!high && (gL[i] >= gL[i - k] || gL[i] >= gL[i + k])) return false;
   }
   return true;
}
double AvgVol(const int i)
{
   if(i < 20) return 0;
   double s = 0;
   for(int k = i - 20; k < i; k++) s += (double)gV[k];
   return s / 20.0;
}
bool ValidateTradeRisk(const double risk, const double atr, const double sp, string &why)
{
   if(risk <= 0.0 || risk <= sp * 1.5)
   {
      why = "STOP <= SPREAD";
      return false;
   }
   if(risk < atr * InpMinRiskATR)
   {
      why = "STOP TOO NARROW";
      return false;
   }
   if(risk > atr * InpMaxRiskATR)
   {
      why = "STOP TOO WIDE";
      return false;
   }
   return true;
}
//================ TIME, DST & NEWS ================
int ParseHHMM(string s)
{
   StringTrimLeft(s); StringTrimRight(s);
   string p[];
   if(StringSplit(s, ':', p) != 2) return -1;
   return ((int)StringToInteger(p[0]) % 24) * 60 + (int)StringToInteger(p[1]);
}
void ParseRangeList(const string src, int &arr_a[], int &arr_b[], int &cnt)
{
   cnt = 0;
   string parts[], se[];
   int n = StringSplit(src, ',', parts);
   for(int i = 0; i < n && cnt < 16; i++)
   {
      if(StringSplit(parts[i], '-', se) != 2) continue;
      int a = ParseHHMM(se[0]), b = ParseHHMM(se[1]);
      if(a < 0 || b < 0) continue;
      arr_a[cnt] = a; arr_b[cnt] = b; cnt++;
   }
}
void ParseWindows()
{
   ParseRangeList(InpDeadWindowsGMT, g_dw_a, g_dw_b, g_dw_n);
   ParseRangeList(InpKillzoneWindowsGMT, g_kz_a, g_kz_b, g_kz_n);
}
int FirstSundayOfMonth(const int year, const int mon)
{
   MqlDateTime d;
   d.year = year; d.mon = mon; d.day = 1; d.hour = 0; d.min = 0; d.sec = 0;
   TimeToStruct(StructToTime(d), d);
   return 1 + ((7 - d.day_of_week) % 7);
}
int LastSundayOfMonth(const int year, const int mon, const int days_in_month)
{
   MqlDateTime d;
   d.year = year; d.mon = mon; d.day = days_in_month; d.hour = 0; d.min = 0; d.sec = 0;
   TimeToStruct(StructToTime(d), d);
   return days_in_month - d.day_of_week;
}
bool IsDST(const datetime server_t, const ENUM_DST_MODE mode)
{
   if(mode == DST_NONE) return false;
   MqlDateTime d;
   TimeToStruct(server_t, d);
   if(mode == DST_US)
   {
      if(d.mon > 3 && d.mon < 11) return true;
      if(d.mon < 3 || d.mon > 11) return false;
      if(d.mon == 3)
      {
         int sun2 = FirstSundayOfMonth(d.year, 3) + 7;
         return (d.day > sun2 || (d.day == sun2 && d.hour >= 2));
      }
      int sun1 = FirstSundayOfMonth(d.year, 11);
      return (d.day < sun1 || (d.day == sun1 && d.hour < 2));
   }
   if(d.mon > 3 && d.mon < 10) return true;
   if(d.mon < 3 || d.mon > 10) return false;
   if(d.mon == 3)
   {
      int lsun_m = LastSundayOfMonth(d.year, 3, 31);
      return (d.day > lsun_m || (d.day == lsun_m && d.hour >= 2));
   }
   int lsun_o = LastSundayOfMonth(d.year, 10, 31);
   return (d.day < lsun_o || (d.day == lsun_o && d.hour < 3));
}
void UpdateGMT()
{
   g_gofs_key = -1;
   g_gmt = InpServerGMTOffset * 3600;
   datetime srv = TimeTradeServer();
   if(srv <= 0) srv = TimeCurrent();
   if(InpAutoGMTOffset && !g_tester)
   {
      int h = (int)MathRound((double)(srv - TimeGMT()) / 3600.0);
      if(h >= -12 && h <= 14) g_gmt = h * 3600;
   }
   if(InpHistDST == DST_NONE)
      g_gmt_winter = g_gmt;
   else if(InpAutoGMTOffset && !g_tester)
      g_gmt_winter = g_gmt - (IsDST(srv, InpHistDST) ? 3600 : 0);
   else
      g_gmt_winter = InpServerGMTOffset * 3600;
}
int GmtOffsetAt(const datetime server_t)
{
   if(InpHistDST == DST_NONE) return g_gmt;
   long key = (long)server_t / 3600;
   if(key == g_gofs_key) return g_gofs_val;
   g_gofs_val = g_gmt_winter + (IsDST(server_t, InpHistDST) ? 3600 : 0);
   g_gofs_key = key;
   return g_gofs_val;
}
void AddNews(const datetime t)
{
   int n = ArraySize(g_news);
   ArrayResize(g_news, n + 1, 64);
   g_news[n] = t;
}
void LoadNews()
{
   ArrayResize(g_news, 0);
   string parts[];
   int n = StringSplit(InpNewsEventsGMT, ';', parts);
   for(int i = 0; i < n; i++)
   {
      datetime d = StringToTime(parts[i]);
      if(StringLen(parts[i]) >= 10 && d > 0) AddNews(d);
   }
   if(InpUseEconomicCalendar && !g_tester)
   {
      MqlCalendarValue v[];
      datetime now = TimeTradeServer();
      if(now <= 0) now = TimeCurrent();
      if(CalendarValueHistory(v, now - 30 * 86400, now + 3 * 86400, NULL, "USD") > 0)
      {
         ulong ev_ids[];
         bool  ev_high[];
         int   ev_n = 0;
         for(int i = 0; i < ArraySize(v); i++)
         {
            int idx = -1;
            for(int j = 0; j < ev_n; j++)
               if(ev_ids[j] == v[i].event_id) { idx = j; break; }
            if(idx < 0)
            {
               idx = ev_n++;
               ArrayResize(ev_ids, ev_n, 64);
               ArrayResize(ev_high, ev_n, 64);
               ev_ids[idx] = v[i].event_id;
               MqlCalendarEvent ev;
               ev_high[idx] = (CalendarEventById(v[i].event_id, ev) && ev.importance == CALENDAR_IMPORTANCE_HIGH);
            }
            if(ev_high[idx]) AddNews(v[i].time - GmtOffsetAt(v[i].time));
         }
      }
   }
   g_news_loaded = TimeCurrent();
}
bool InMinuteWindows(const int m, const int &arr_a[], const int &arr_b[], const int cnt)
{
   for(int i = 0; i < cnt; i++)
   {
      bool inw = (arr_a[i] <= arr_b[i]) ? (m >= arr_a[i] && m < arr_b[i])
                                        : (m >= arr_a[i] || m < arr_b[i]);
      if(inw) return true;
   }
   return false;
}
bool DeadTime(const datetime server_t, string &why)
{
   datetime gmt = server_t - GmtOffsetAt(server_t);
   MqlDateTime d;
   TimeToStruct(gmt, d);
   int m = d.hour * 60 + d.min;
   if(InMinuteWindows(m, g_dw_a, g_dw_b, g_dw_n)) { why = "DEAD WINDOW"; return true; }
   for(int i = 0; i < ArraySize(g_news); i++)
      if(MathAbs((long)gmt - (long)g_news[i]) <= InpNewsBufferMin * 60) { why = "HIGH IMPACT NEWS"; return true; }
   return false;
}
bool DeadVol(const int i)
{
   if(InpDeadVolRatio <= 0 || i < 80) return false;
   double s = 0, l = 0;
   for(int k = i - 63; k <= i; k++)
   {
      double tr = MathMax(gH[k], gC[k - 1]) - MathMin(gL[k], gC[k - 1]);
      if(k >= i - 13) s += tr; else l += tr;
   }
   return (l > 0 && s / 14.0 < (l / 50.0) * InpDeadVolRatio);
}
bool Blocked(const int i, const bool live, string &why)
{
   if(InpBlockInDeadTime)
   {
      if(DeadTime(gT[i] + PeriodSeconds(), why)) return true;
      if(DeadVol(i)) { why = "LOW VOLATILITY"; return true; }
   }
   if(SpreadPointsAt(i, live) > InpMaxSpreadPoints) { why = "HIGH SPREAD"; return true; }
   return false;
}
bool Killzone(const datetime server_t)
{
   MqlDateTime d;
   TimeToStruct(server_t - GmtOffsetAt(server_t), d);
   int m = d.hour * 60 + d.min;
   return InMinuteWindows(m, g_kz_a, g_kz_b, g_kz_n);
}
//================ FLOW, SESSIONS, LIQUIDITY ================
void FlowAndProfile(const int i)
{
   double rng = gH[i] - gL[i];
   double d = rng > 0 ? (double)gV[i] * ((gC[i] - gL[i]) - (gH[i] - gC[i])) / rng : 0;
   bool new_day = (i == 0 || DayKey(gT[i]) != DayKey(gT[i - 1]));
   gCV[i] = new_day ? d : gCV[i - 1] + d;
   if(new_day) { g_pv = 0; g_vv = 0; }
   double v = MathMax(1.0, (double)gV[i]);
   g_pv += (gH[i] + gL[i] + gC[i]) / 3.0 * v;
   g_vv += v;
   gVW[i] = g_pv / g_vv;
   g_delta[i] = d;
   g_drp[i]   = (rng > 0) ? d / MathMax(1.0, (double)gV[i]) : 0.0;
   double step = _Point * 25.0, mid = (gH[i] + gL[i]) * 0.5;
   if(DayKey(gT[i]) != g_vp_day)
   {
      g_vp_day = DayKey(gT[i]);
      ArrayResize(g_vp, POC_BINS);
      ArrayInitialize(g_vp, 0);
      g_vp_base = (long)MathFloor(mid / step) - POC_BINS / 2;
      g_vp_best = -1;
      g_vp_total = 0;
   }
   g_vp_total += v;
   int b_lo = (int)((long)MathFloor(gL[i] / step) - g_vp_base);
   int b_hi = (int)((long)MathFloor(gH[i] / step) - g_vp_base);
   if(b_hi < b_lo) b_hi = b_lo;
   int c_lo = MathMax(0, b_lo), c_hi = MathMin(POC_BINS - 1, b_hi);
   if(c_hi >= c_lo)
   {
      double per_bin = (double)gV[i] / (double)(b_hi - b_lo + 1);
      for(int b = c_lo; b <= c_hi; b++)
      {
         g_vp[b] += per_bin;
         if(g_vp_best < 0 || g_vp[b] > g_vp[g_vp_best]) g_vp_best = b;
      }
   }
   if(g_vp_best >= 0) g_poc = (g_vp_base + g_vp_best + 0.5) * step;
   if(InpOFAdvanced) ComputeValueArea();
   int c = i + g_off;
   BufDelta[c] = d;       BufCVD[c] = gCV[i];  BufVWAP[c] = gVW[i];
   BufPOC[c]   = g_poc > 0 ? g_poc : EMPTY_VALUE;
   BufATR[c]   = gATR[i]; BufADX[c] = gADX[i];
   BufSig[c] = 0; BufEntry[c] = EMPTY_VALUE; BufSL[c] = EMPTY_VALUE; BufTP1[c] = EMPTY_VALUE;
}
void AddLiq(const int bar, const double price, const bool is_high, const bool asian)
{
   double tol = MathMax(AtrAt(bar) * 0.12, _Point * 8.0);
   if(!asian)
      for(int k = 0; k < m_liq.Total(); k++)
      {
         CLiq *q = m_liq.At(k);
         if(!q.swept && q.is_high == is_high && MathAbs(q.price - price) <= tol) return;
      }
   CLiq *n = new CLiq();
   n.bar = bar; n.price = price; n.is_high = is_high; n.swept = false; n.swept_bar = -1;
   m_liq.Add(n);
}
void AsiaAndJudas(const int i, const bool live)
{
   datetime gmt = gT[i] - GmtOffsetAt(gT[i]);
   MqlDateTime d;
   TimeToStruct(gmt, d);
   if(DayKey(gmt) != g_asia_day)
   {
      g_asia_day = DayKey(gmt);
      g_asia_hi = 0; g_asia_lo = 0; g_asia_done = false; g_judas = 0;
   }
   if(d.hour >= InpAsianStartHour && d.hour < InpAsianEndHour)
   {
      if(g_asia_hi == 0 || gH[i] > g_asia_hi) g_asia_hi = gH[i];
      if(g_asia_lo == 0 || gL[i] < g_asia_lo) g_asia_lo = gL[i];
      return;
   }
   if(g_asia_hi <= 0) return;
   if(!g_asia_done)
   {
      AddLiq(MathMax(0, i - 1), g_asia_hi, true, true);
      AddLiq(MathMax(0, i - 1), g_asia_lo, false, true);
      g_asia_done = true;
   }
   if(g_judas != 0 || d.hour < InpLondonOpenGMT || d.hour >= InpLondonJudasEndGMT) return;
   if(gH[i] > g_asia_hi && gC[i] < g_asia_hi)      g_judas = -1;
   else if(gL[i] < g_asia_lo && gC[i] > g_asia_lo) g_judas = 1;
   if(g_judas == 0) return;
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z.bull == (g_judas > 0) && DayKey(gT[z.born] - GmtOffsetAt(gT[z.born])) == g_asia_day) z.judas = true;
   }
   if(live && InpAlertJudas) Alert("[QSMC] ", _Symbol, " Judas swing: ", Side(g_judas));
}
void Liquidity(const int i)
{
   int p = i - 2;
   if(p >= 2)
   {
      if(Fractal(p, 2, true))  AddLiq(p, gH[p], true, false);
      if(Fractal(p, 2, false)) AddLiq(p, gL[p], false, false);
   }
   int max_liq_age = BarsFromM5(90);
   for(int k = m_liq.Total() - 1; k >= 0; k--)
   {
      CLiq *q = m_liq.At(k);
      if(q.swept || q.bar >= i) continue;
      bool pierced = q.is_high ? gH[i] > q.price : gL[i] < q.price;
      if(pierced)
      {
         if(q.is_high ? gC[i] < q.price : gC[i] > q.price) { q.swept = true; q.swept_bar = i; }
         else m_liq.Delete(k);
      }
      else if(i - q.bar > max_liq_age) m_liq.Delete(k);
   }
   while(m_liq.Total() > 50) m_liq.Delete(0);
}
//================ ZONES & STRUCTURE ================
void UpdateZone(CZone *z, const int i, const bool count)
{
   if(z.dead) return;
   bool through = InpMitigationByClose ? (z.bull ? gC[i] < z.bot : gC[i] > z.top)
                                       : (z.bull ? gL[i] < z.bot : gH[i] > z.top);
   if(through)
   {
      double body = MathAbs(gC[i] - gO[i]), rng = gH[i] - gL[i];
      bool dir = z.bull ? gC[i] < gO[i] : gC[i] > gO[i];
      if(count && InpEnableBreakers && !z.is_fvg && z.type != "BREAKER" && z.generation == 0 && dir &&
         rng > 0 && body >= AtrAt(i) * InpImpulseBodyATR && body / rng >= 0.65)
      {
         z.generation = 1; z.type = "BREAKER"; z.origin = "BREAKER";
         z.bull = !z.bull; z.born = i; z.tests = 0; z.has_left = false; z.inside_prev = false;
         z.sweep = false; z.absorb = false; z.diverg = false; z.cooldown = -100;
         z.judas = (g_judas != 0 && z.bull == (g_judas > 0));
         return;
      }
      z.dead = true;
      return;
   }
   if(!count) return;
   bool inside = gL[i] <= z.top && gH[i] >= z.bot;
   if(z.has_left && inside && !z.inside_prev) z.tests++;
   if(z.bull ? gL[i] > z.top : gH[i] < z.bot) z.has_left = true;
   z.inside_prev = inside;
   if(InpMaxTestsBeforeDead > 0 && z.tests >= InpMaxTestsBeforeDead) z.dead = true;
}
CZone *NewZone(const bool fvg, const bool bull, const int bar, const int born,
               const double top, const double bot, const int first_check)
{
   if(bar < 0 || top <= bot) return NULL;
   string id = StringFormat("%s%s_%I64d", fvg ? "F" : "O", bull ? "B" : "S", (long)gT[bar]);
   CZone *z = FindZone(id);
   if(z != NULL) return z;
   z = new CZone();
   z.id = id; z.type = fvg ? "FVG" : "OB"; z.is_fvg = fvg; z.bull = bull;
   z.bar = bar; z.born = born; z.top = top; z.bot = bot;
   z.kz = Killzone(gT[bar]);
   z.judas = (g_judas != 0 && bull == (g_judas > 0));
   for(int k = first_check; k <= born; k++) UpdateZone(z, k, false);
   m_zones.Add(z);
   return z;
}
bool Swept(const bool want_low, const int from, const int to)
{
   for(int k = 0; k < m_liq.Total(); k++)
   {
      CLiq *q = m_liq.At(k);
      if(q.swept && q.is_high != want_low && q.swept_bar >= from && q.swept_bar <= to) return true;
   }
   return false;
}
void OnBreak(const int i, const bool bull, const int swing_bar)
{
   bool counter = (bull && g_trend < 0) || (!bull && g_trend > 0);
   bool swept = Swept(bull, i - BarsFromM5(18), i);
   string type = counter ? (swept ? "MSS" : "CHOCH") : "BOS";
   g_trend = bull ? 1 : -1;
   int ext = swing_bar;
   for(int k = swing_bar; k <= i; k++)
      if(bull ? gL[k] < gL[ext] : gH[k] > gH[ext]) ext = k;
   int s = bull ? 0 : 1;
   g_brk[s] = i; g_leg[s] = ext; g_org[s] = type; g_swp[s] = swept;
   int ob = -1;
   for(int k = ext; k >= MathMax(0, ext - 25); k--)
      if(bull ? gC[k] < gO[k] : gC[k] > gO[k]) { ob = k; break; }
   if(ob >= 0 && ob < i)
   {
      bool body_imp = false, vol_imp = false;
      for(int k = ob + 1; k <= i; k++)
      {
         double body = bull ? gC[k] - gO[k] : gO[k] - gC[k], rng = gH[k] - gL[k];
         if(rng > 0 && body >= AtrAt(k) * InpImpulseBodyATR && body / rng >= 0.65) body_imp = true;
         double avg = AvgVol(k);
         if(avg > 0 && gV[k] >= avg * InpVolumeImpulseMult) vol_imp = true;
      }
      double top = InpOBFullCandle ? gH[ob] : (bull ? gO[ob] : gH[ob]);
      double bot = InpOBFullCandle ? gL[ob] : (bull ? gL[ob] : gO[ob]);
      double h = top - bot, a = AtrAt(i);
      if((body_imp || vol_imp) && h >= a * 0.08 && h <= a * 2.5)
      {
         CZone *z = NewZone(false, bull, ob, i, top, bot, ob + 2);
         if(z != NULL && z.type != "BREAKER") { z.high_vol = vol_imp; z.origin = type; z.sweep = swept; }
      }
   }
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z.is_fvg && z.bull == bull && z.bar >= ext && z.bar <= i) { z.origin = type; z.sweep = swept; }
   }
}
void RefreshRangeWindow(const int i)
{
   g_rng_hi = 0; g_rng_lo = 0; g_rng_start = -1;
   if(g_sw_hi_bar < 0 || g_sw_lo_bar < 0) return;
   int max_span = BarsFromM5(288);
   int start = MathMax(MathMin(g_sw_hi_bar, g_sw_lo_bar), i - max_span);
   if(start > i) start = i;
   g_rng_start = start;
   g_rng_hi = gH[start]; g_rng_lo = gL[start];
   for(int k = start + 1; k <= i; k++)
   {
      g_rng_hi = MathMax(g_rng_hi, gH[k]);
      g_rng_lo = MathMin(g_rng_lo, gL[k]);
   }
}
void Structure(const int i)
{
   int p = i - InpSwing;
   bool swing_upd = false;
   if(p >= InpSwing)
   {
      if(Fractal(p, InpSwing, true))  { g_sw_hi = gH[p]; g_sw_hi_bar = p; g_hi_broken = false; swing_upd = true; }
      if(Fractal(p, InpSwing, false)) { g_sw_lo = gL[p]; g_sw_lo_bar = p; g_lo_broken = false; swing_upd = true; }
   }
   if(swing_upd) RefreshRangeWindow(i);
   else if(g_rng_start >= 0)
   {
      if(i - g_rng_start > BarsFromM5(288)) RefreshRangeWindow(i);
      else
      {
         g_rng_hi = MathMax(g_rng_hi, gH[i]);
         g_rng_lo = MathMin(g_rng_lo, gL[i]);
      }
   }
   if(g_sw_hi_bar >= 0 && !g_hi_broken && gC[i] > g_sw_hi) { g_hi_broken = true; OnBreak(i, true, g_sw_hi_bar); }
   if(g_sw_lo_bar >= 0 && !g_lo_broken && gC[i] < g_sw_lo) { g_lo_broken = true; OnBreak(i, false, g_sw_lo_bar); }
   int ip = i - InpInternalSwing;
   if(ip >= InpInternalSwing)
   {
      if(Fractal(ip, InpInternalSwing, true))  { g_int_hi = gH[ip]; g_int_hi_bar = ip; g_int_hi_broken = false; }
      if(Fractal(ip, InpInternalSwing, false)) { g_int_lo = gL[ip]; g_int_lo_bar = ip; g_int_lo_broken = false; }
   }
   if(g_int_hi_bar >= 0 && !g_int_hi_broken && gC[i] > g_int_hi)
   {
      g_int_hi_broken = true;
      g_int_mss = 1; g_int_mss_bar = i;
      int ext = g_int_hi_bar;
      for(int k = g_int_hi_bar; k <= i; k++) if(gL[k] < gL[ext]) ext = k;
      g_int_mss_leg = ext;
   }
   if(g_int_lo_bar >= 0 && !g_int_lo_broken && gC[i] < g_int_lo)
   {
      g_int_lo_broken = true;
      g_int_mss = -1; g_int_mss_bar = i;
      int ext = g_int_lo_bar;
      for(int k = g_int_lo_bar; k <= i; k++) if(gH[k] > gH[ext]) ext = k;
      g_int_mss_leg = ext;
   }
}
void FVG(const int i)
{
   if(i < 2) return;
   for(int s = 0; s < 2; s++)
   {
      bool bull = (s == 0);
      double top = bull ? gL[i] : gL[i - 2];
      double bot = bull ? gH[i - 2] : gH[i];
      if(top - bot <= 0 || top - bot < AtrAt(i) * 0.25) continue;
      CZone *z = NewZone(true, bull, i - 1, i, top, bot, i + 1);
      if(z == NULL) continue;
      z.high_vol = MathAbs(gC[i - 1] - gO[i - 1]) >= AtrAt(i - 1) * 0.65;
      if(g_org[s] != "" && z.bar >= g_leg[s] && z.bar <= g_brk[s]) { z.origin = g_org[s]; z.sweep = g_swp[s]; }
   }
}
void Absorption(const int i)
{
   double avg = AvgVol(i), rng = gH[i] - gL[i];
   if(avg <= 0 || rng <= 0 || gV[i] < avg * InpAbsorptionVolMult || MathAbs(gC[i] - gO[i]) > rng * 0.38) return;
   int dir = 0;
   if((MathMin(gO[i], gC[i]) - gL[i]) / rng >= InpAbsorptionWickRatio) dir = 1;
   else if((gH[i] - MathMax(gO[i], gC[i])) / rng >= InpAbsorptionWickRatio) dir = -1;
   if(dir == 0) return;
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(!z.dead && z.born < i && z.bull == (dir > 0) && gL[i] <= z.top && gH[i] >= z.bot) z.absorb = true;
   }
}
void Divergence(const int i)
{
   int p = i - 3;
   if(p < 3) return;
   for(int s = 0; s < 2; s++)
   {
      bool low = (s == 0);
      if(!Fractal(p, 3, !low)) continue;
      int q = low ? g_piv_lo : g_piv_hi;
      if(q >= 0 && DayKey(gT[q]) == DayKey(gT[p]) &&
         (low ? (gL[p] < gL[q] && gCV[p] > gCV[q]) : (gH[p] > gH[q] && gCV[p] < gCV[q])))
      {
         g_div = low ? 1 : -1; g_div_bar = i;
         double px = low ? gL[p] : gH[p];
         for(int k = 0; k < m_zones.Total(); k++)
         {
            CZone *z = m_zones.At(k);
            if(!z.dead && z.born <= p && z.bull == low && px >= z.bot && px <= z.top) z.diverg = true;
         }
      }
      if(low) g_piv_lo = p; else g_piv_hi = p;
   }
}
//================ ADVANCED ORDER FLOW ENGINE (v17 — tick-volume proxies) ================
// All metrics are ESTIMATES derived from tick volume + candle geometry (no real traded volume
// exists on XAUUSD CFD/spot feeds). They are behavioral tells, not measurements.
void ComputeValueArea()
{
   g_vah = 0; g_val = 0;
   if(g_vp_best < 0 || g_vp_total <= 0) return;
   double target = g_vp_total * InpVaPercent / 100.0;
   int lo = g_vp_best, hi = g_vp_best;
   double cum = g_vp[g_vp_best];
   while(cum < target && (lo > 0 || hi < POC_BINS - 1))
   {
      double vl = (lo > 0)          ? g_vp[lo - 1] : -1.0;
      double vh = (hi < POC_BINS-1) ? g_vp[hi + 1] : -1.0;
      if(vl <= 0 && vh <= 0) break;
      if(vh >= vl) { hi++; cum += MathMax(0.0, vh); }
      else         { lo--; cum += MathMax(0.0, vl); }
   }
   double step = _Point * 25.0;
   g_val = (g_vp_base + lo) * step;
   g_vah = (g_vp_base + hi + 1.0) * step;
}
// Delta-flip tell: liquidity swept N bars ago and the directional delta has flipped since
// (stop-hunt reversal signature: initiative into the sweep, counter-initiative after it).
bool SweepDeltaFlip(const int i, const int dir)
{
   if(!InpOFAdvanced || i < 2) return false;
   for(int k = 0; k < m_liq.Total(); k++)
   {
      CLiq *q = m_liq.At(k);
      if(!q.swept) continue;
      int sb = q.swept_bar;
      if(sb < 0 || sb > i || sb < i - InpDeltaFlipLookback) continue;
      if(dir > 0 && !q.is_high && g_delta[sb] < 0 && g_delta[i] > 0) return true;
      if(dir < 0 &&  q.is_high && g_delta[sb] > 0 && g_delta[i] < 0) return true;
   }
   return false;
}
string EffortResultText(const int code)
{
   switch(code)
   {
      case 1: return "DRY-UP";
      case 2: return "ABSORPTION";
      case 3: return "INITIATIVE";
      case 4: return "NO-EFFORT BRK";
      case 5: return "CHURN";
   }
   return "NORMAL";
}
void UpdateOrderFlow(const int i)
{
   if(i < 1) return;
   double atr = AtrAt(i);
   double rng = gH[i] - gL[i];
   double avg = AvgVol(i);
   double vol = MathMax(1.0, (double)gV[i]);
   double dlt = g_delta[i];
   // consecutive same-sign delta streak
   if(dlt > 0)      g_dstreak = (g_dstreak > 0) ? g_dstreak + 1 : 1;
   else if(dlt < 0) g_dstreak = (g_dstreak < 0) ? g_dstreak - 1 : -1;
   else             g_dstreak = 0;
   // stacked directional imbalance (delta concentration, not price gap)
   int sgn = (dlt >=  vol * InpImbDeltaRatio) ? 1 : (dlt <= -vol * InpImbDeltaRatio) ? -1 : 0;
   if(sgn != 0 && sgn == g_imb_dir) g_imb_bars++;
   else if(sgn != 0)                { g_imb_dir = sgn; g_imb_bars = 1; }
   else                             { g_imb_dir = 0;   g_imb_bars = 0; }
   // effort vs result (VSA-style classification of the closed bar)
   double effort = (avg > 0) ? vol / avg : 1.0;
   double result = (atr > 0) ? rng / atr : 0.0;
   if(effort >= 1.5 && result <= 0.6)        g_er_code = 2; // absorption: effort without result
   else if(effort >= 1.5 && result >= 1.2)
      g_er_code = (rng > 0 && MathAbs(gC[i] - gO[i]) >= 0.5 * rng) ? 3 : 5;     // initiative vs churn
   else if(effort <= 0.6 && result >= 1.2)   g_er_code = 4; // no-effort break: suspicious
   else if(effort <= 0.5)                    g_er_code = 1; // dry-up
   else                                      g_er_code = 0;
   g_er_txt = EffortResultText(g_er_code);
   // climactic action (context of the last 10 closed bars decides the tell)
   g_clx_dir = 0;
   if(avg > 0 && vol >= avg * InpClimaxVolMult && result >= InpClimaxRangeATR && rng > 0)
   {
      double cp = (gC[i] - gL[i]) / rng;
      bool up_leg = (i >= 10 && gC[i] > gC[i - 10]);
      bool dn_leg = (i >= 10 && gC[i] < gC[i - 10]);
      if(cp <= 0.35 && up_leg)      g_clx_dir = -1;   // buying climax / upthrust
      else if(cp >= 0.65 && dn_leg) g_clx_dir = +1;   // selling climax
      if(g_clx_dir != 0)
      {
         g_clx_bar = i;
         for(int k = 0; k < m_zones.Total(); k++)
         {
            CZone *z = m_zones.At(k);
            if(!z.dead && z.bull == (g_clx_dir > 0) && gL[i] <= z.top && gH[i] >= z.bot) z.climax = true;
         }
      }
   }
}
string CvdRegime(const int i, string &arrow)
{
   arrow = "|";
   int k = MathMin(InpCvdSlopeBars, i);
   if(k < 1) return "FLAT";
   double slope = gCV[i] - gCV[i - k];
   double vsum = 0;
   for(int j = i - k + 1; j <= i; j++) vsum += MathMax(1.0, (double)gV[j]);
   double thr = 0.02 * vsum;
   if(slope > thr)  { arrow = "^"; return "RISING"; }
   if(slope < -thr) { arrow = "v"; return "FALLING"; }
   return "FLAT";
}
// Equal highs / lows (unswept liquidity pools) near the price, if any
string EqLevels(const double px)
{
   int n = m_liq.Total();
   if(gN < 1 || n < 2) return "";
   double tol = AtrAt(gN - 1) * 0.12;
   for(int a = 0; a < n; a++)
   {
      CLiq *qa = m_liq.At(a);
      if(qa.swept) continue;
      if(qa.is_high && qa.price <= px) continue;
      if(!qa.is_high && qa.price >= px) continue;
      for(int b = a + 1; b < n; b++)
      {
         CLiq *qb = m_liq.At(b);
         if(qb.swept || qb.is_high != qa.is_high) continue;
         if(MathAbs(qa.price - qb.price) <= tol)
            return StringFormat("%s %.2f", qa.is_high ? "EQH" : "EQL", (qa.price + qb.price) * 0.5);
      }
   }
   return "";
}
//================ SCORING & CONTEXT ================
void Context(const int i)
{
   g_htf = 0;
   datetime ref_t = gT[i] + PeriodSeconds();
   while(g_htf_cur + 1 < g_htf_n && BarEndTime(InpHTF, g_htf_r[g_htf_cur + 1].time) <= ref_t)
      g_htf_cur++;
   if(g_htf_cur >= 19)
   {
      double f = 0, s = 0;
      for(int k = g_htf_cur - 19; k <= g_htf_cur; k++)
      {
         double cl = g_htf_r[k].close;
         s += cl;
         if(k >= g_htf_cur - 4) f += cl;
      }
      g_htf = (f / 5.0 > s / 20.0) ? 1 : (f / 5.0 < s / 20.0 ? -1 : 0);
   }
   g_h1_trend = g_hist_trend[4];
   g_ema_align = 0;
   double atr = AtrAt(i);
   if(i >= 5 && gEMAF[i] > 0 && gEMA[i] > 0 && gEMAF[i] != EMPTY_VALUE && gEMA[i] != EMPTY_VALUE &&
      gEMAF[i - 5] != EMPTY_VALUE && gEMA[i - 5] != EMPTY_VALUE)
   {
      double slope_f = (gEMAF[i] - gEMAF[i - 5]) / atr;
      double slope_s = (gEMA[i] - gEMA[i - 5]) / atr;
      if(gC[i] > gEMAF[i] && gEMAF[i] > gEMA[i] && slope_f > 0.02 && slope_s >= -0.02)      g_ema_align = 1;
      else if(gC[i] < gEMAF[i] && gEMAF[i] < gEMA[i] && slope_f < -0.02 && slope_s <= 0.02) g_ema_align = -1;
   }
   g_bias = g_trend + g_htf + g_ema_align;
   if(gEMA[i] > 0 && gEMA[i] != EMPTY_VALUE) g_bias += (gC[i] > gEMA[i] ? 1 : -1);
   g_bias += (gC[i] > gVW[i] ? 1 : -1);
   if(g_div_bar >= 0 && i - g_div_bar <= BarsFromM5(InpDivValidBars)) g_bias += g_div;
}
void Add(CZone *z, int &s, const bool cond, const int pts, const string tag)
{
   if(cond) { s += pts; z.tags += "[" + tag + "]"; }
}
void ScoreZone(CZone *z, const int i)
{
   z.tags = "";
   z.mtf_conf = false;
   z.mtf_score = 0;
   int s = z.is_fvg ? 14 : 20;
   double mid = (z.top + z.bot) * 0.5;
   double tol = AtrAt(i) * 0.25;
   if(g_map_ready)
   {
      for(int k = 0; k < ArraySize(zones); k++)
      {
         if(zones[k].score < InpMapMinScore) continue;
         if(zones[k].dir != 0 && (zones[k].dir > 0) != z.bull) continue;
         if(z.bot <= zones[k].top + tol && z.top >= zones[k].bot - tol)
         {
            z.mtf_conf = true;
            if(zones[k].score > z.mtf_score) z.mtf_score = zones[k].score;
         }
      }
   }
   Add(z, s, z.mtf_conf, (z.mtf_score >= 50) ? 18 : 14, "MTF");
   Add(z, s, z.type == "BREAKER", 22, "BRK");
   Add(z, s, z.high_vol, 10, "VOL");
   Add(z, s, z.origin == "MSS", 16, "MSS");
   Add(z, s, z.origin == "CHOCH", 10, "CHOCH");
   Add(z, s, z.origin == "BOS", 6, "BOS");
   Add(z, s, z.sweep, 15, "SWP");
   Add(z, s, z.absorb, 14, "ABS");
   Add(z, s, z.climax, 8, "CLX");
   Add(z, s, z.diverg, 10, "DIV");
   Add(z, s, z.judas, 20, "JDS");
   if(g_rng_hi > g_rng_lo)
   {
      double eq = (g_rng_hi + g_rng_lo) * 0.5;
      bool good = z.bull ? mid <= eq : mid >= eq;
      if(good)
      {
         Add(z, s, true, 10, z.bull ? "DISC" : "PREM");
         double depth = (z.bull ? g_rng_hi - mid : mid - g_rng_lo) / (g_rng_hi - g_rng_lo);
         Add(z, s, depth >= 0.618 && depth <= 0.786, 8, "OTE");
      }
      else s -= 15;
   }
   if(InpUseHTFBias && g_htf != 0)
   {
      if((g_htf > 0) == z.bull) Add(z, s, true, 8, "HTF");
      else s -= 8;
   }
   double maj = MathRound(mid / InpGoldMajorStep) * InpGoldMajorStep;
   double mnr = MathRound(mid / InpGoldPsychStep) * InpGoldPsychStep;
   if(maj >= z.bot && maj <= z.top) Add(z, s, true, 8, "PSY");
   else Add(z, s, mnr >= z.bot && mnr <= z.top, 4, "PSY");
   Add(z, s, g_poc >= z.bot && g_poc <= z.top, 8, "POC");
   Add(z, s, z.tests == 0, 8, "FRSH");
   Add(z, s, z.tests == 1, 10, "PRV");
   if(z.tests > 1) s -= 12;
   Add(z, s, z.kz, 6, "KZ");
   z.score = (int)MathMax(0, MathMin(100, MathRound(s * 100.0 / InpScoreDenom)));
   if(z.score > z.peak_score) z.peak_score = z.score;
}
void ScoreAll(const int i)
{
   for(int k = 0; k < m_zones.Total(); k++) ScoreZone(m_zones.At(k), i);
}
//================ ENTRY PLANNER ================
double Room(const bool buy, const double entry, const double risk, const bool use_mtf)
{
   if(risk <= 0) return -1.0;
   double best = DBL_MAX;
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z.dead || z.bull == buy || z.score < 40) continue;
      if(buy ? z.top <= entry : z.bot >= entry) continue;
      double d = MathMax(0.0, buy ? z.bot - entry : entry - z.top);
      if(d < best) best = d;
   }
   if(use_mtf && g_map_ready)
   {
      for(int k = 0; k < ArraySize(zones); k++)
      {
         if(zones[k].score < InpMapMinScore) continue;
         if(zones[k].dir != 0 && (buy ? zones[k].dir > 0 : zones[k].dir < 0)) continue;
         if(buy ? zones[k].bot <= entry : zones[k].top >= entry) continue;
         double d = buy ? (zones[k].bot - entry) : (entry - zones[k].top);
         if(d < best) best = d;
      }
   }
   return (best == DBL_MAX) ? -1.0 : best / risk;
}
void MakePlan(const int i, const bool live, const bool buy, SPlan &out)
{
   out.valid = false; out.tradeable = false; out.is_mtf = false; out.id = ""; out.note = ""; out.ready = -1;
   out.buy = buy;
   double atr = AtrAt(i), price = gC[i];
   double sp = SpreadPriceAt(i, live);
   int cd_bars = BarsFromM5(5);
   int dir = buy ? 1 : -1;
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z.dead || z.bull != buy || IsUsed(ZoneUsedKey(z)) || i - z.cooldown < cd_bars) continue;
      if(buy ? price < z.bot : price > z.top) continue;
      double entry = buy ? z.top : z.bot;
      double dist = MathMax(0.0, buy ? price - z.top : z.bot - price) / atr;
      if(dist > InpPlanDistATR) continue;
      double sl = buy ? z.bot - atr * InpSLBufferATR : z.top + atr * InpSLBufferATR;
      double risk = MathAbs(entry - sl);
      double room = Room(buy, entry, risk, true);
      int ready = (int)(z.score * 0.5);
      if(g_htf == dir)        ready += 15;
      if(g_trend == dir)      ready += 10;
      if(g_ema_align == dir)  ready += 8;
      if(g_bias * dir > 0)    ready += 7;
      if(room >= InpMinRR1)   ready += 10;
      ready = (int)MathMax(0, MathMin(100, ready - 2 * dist));
      bool reversal = (z.type == "BREAKER" || z.origin == "MSS" || z.judas || z.mtf_conf);
      string note = "", risk_err = "";
      if(InpUseHTFBias && g_htf == -dir)                 note = "AGAINST HTF";
      else if(g_trend != dir && !reversal)               note = "NO STRUCTURE SUPPORT";
      else if(z.score < InpMinTradeScore)                note = "LOW ZONE SCORE";
      else if(!ValidateTradeRisk(risk, atr, sp, risk_err)) note = risk_err;
      else if(InpRequireRoom && room < 0)                note = "UNKNOWN ROOM (NO TARGET)";
      else if(InpRequireRoom && room < InpMinRR1)        note = "OPPOSING ZONE TOO CLOSE";
      else if(dist > InpMaxZoneDistATR)                  note = "PRICE TOO FAR";
      bool ok = (note == "");
      if(out.valid && ((out.tradeable && !ok) || (out.tradeable == ok && ready <= out.ready))) continue;
      out.valid = true; out.tradeable = ok; out.is_mtf = false; out.id = z.id;
      out.note = ok ? ((InpEntryMode == MODE_REJECTION) ? "WAIT REJECTION" : "WAIT MSS+FVG") : note;
      out.top = z.top; out.bot = z.bot; out.entry = entry; out.sl = sl;
      out.tp1 = entry + dir * risk * InpMinRR1; out.room = room; out.score = z.score; out.ready = ready;
   }
   if(InpEntryMode != MODE_REJECTION && g_map_ready)
   {
      for(int k = 0; k < ArraySize(zones); k++)
      {
         Zone mz = zones[k];
         if(mz.score < InpMapMinScore) continue;
         if(mz.dir != 0 && (mz.dir > 0) != buy) continue;
         string mkey = MtfUsedKey(mz, buy);
         if(IsUsed(mkey)) continue;
         if(buy ? price < mz.bot - atr * 0.20 : price > mz.top + atr * 0.20) continue;
         double entry = buy ? mz.top : mz.bot;
         double dist = MathMax(0.0, buy ? price - mz.top : mz.bot - price) / atr;
         if(dist > InpPlanDistATR) continue;
         double sl = buy ? mz.bot - atr * InpSLBufferATR : mz.top + atr * InpSLBufferATR;
         double risk = MathAbs(entry - sl);
         double room = Room(buy, entry, risk, true);
         int eq_score = (int)MathMin(95, mz.score + 20);
         int ready = (int)(eq_score * 0.5);
         if(g_htf == dir)        ready += 15;
         if(g_h1_trend == dir)   ready += 10;
         if(g_ema_align == dir)  ready += 10;
         if(room >= InpMinRR1)   ready += 15;
         ready = (int)MathMax(0, MathMin(100, ready - 2 * dist));
         string note = "", risk_err = "";
         if(InpUseHTFBias && g_htf == -dir)                 note = "AGAINST HTF";
         else if(mz.score < InpMapMinScore)                 note = "LOW MTF SCORE";
         else if(!ValidateTradeRisk(risk, atr, sp, risk_err)) note = risk_err;
         else if(InpRequireRoom && room < 0)                note = "UNKNOWN ROOM";
         else if(InpRequireRoom && room < InpMinRR1)        note = "OPPOSING ZONE TOO CLOSE";
         else if(dist > InpMaxZoneDistATR)                  note = "PRICE TOO FAR";
         bool ok = (note == "");
         if(out.valid && ((out.tradeable && !ok) || (out.tradeable == ok && (!out.is_mtf || ready <= out.ready)))) continue;
         out.valid = true; out.tradeable = ok; out.is_mtf = true;
         out.id = StringFormat("%d", k);
         out.note = ok ? StringFormat("MTF %s %s -> MSS+FVG", TFN[mz.tf], mz.tag) : note;
         out.top = mz.top; out.bot = mz.bot; out.entry = entry; out.sl = sl;
         out.tp1 = entry + dir * risk * InpMinRR1; out.room = room; out.score = eq_score; out.ready = ready;
      }
   }
}
//================ MTF MAP (LIVE & HISTORICAL) ================
int SessKey(const datetime gmt)
{
   int h = (int)(((long)gmt % 86400) / 3600);
   long day = (long)gmt / 86400;
   int id = 3;
   if(h >= InpAsianStartHour && h < InpAsianEndHour) id = 0;
   else if(h >= InpAsianEndHour && h < InpNYOpenGMT) id = 1;
   else if(h >= InpNYOpenGMT && h < InpOffHourGMT)   id = 2;
   else if(h < InpAsianStartHour)                    day -= 1;
   return (int)day * 4 + id;
}
datetime BarEndTime(const ENUM_TIMEFRAMES tf, const datetime t_open)
{
   if(tf == PERIOD_MN1)
   {
      MqlDateTime d;
      TimeToStruct(t_open, d);
      d.mon++;
      if(d.mon > 12) { d.mon = 1; d.year++; }
      d.day = 1; d.hour = 0; d.min = 0; d.sec = 0;
      return StructToTime(d);
   }
   if(tf == PERIOD_W1) return t_open + 7 * 86400;
   return t_open + PeriodSeconds(tf);
}
double ATR(const MqlRates &r[], int n)
{
   int m = MathMin(14, n - 1);
   double s = 0;
   for(int i = n - m; i < n; i++)
      s += MathMax(r[i].high, r[i-1].close) - MathMin(r[i].low, r[i-1].close);
   return (m > 0) ? s / m : 0;
}
bool IsSwing(const MqlRates &r[], int i, int n, bool high)
{
   if(i < InpSwing || i >= n - InpSwing) return false;
   for(int k = 1; k <= InpSwing; k++)
   {
      if(high && (r[i].high <= r[i-k].high || r[i].high < r[i+k].high)) return false;
      if(!high && (r[i].low >= r[i-k].low || r[i].low > r[i+k].low)) return false;
   }
   return true;
}
void AddRaw(Zone &dst[], double bot, double top, int w, int tf, int dir, string tag)
{
   if(top <= bot) return;
   int n = ArraySize(dst);
   ArrayResize(dst, n + 1, 200);
   dst[n].bot = bot; dst[n].top = top; dst[n].score = w; dst[n].tf = tf; dst[n].dir = dir; dst[n].tag = tag;
}
int TrendOf(const MqlRates &r[], int n)
{
   double h1 = 0, h2 = 0, l1 = 0, l2 = 0;
   for(int i = n-1-InpSwing; i >= InpSwing && (h2 == 0 || l2 == 0); i--)
   {
      if(h2 == 0 && IsSwing(r,i,n,true))  { if(h1 == 0) h1 = r[i].high; else h2 = r[i].high; }
      if(l2 == 0 && IsSwing(r,i,n,false)) { if(l1 == 0) l1 = r[i].low;  else l2 = r[i].low;  }
   }
   if(h2 == 0 || l2 == 0) return 0;
   if(h1 > h2 && l1 > l2) return 1;
   if(h1 < h2 && l1 < l2) return -1;
   return 0;
}
void MapSwings(Zone &dst[], const MqlRates &r[], int n, int t, double atr)
{
   double min_w = MathMax(_Point * 2.0, 0.10 * atr);
   for(int i = InpSwing; i < n - InpSwing; i++)
      for(int side = 0; side < 2; side++)
      {
         bool high = (side == 0);
         if(!IsSwing(r,i,n,high)) continue;
         double top, bot;
         if(high)
         {
            top = r[i].high;
            bot = MathMax(MathMax(r[i].open, r[i].close), top - 0.5*atr);
            if(bot > top - min_w) bot = top - min_w;
         }
         else
         {
            bot = r[i].low;
            top = MathMin(MathMin(r[i].open, r[i].close), bot + 0.5*atr);
            if(top < bot + min_w) top = bot + min_w;
         }
         bool flip = false, dead = false;
         for(int j = i+1; j < n && !dead; j++)
         {
            bool above = r[j].close > top, below = r[j].close < bot;
            if(!flip && ((high && above) || (!high && below))) flip = true;
            else if(flip && ((high && below) || (!high && above))) dead = true;
         }
         if(!dead)
         {
            int zdir = flip ? (high ? 1 : -1) : (high ? -1 : 1);
            AddRaw(dst, bot, top, TFW[t], t, zdir, flip ? "Flip" : (high ? "SwH" : "SwL"));
         }
      }
}
void Imbalance(Zone &dst[], const MqlRates &r[], int n, int t, double atr)
{
   for(int i = MathMax(3, n-150); i < n; i++)
   {
      for(int d = -1; d <= 1; d += 2)
      {
         double bot = (d > 0) ? r[i-2].high : r[i].high;
         double top = (d > 0) ? r[i].low    : r[i-2].low;
         if(top - bot < 0.25*atr) continue;
         bool filled = false;
         for(int j = i+1; j < n && !filled; j++)
            filled = (d > 0) ? r[j].low <= bot : r[j].high >= top;
         if(!filled) AddRaw(dst, bot, top, TFW[t]*7/10, t, d, "FVG");
      }
      double body = r[i].close - r[i].open;
      if(MathAbs(body) < 1.2*atr) continue;
      int dir = (body > 0) ? 1 : -1;
      for(int k = i-1; k >= MathMax(0, i-3); k--)
      {
         if((r[k].close - r[k].open)*dir >= 0) continue;
         bool broke = (dir > 0) ? r[i].close > r[k].high : r[i].close < r[k].low;
         for(int j = i+1; j < n && broke; j++)
            if((dir > 0 && r[j].close < r[k].low) || (dir < 0 && r[j].close > r[k].high)) broke = false;
         if(broke) AddRaw(dst, r[k].low, r[k].high, TFW[t]*8/10, t, dir, "OB");
         break;
      }
   }
}
void Sessions(Zone &dst[], const MqlRates &r[], int n, double atr, datetime ref_server_t,
              int &out_sess, double &out_asiaH, double &out_asiaL, double &out_prevH, double &out_prevL)
{
   int now = SessKey(ref_server_t - GmtOffsetAt(ref_server_t)), pk = -1;
   out_sess = ((now % 4) + 4) % 4;
   out_asiaH = 0; out_asiaL = 0; out_prevH = 0; out_prevL = 0;
   int nday = (now - out_sess) / 4;
   for(int i = n-1; i >= 0; i--)
   {
      int k = SessKey(r[i].time - GmtOffsetAt(r[i].time));
      int kid = ((k % 4) + 4) % 4;
      int kday = (k - kid) / 4;
      if(kday == nday && kid == 0)
      {
         out_asiaH = (out_asiaH == 0) ? r[i].high : MathMax(out_asiaH, r[i].high);
         out_asiaL = (out_asiaL == 0) ? r[i].low  : MathMin(out_asiaL, r[i].low);
      }
      if(k < now && kid != 3)
      {
         if(pk < 0) { pk = k; out_prevH = r[i].high; out_prevL = r[i].low; }
         else if(k == pk) { out_prevH = MathMax(out_prevH, r[i].high); out_prevL = MathMin(out_prevL, r[i].low); }
      }
   }
   double w = 0.15*atr;
   if(out_prevH > 0) { AddRaw(dst, out_prevH-w, out_prevH, 14, 6, 0, "SesH"); AddRaw(dst, out_prevL, out_prevL+w, 14, 6, 0, "SesL"); }
   if(out_asiaH > 0 && out_sess > 0) { AddRaw(dst, out_asiaH-w, out_asiaH, 14, 6, 0, "AsiaH"); AddRaw(dst, out_asiaL, out_asiaL+w, 14, 6, 0, "AsiaL"); }
}
void ScanTF(Zone &dst[], const MqlRates &r[], int n, int t, datetime ref_server_t,
            double &out_atr, int &out_trend,
            int &out_sess, double &out_asiaH, double &out_asiaL, double &out_prevH, double &out_prevL)
{
   ArrayResize(dst, 0);
   out_atr = ATR(r, n);
   out_trend = TrendOf(r, n);
   if(t <= 4 || t == 6) MapSwings(dst, r, n, t, out_atr);
   if(t >= 3 && t <= 6) Imbalance(dst, r, n, t, out_atr);
   if(t <= 2)
   {
      string p = (t == 0) ? "PM" : (t == 1) ? "PW" : "PD";
      AddRaw(dst, r[n-1].high - 0.1*out_atr, r[n-1].high, TFW[t], t, 0, p + "H");
      AddRaw(dst, r[n-1].low, r[n-1].low + 0.1*out_atr, TFW[t], t, 0, p + "L");
   }
   if(t == 6) Sessions(dst, r, n, out_atr, ref_server_t, out_sess, out_asiaH, out_asiaL, out_prevH, out_prevL);
}
void Merge(const double px, const double a_d1, const double a_h1, const double a_m15)
{
   int n = ArraySize(raw);
   ArrayResize(zones, 0);
   if(n == 0) return;
   double mw = InpMaxWidth * a_h1;
   for(int q = 0; q < n; q++)
   {
      if(raw[q].top - raw[q].bot <= mw) continue;
      string e = StringSubstr(raw[q].tag, StringLen(raw[q].tag) - 1);
      double c = (raw[q].top + raw[q].bot) / 2.0;
      if(e == "L")      raw[q].top = raw[q].bot + mw;
      else if(e == "H") raw[q].bot = raw[q].top - mw;
      else              { raw[q].bot = c - mw/2; raw[q].top = c + mw/2; }
   }
   for(int a = 1; a < n; a++)
   {
      Zone key = raw[a];
      int b = a - 1;
      while(b >= 0 && raw[b].bot > key.bot) { raw[b+1] = raw[b]; b--; }
      raw[b+1] = key;
   }
   int i = 0;
   while(i < n)
   {
      Zone z = raw[i];
      bool has_neutral = (z.dir == 0);
      int best = i;
      double sum = raw[i].score;
      string seen = "|" + TFN[z.tf] + raw[i].tag + "|";
      int j = i + 1;
      for(; j < n; j++)
      {
         if(raw[j].bot - z.top > InpMergeATR * a_m15) break;
         if(MathMax(z.top, raw[j].top) - z.bot > mw) break;
         if(z.dir != 0 && raw[j].dir != 0 && z.dir != raw[j].dir) break;
         if(raw[j].dir == 0) has_neutral = true;
         z.top = MathMax(z.top, raw[j].top);
         string id = "|" + TFN[raw[j].tf] + raw[j].tag + "|";
         if(StringFind(seen, id) < 0) { seen += id; sum += raw[j].score; }
         if(raw[j].score > raw[best].score) best = j;
      }
      if(has_neutral) z.dir = 0;
      z.tf = raw[best].tf; z.tag = raw[best].tag;
      double bonus = MathMin(40.0, 0.35 * (sum - raw[best].score));
      double mid = (z.top + z.bot) / 2.0;
      if(MathAbs(mid - MathRound(mid/InpGoldPsychStep)*InpGoldPsychStep) <= 0.2*a_m15) bonus += 5;
      z.score = (int)MathMin(100.0, raw[best].score + bonus);
      if(z.score >= InpMapMinScore && MathAbs(mid - px) <= InpRangeATR * a_d1)
      {
         int m = ArraySize(zones);
         ArrayResize(zones, m + 1, 100);
         zones[m] = z;
      }
      i = j;
   }
}
void DeOverlap()
{
   Zone keep[];
   int n = ArraySize(zones), m = 0;
   if(n == 0) return;
   bool taken[];
   ArrayResize(taken, n);
   ArrayInitialize(taken, false);
   for(int k = 0; k < n; k++)
   {
      int best = -1;
      for(int i = 0; i < n; i++)
         if(!taken[i] && (best < 0 || zones[i].score > zones[best].score)) best = i;
      taken[best] = true;
      bool hit = false;
      for(int j = 0; j < m && !hit; j++)
         hit = (zones[best].bot <= keep[j].top && zones[best].top >= keep[j].bot);
      if(hit) continue;
      ArrayResize(keep, m + 1);
      int p = m - 1;
      while(p >= 0 && keep[p].bot > zones[best].bot) { keep[p+1] = keep[p]; p--; }
      keep[p+1] = zones[best];
      m++;
   }
   ArrayResize(zones, m);
   for(int i = 0; i < m; i++) zones[i] = keep[i];
}
void LoadHistTFClosed(const int t, const int want_bars)
{
   int avail = Bars(_Symbol, TFS[t]) - 1;
   int want = MathMin(avail, want_bars);
   ArraySetAsSeries(g_hist_r[t].r, false);
   int got = (want >= 20) ? CopyRates(_Symbol, TFS[t], 1, want, g_hist_r[t].r) : 0;
   g_hist_r[t].n = (got >= 20) ? got : 0;
   g_hist_cur[t] = -1;
   g_hist_trend[t] = 0;
   g_tf_last_t[t] = 0;
   g_hist_last_closed[t] = (g_hist_r[t].n > 0) ? g_hist_r[t].r[g_hist_r[t].n - 1].time : 0;
}
void LoadHistHTF(const datetime start_t)
{
   int sh = iBarShift(_Symbol, InpHTF, start_t, false);
   if(sh < 1) sh = 1;
   int avail = Bars(_Symbol, InpHTF) - 1;
   int want = MathMin(avail, sh + 40);
   ArraySetAsSeries(g_htf_r, false);
   int got = (want >= 20) ? CopyRates(_Symbol, InpHTF, 1, want, g_htf_r) : 0;
   g_htf_n = (got >= 20) ? got : 0;
   g_htf_cur = -1;
   g_htf_last_closed = (g_htf_n > 0) ? g_htf_r[g_htf_n - 1].time : 0;
}
void RefreshHistHTF()
{
   if(g_htf_n < 20)
   {
      if(Bars(_Symbol, InpHTF) - 1 >= 20)
      {
         LoadHistHTF((gN > 0) ? gT[0] : TimeCurrent());
         if(gN > 0 && g_htf_n >= 20)
         {
            datetime prev_ref = gT[gN - 1] + PeriodSeconds();
            while(g_htf_cur + 1 < g_htf_n && BarEndTime(InpHTF, g_htf_r[g_htf_cur + 1].time) <= prev_ref)
               g_htf_cur++;
         }
      }
      return;
   }
   datetime latest_closed = iTime(_Symbol, InpHTF, 1);
   if(latest_closed <= 0 || latest_closed <= g_htf_last_closed) return;
   int sh = iBarShift(_Symbol, InpHTF, g_htf_last_closed, true);
   if(sh > 1)
   {
      MqlRates add_r[];
      ArraySetAsSeries(add_r, false);
      int got = CopyRates(_Symbol, InpHTF, 1, sh - 1, add_r);
      if(got > 0)
      {
         int old_n = g_htf_n;
         ArrayResize(g_htf_r, old_n + got, 64);
         int added = 0;
         for(int k = 0; k < got; k++)
         {
            if(add_r[k].time > g_htf_last_closed)
            {
               g_htf_r[old_n + added] = add_r[k];
               g_htf_last_closed = add_r[k].time;
               added++;
            }
         }
         g_htf_n = old_n + added;
         ArrayResize(g_htf_r, g_htf_n);
         return;
      }
   }
   LoadHistHTF((gN > 0) ? gT[0] : TimeCurrent());
   if(gN > 0 && g_htf_n >= 20)
   {
      datetime prev_ref = gT[gN - 1] + PeriodSeconds();
      while(g_htf_cur + 1 < g_htf_n && BarEndTime(InpHTF, g_htf_r[g_htf_cur + 1].time) <= prev_ref)
         g_htf_cur++;
   }
}
void PrepareHistMTF(const datetime start_t)
{
   for(int t = 0; t < NTF; t++)
   {
      int sh = iBarShift(_Symbol, TFS[t], start_t, false);
      if(sh < 1) sh = 1;
      LoadHistTFClosed(t, sh + TFB[t] + 20);
   }
   LoadHistHTF(start_t);
}
void RefreshHistMTF()
{
   for(int t = 0; t < NTF; t++)
   {
      if(g_hist_r[t].n < 20)
      {
         if(Bars(_Symbol, TFS[t]) - 1 >= 20)
         {
            LoadHistTFClosed(t, TFB[t] + 20);
            if(gN > 0 && g_hist_r[t].n >= 20)
            {
               datetime prev_ref = gT[gN - 1] + PeriodSeconds();
               while(g_hist_cur[t] + 1 < g_hist_r[t].n && BarEndTime(TFS[t], g_hist_r[t].r[g_hist_cur[t] + 1].time) <= prev_ref)
                  g_hist_cur[t]++;
            }
         }
         continue;
      }
      datetime latest_closed = iTime(_Symbol, TFS[t], 1);
      if(latest_closed <= 0 || latest_closed <= g_hist_last_closed[t]) continue;
      int sh = iBarShift(_Symbol, TFS[t], g_hist_last_closed[t], true);
      if(sh > 1)
      {
         MqlRates add_r[];
         ArraySetAsSeries(add_r, false);
         int got = CopyRates(_Symbol, TFS[t], 1, sh - 1, add_r);
         if(got > 0)
         {
            int old_n = g_hist_r[t].n;
            ArrayResize(g_hist_r[t].r, old_n + got, 64);
            int added = 0;
            for(int k = 0; k < got; k++)
            {
               if(add_r[k].time > g_hist_last_closed[t])
               {
                  g_hist_r[t].r[old_n + added] = add_r[k];
                  g_hist_last_closed[t] = add_r[k].time;
                  added++;
               }
            }
            g_hist_r[t].n = old_n + added;
            ArrayResize(g_hist_r[t].r, g_hist_r[t].n);
            continue;
         }
      }
      LoadHistTFClosed(t, TFB[t] + 20);
      if(gN > 0 && g_hist_r[t].n >= 20)
      {
         datetime prev_ref = gT[gN - 1] + PeriodSeconds();
         while(g_hist_cur[t] + 1 < g_hist_r[t].n && BarEndTime(TFS[t], g_hist_r[t].r[g_hist_cur[t] + 1].time) <= prev_ref)
            g_hist_cur[t]++;
      }
   }
   RefreshHistHTF();
}
void UpdateHistoricalMap(const int i)
{
   datetime ref_t = gT[i] + PeriodSeconds();
   int cur_sess_key = SessKey(ref_t - GmtOffsetAt(ref_t));
   bool dirty = false;
   for(int t = 0; t < NTF; t++)
   {
      int n = g_hist_r[t].n;
      if(n < 20) continue;
      while(g_hist_cur[t] + 1 < n && BarEndTime(TFS[t], g_hist_r[t].r[g_hist_cur[t] + 1].time) <= ref_t)
         g_hist_cur[t]++;
      if(g_hist_cur[t] < 19) continue;
      datetime cur_t = g_hist_r[t].r[g_hist_cur[t]].time;
      if(cur_t != g_tf_last_t[t] || (t == 6 && cur_sess_key != g_tf_last_sess))
      {
         g_tf_last_t[t] = cur_t;
         if(t == 6) g_tf_last_sess = cur_sess_key;
         int start_idx = MathMax(0, g_hist_cur[t] - TFB[t] + 1);
         int cnt = g_hist_cur[t] - start_idx + 1;
         MqlRates slice[];
         ArrayResize(slice, cnt);
         for(int k = 0; k < cnt; k++) slice[k] = g_hist_r[t].r[start_idx + k];
         int d_sess = 0;
         double d_aH = 0, d_aL = 0, d_pH = 0, d_pL = 0;
         ScanTF(g_tf_raw[t].items, slice, cnt, t, ref_t, g_tf_atr[t], g_hist_trend[t],
                d_sess, d_aH, d_aL, d_pH, d_pL);
         dirty = true;
      }
   }
   if(dirty || g_zones_are_live)
   {
      ArrayResize(raw, 0);
      for(int t = 0; t < NTF; t++)
      {
         int m = ArraySize(g_tf_raw[t].items);
         if(m == 0) continue;
         int old = ArraySize(raw);
         ArrayResize(raw, old + m, 200);
         for(int k = 0; k < m; k++) raw[old + k] = g_tf_raw[t].items[k];
      }
      double fb = AtrAt(i);
      double a_m15 = g_tf_atr[6] > 0 ? g_tf_atr[6] : fb;
      double a_h1  = g_tf_atr[4] > 0 ? g_tf_atr[4] : a_m15 * 2.0;
      double a_d1  = g_tf_atr[2] > 0 ? g_tf_atr[2] : a_h1 * 4.0;
      Merge(gC[i], a_d1, a_h1, a_m15);
      DeOverlap();
      g_zones_are_live = false;
      g_map_ready = (ArraySize(raw) > 0);
   }
}
bool BuildMap()
{
   ArrayResize(raw, 0);
   ArrayResize(zones, 0);
   datetime now = g_tester ? TimeCurrent() : TimeTradeServer();
   if(now <= 0) now = TimeCurrent();
   int ok_tfs = 0;
   for(int t = 0; t < NTF; t++)
   {
      MqlRates r[];
      ArraySetAsSeries(r, false);
      int n = CopyRates(_Symbol, TFS[t], 1, TFB[t], r);
      if(n < 20)
      {
         atrTF[t] = 0.0; trend[t] = 0;
         if(t == 6) curSess = ((SessKey(now - GmtOffsetAt(now)) % 4) + 4) % 4;
         continue;
      }
      ok_tfs++;
      Zone tf_z[];
      ScanTF(tf_z, r, n, t, now, atrTF[t], trend[t], curSess, sAsiaH, sAsiaL, prevH, prevL);
      int m = ArraySize(tf_z);
      if(m > 0)
      {
         int old = ArraySize(raw);
         ArrayResize(raw, old + m, 200);
         for(int k = 0; k < m; k++) raw[old + k] = tf_z[k];
      }
   }
   if(ok_tfs == 0) return false;
   double fb = (gN > 0) ? AtrAt(gN - 1) : _Point * 80.0;
   double a_m15 = atrTF[6] > 0 ? atrTF[6] : fb;
   double a_h1  = atrTF[4] > 0 ? atrTF[4] : a_m15 * 2.0;
   double a_d1  = atrTF[2] > 0 ? atrTF[2] : a_h1 * 4.0;
   double px = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   Merge(px, a_d1, a_h1, a_m15);
   DeOverlap();
   g_zones_are_live = true;
   return true;
}
//================ SETUP STATE MACHINE ================
void Close(const ENUM_STATE s, const string txt)
{
   g_set.active = false; g_set.state = s; g_last_result = txt;
}
void Finish(const ENUM_STATE s, const double r_exec)
{
   double gross = r_exec + g_set.spread_cost;
   double net   = r_exec - g_set.cost;
   double opt   = net + (g_set.ambig_hit ? g_set.ambig_bonus : 0.0);
   g_total_trades++;
   g_gross_total_r += gross;
   g_net_total_r   += net;
   g_opt_total_r   += opt;
   if(gross > 0) g_gross_wins++;
   if(net > 0)   g_net_wins++;
   int b = g_set.conf >= 78 ? 0 : (g_set.conf >= 65 ? 1 : 2);
   g_n[b]++; g_r[b] += net; g_rg[b] += gross;
   if(net > 0) g_w[b]++;
   datetime ct = gT[g_set.confirmed];
   int sk = SessKey(ct - GmtOffsetAt(ct));
   int sess = ((sk % 4) + 4) % 4;
   if(sess >= 0 && sess < 4)
   {
      g_sn[sess]++; g_sr[sess] += net; g_sgr[sess] += gross;
      if(net > 0) g_sw[sess]++;
   }
   int db = g_set.buy ? 0 : 1;
   g_dn[db]++; g_dr[db] += net; g_dgr[db] += gross;
   if(net > 0) g_dw[db]++;
   int zb = g_set.zone_score >= 90 ? 3 : (g_set.zone_score >= 80 ? 2 : (g_set.zone_score >= 70 ? 1 : 0));
   g_zn[zb]++; g_zr[zb] += net; g_zgr[zb] += gross;
   if(net > 0) g_zw[zb]++;
   int mb = g_set.is_mss_mode ? 1 : 0;
   g_mn[mb]++; g_mr[mb] += net; g_mgr[mb] += gross;
   if(net > 0) g_mw[mb]++;
   Close(s, StringFormat("%s(%s) N:%+.2fR G:%+.2fR", g_set.buy ? "BUY" : "SELL",
                         g_set.is_mss_mode ? "MSS" : "REJ", net, gross));
}
void ConfirmEntry(const int i, const bool live, const double entry, const double sl_px, const double sp)
{
   bool buy = g_set.buy;
   int dir = buy ? 1 : -1;
   double risk = dir * (entry - sl_px);
   g_set.state = ST_CONFIRMED; g_set.confirmed = i; g_set.entry = entry; g_set.sl = sl_px; g_set.risk = risk;
   g_set.tp1 = entry + dir * risk * InpMinRR1;
   g_set.tp2 = entry + dir * risk * InpRR2;
   g_set.spread_cost = sp / risk;
   g_set.cost = (InpCommPriceRT + 2.0 * InpSlippagePoints * _Point) / risk;
   g_set.ambig_hit = false;
   g_set.ambig_bonus = 0.0;
   MarkUsed(g_set.used_key);
   int c = i + g_off;
   BufSig[c] = dir; BufEntry[c] = entry; BufSL[c] = sl_px; BufTP1[c] = g_set.tp1;
   string n = DYN + "SIG_" + IntegerToString((long)gT[i]);
   ObjectCreate(0, n, buy ? OBJ_ARROW_BUY : OBJ_ARROW_SELL, 0, gT[i], entry);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   if(live && InpAlertConfirmed)
      Alert(StringFormat("[QSMC] %s %s (%s) @ %.2f SL %.2f TP1 %.2f (conf %d)",
                         _Symbol, buy ? "BUY" : "SELL", g_set.is_mss_mode ? "MSS+FVG" : "REJ",
                         entry, sl_px, g_set.tp1, g_set.conf));
}
void AttachMssRetestZone(const int i, const double atr)
{
   bool buy = g_set.buy;
   CZone *best_fvg = NULL;
   CZone *best_ob  = NULL;
   int from_bar = MathMax(0, g_set.leg_bar - 2);
   for(int k = m_zones.Total() - 1; k >= 0; k--)
   {
      CZone *z = m_zones.At(k);
      if(z.dead || z.bull != buy || z.bar < from_bar || z.born > i) continue;
      if(z.is_fvg && best_fvg == NULL) best_fvg = z;
      else if(!z.is_fvg && best_ob == NULL) best_ob = z;
   }
   CZone *pick = (best_fvg != NULL) ? best_fvg : best_ob;
   if(pick != NULL)
   {
      g_set.fvg_id = pick.id;
      g_set.top = pick.top;
      g_set.bot = pick.bot;
      return;
   }
   double lo = g_set.sweep_ext, hi = g_set.sweep_ext;
   for(int k = MathMax(0, g_set.leg_bar); k <= i; k++)
   {
      lo = MathMin(lo, gL[k]);
      hi = MathMax(hi, gH[k]);
   }
   double leg_h = MathMax(atr * 0.25, hi - lo);
   g_set.fvg_id = "";
   if(buy) { g_set.top = hi - 0.382 * leg_h; g_set.bot = hi - 0.618 * leg_h; }
   else    { g_set.bot = lo + 0.382 * leg_h; g_set.top = lo + 0.618 * leg_h; }
}
void Manage(const int i, const bool live)
{
   if(!g_set.active || i <= g_set.created) return;
   double atr = AtrAt(i);
   bool buy = g_set.buy;
   int dir = buy ? 1 : -1;
   double sp = SpreadPriceAt(i, live);
   if(g_set.state == ST_CONFIRMED)
   {
      bool sl  = buy ? gL[i] <= g_set.sl  : gH[i] + sp >= g_set.sl;
      bool tp1 = buy ? gH[i] >= g_set.tp1 : gL[i] + sp <= g_set.tp1;
      bool tp2 = buy ? gH[i] >= g_set.tp2 : gL[i] + sp <= g_set.tp2;
      if(sl && (tp1 || tp2))
      {
         g_ambig_count++;
         g_set.ambig_hit = true;
         double cons_r = g_set.tp1_hit ? 0.5 * InpMinRR1 : -1.0;
         double opt_r  = tp2 ? (0.5 * InpMinRR1 + 0.5 * InpRR2) : (0.5 * InpMinRR1);
         g_set.ambig_bonus = opt_r - cons_r;
      }
      if(sl)
      {
         if(g_set.tp1_hit) Finish(ST_PARTIAL, 0.5 * InpMinRR1);
         else              Finish(ST_LOSS, -1.0);
         return;
      }
      if(tp1 && !g_set.tp1_hit) { g_set.tp1_hit = true; g_set.sl = g_set.entry; }
      if(tp2) { Finish(ST_WIN, 0.5 * InpMinRR1 + 0.5 * InpRR2); return; }
      if(i - g_set.confirmed >= BarsFromM5(InpMaxTradeBars))
      {
         double exit_px = buy ? gC[i] : gC[i] + sp;
         double r = (g_set.risk > 0) ? dir * (exit_px - g_set.entry) / g_set.risk : 0.0;
         Finish(ST_INVALID, g_set.tp1_hit ? 0.5 * InpMinRR1 + 0.5 * r : r);
      }
      return;
   }
   CZone *z = NULL;
   if(!g_set.is_mtf_level)
   {
      z = FindZone(g_set.zone_id);
      if(g_set.state != ST_WAIT_FVG)
      {
         if(z == NULL || z.dead)            { Close(ST_INVALID, "ZONE DIED"); return; }
         if(z.generation != g_set.zone_gen || z.bull != g_set.buy)
         { MarkUsed(g_set.used_key); Close(ST_INVALID, "ZONE BROKEN -> BREAKER"); return; }
         g_set.zone_score = z.score;
      }
   }
   if(InpUseHTFBias && g_htf == -dir) { Close(ST_INVALID, "HTF FLIPPED"); return; }
   if(!g_set.is_mss_mode)
   {
      if(buy ? gC[i] < g_set.bot - atr * 0.20 : gC[i] > g_set.top + atr * 0.20)
      { MarkUsed(g_set.used_key); Close(ST_INVALID, "ZONE BROKEN"); return; }
      double away = (buy ? gC[i] - g_set.top : g_set.bot - gC[i]) / atr;
      if(i - g_set.created > BarsFromM5(InpRetestTimeout) || away > InpMaxZoneDistATR)
      { if(z != NULL) z.cooldown = i; Close(ST_INVALID, "EXPIRED / PRICE LEFT"); return; }
      if(gL[i] <= g_set.top && gH[i] >= g_set.bot) g_set.state = ST_RETEST;
      if(g_set.state != ST_RETEST) return;
      if(gL[i] > g_set.top + atr * 0.35 || gH[i] < g_set.bot - atr * 0.35) return;
      string why = "";
      if(Blocked(i, live, why)) { g_block = why; return; }
      double rng = gH[i] - gL[i], body = MathAbs(gC[i] - gO[i]);
      if(rng <= _Point || rng < atr * InpMinTriggerRangeATR || (gC[i] - gO[i]) * dir <= 0) return;
      double wick = buy ? MathMin(gO[i], gC[i]) - gL[i] : gH[i] - MathMax(gO[i], gC[i]);
      bool half = buy ? gC[i] >= gL[i] + rng * 0.5 : gC[i] <= gH[i] - rng * 0.5;
      bool engulf = body >= atr * 0.50 && (buy ? gC[i] > gH[i - 1] : gC[i] < gL[i - 1]);
      if(!((wick / rng >= InpMinRejectionWickRatio && half) || engulf)) return;
      double entry = buy ? gC[i] + sp : gC[i];
      double anchor = buy ? MathMin(gL[i], g_set.bot) : MathMax(gH[i], g_set.top);
      double sl_px = anchor - dir * atr * InpSLBufferATR;
      double risk = dir * (entry - sl_px);
      string risk_err = "";
      if(!ValidateTradeRisk(risk, atr, sp, risk_err)) { g_block = risk_err; return; }
      double rm = Room(buy, entry, risk, true);
      if(InpRequireRoom && (rm < 0 || rm < InpMinRR1)) return;
      ConfirmEntry(i, live, entry, sl_px, sp);
      return;
   }
   int timeout = BarsFromM5(InpRetestTimeout);
   if(g_set.state == ST_READY)
   {
      if(buy ? gC[i] < g_set.level_bot - atr * 0.35 : gC[i] > g_set.level_top + atr * 0.35)
      { MarkUsed(g_set.used_key); Close(ST_INVALID, "LEVEL BROKEN"); return; }
      double away = (buy ? gC[i] - g_set.level_top : g_set.level_bot - gC[i]) / atr;
      if(i - g_set.created > timeout || away > InpMaxZoneDistATR)
      { if(z != NULL) z.cooldown = i; Close(ST_INVALID, "EXPIRED / PRICE LEFT"); return; }
      if(gL[i] <= g_set.level_top && gH[i] >= g_set.level_bot)
      {
         g_set.sweep_ext = buy ? gL[i] : gH[i];
         g_set.leg_bar = i;
         g_set.state = ST_WAIT_MSS;
      }
      else return;
   }
   if(g_set.state == ST_WAIT_MSS)
   {
      if(buy ? gC[i] < g_set.level_bot - atr * 0.45 : gC[i] > g_set.level_top + atr * 0.45)
      { MarkUsed(g_set.used_key); Close(ST_INVALID, "LEVEL BROKEN (NO MSS)"); return; }
      if(buy ? gL[i] < g_set.sweep_ext : gH[i] > g_set.sweep_ext)
      {
         g_set.sweep_ext = buy ? gL[i] : gH[i];
         g_set.leg_bar = i;
      }
      if(i - g_set.leg_bar > timeout)
      { if(z != NULL) z.cooldown = i; Close(ST_INVALID, "MSS TIMEOUT"); return; }
      bool valid_side = buy ? (gC[i] >= g_set.level_bot - atr * 0.15) : (gC[i] <= g_set.level_top + atr * 0.15);
      if(g_int_mss == dir && g_int_mss_bar == i && valid_side)
      {
         g_set.mss_bar = i;
         AttachMssRetestZone(i, atr);
         g_set.state = ST_WAIT_FVG;
      }
      return;
   }
   if(g_set.state == ST_WAIT_FVG)
   {
      if(buy ? gC[i] < g_set.sweep_ext - atr * 0.15 : gC[i] > g_set.sweep_ext + atr * 0.15)
      { MarkUsed(g_set.used_key); Close(ST_INVALID, "SWEEP INVALIDATED"); return; }
      if(i - g_set.mss_bar > timeout)
      { if(z != NULL) z.cooldown = i; Close(ST_INVALID, "FVG RETEST TIMEOUT"); return; }
      if(g_set.fvg_id != "")
      {
         CZone *fz = FindZone(g_set.fvg_id);
         if(fz != NULL && !fz.dead) { g_set.top = fz.top; g_set.bot = fz.bot; }
      }
      else if(i == g_set.mss_bar + 1)
      {
         AttachMssRetestZone(i, atr);
      }
      if(!(gL[i] <= g_set.top && gH[i] >= g_set.bot)) return;
      string why = "";
      if(Blocked(i, live, why)) { g_block = why; return; }
      double rng = gH[i] - gL[i], body = MathAbs(gC[i] - gO[i]);
      if(rng <= _Point || rng < atr * InpMinTriggerRangeATR || (gC[i] - gO[i]) * dir <= 0) return;
      double wick = buy ? MathMin(gO[i], gC[i]) - gL[i] : gH[i] - MathMax(gO[i], gC[i]);
      bool half = buy ? gC[i] >= gL[i] + rng * 0.5 : gC[i] <= gH[i] - rng * 0.5;
      bool engulf = body >= atr * 0.45 && (buy ? gC[i] > gH[i - 1] : gC[i] < gL[i - 1]);
      bool clean_reject = (body >= rng * 0.45 && (buy ? gC[i] > g_set.bot : gC[i] < g_set.top));
      if(!((wick / rng >= InpMinRejectionWickRatio && half) || engulf || clean_reject)) return;
      double entry = buy ? gC[i] + sp : gC[i];
      double sl_px = g_set.sweep_ext - dir * atr * InpSLBufferATR;
      double risk = dir * (entry - sl_px);
      string risk_err = "";
      if(!ValidateTradeRisk(risk, atr, sp, risk_err)) { g_block = risk_err; return; }
      double rm = Room(buy, entry, risk, true);
      if(InpRequireRoom && (rm < 0 || rm < InpMinRR1)) return;
      ConfirmEntry(i, live, entry, sl_px, sp);
   }
}
void Evaluate(const int i, const bool live)
{
   MakePlan(i, live, true, g_pbuy);
   MakePlan(i, live, false, g_psell);
   if(g_set.active) return;
   g_block = "";
   if(i < 120) return;
   string why = "";
   if(Blocked(i, live, why)) { g_block = why; return; }
   if(gADX[i] < InpADXChopLevel) { g_block = "CHOPPY (ADX)"; return; }
   bool use_buy = g_pbuy.valid && g_pbuy.tradeable;
   bool use_sell = g_psell.valid && g_psell.tradeable;
   if(!use_buy && !use_sell) { g_block = "NO QUALIFIED ZONE"; return; }
   bool buy = use_buy && (!use_sell || g_pbuy.ready >= g_psell.ready);
   SPlan p = buy ? g_pbuy : g_psell;
   g_set.active = true; g_set.buy = buy; g_set.tp1_hit = false; g_set.ambig_hit = false;
   g_set.created = i; g_set.leg_bar = i; g_set.mss_bar = -1; g_set.fvg_id = "";
   g_set.top = p.top; g_set.bot = p.bot; g_set.level_top = p.top; g_set.level_bot = p.bot;
   g_set.sweep_ext = buy ? p.bot : p.top;
   g_set.entry = p.entry; g_set.conf = p.ready; g_set.zone_score = p.score;
   g_set.spread_cost = 0.0; g_set.cost = 0.0; g_set.ambig_bonus = 0.0;
   if(p.is_mtf)
   {
      int idx = (int)StringToInteger(p.id);
      if(idx < 0 || idx >= ArraySize(zones)) { g_set.active = false; return; }
      g_set.is_mtf_level = true;
      g_set.is_mss_mode  = true;
      g_set.zone_id      = TFN[zones[idx].tf] + "_" + zones[idx].tag;
      g_set.zone_gen     = 0;
      g_set.used_key     = MtfUsedKey(zones[idx], buy);
   }
   else
   {
      CZone *z = FindZone(p.id);
      if(z == NULL) { g_set.active = false; return; }
      g_set.is_mtf_level = false;
      g_set.zone_id      = p.id;
      g_set.zone_gen     = z.generation;
      g_set.used_key     = ZoneUsedKey(z);
      if(InpEntryMode == MODE_REJECTION)     g_set.is_mss_mode = false;
      else if(InpEntryMode == MODE_MSS_FVG)  g_set.is_mss_mode = true;
      else
      {
         bool golden_fast = (z.score >= InpMinGoldenScore && (z.type == "BREAKER" || z.origin == "MSS" || z.judas));
         g_set.is_mss_mode = !golden_fast;
      }
   }
   if(gL[i] <= p.top && gH[i] >= p.bot)
   {
      g_set.sweep_ext = buy ? gL[i] : gH[i];
      g_set.leg_bar = i;
      g_set.state = g_set.is_mss_mode ? ST_WAIT_MSS : ST_RETEST;
   }
   else g_set.state = ST_READY;
}
void ProcessBar(const int i, const bool live)
{
   FlowAndProfile(i);
   AsiaAndJudas(i, live);
   Liquidity(i);
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z.born < i) UpdateZone(z, i, true);
   }
   Structure(i);
   FVG(i);
   Absorption(i);
   Divergence(i);
   if(InpOFAdvanced) UpdateOrderFlow(i);
   int max_fvg_age = BarsFromM5(90);
   int max_ob_age  = BarsFromM5(InpZoneMaxAge);
   for(int k = m_zones.Total() - 1; k >= 0; k--)
   {
      CZone *z = m_zones.At(k);
      if(z.dead || i - z.born > (z.is_fvg ? max_fvg_age : max_ob_age))
      {
         RecordHistScore(z.peak_score);
         m_zones.Delete(k);
      }
   }
   UpdateHistoricalMap(i);
   Context(i);
   ScoreAll(i);
   Manage(i, live);
   Evaluate(i, live);
   BrxProcess(i, live);
}
//================ SMART BREAKOUT & REVERSAL ENGINE ================
//BRX-CORE-BEGIN
// Closed bars only (no repaint). Scores are rule scores, NOT probabilities.
#define BRX_MAXL 48
#define BRX_MAXT 48
enum ENUM_BRX_SRC { BRX_SWING, BRX_ASIA, BRX_PDAY };
enum ENUM_BRX_ST  { BRX_FREE, BRX_ARMED, BRX_BROKEN, BRX_WAIT_MSS };
enum ENUM_BRX_SIG { SIG_BREAKOUT, SIG_RETEST, SIG_REVERSAL };
struct SBrxLevel
{
   int    st, src, born, event_bar, score, dir;  // dir: break direction, or reversal direction in WAIT_MSS
   bool   is_high, fake;
   double price, extreme;
};
struct SBrxTrade
{
   bool   open;
   int    type, dir, bar;
   bool   high_conf;
   double entry, sl, tp, cost_r;
};
SBrxLevel g_bl[BRX_MAXL];
SBrxTrade g_bt[BRX_MAXT];
int    g_bx_n[3], g_bx_w[3], g_bx_hn = 0, g_bx_hw = 0;
double g_bx_r[3], g_bx_hr = 0;
long   g_bx_day = -1, g_bx_asia_day = -1;
int    g_bx_days = 0;
double g_bx_dhi = 0, g_bx_dlo = 0;
bool   g_bx_squeeze = false;

void BrxReset()
{
   for(int k = 0; k < BRX_MAXL; k++) g_bl[k].st = BRX_FREE;
   for(int k = 0; k < BRX_MAXT; k++) g_bt[k].open = false;
   for(int k = 0; k < 3; k++) { g_bx_n[k] = 0; g_bx_w[k] = 0; g_bx_r[k] = 0.0; }
   g_bx_hn = 0; g_bx_hw = 0; g_bx_hr = 0.0;
   g_bx_day = -1; g_bx_asia_day = -1; g_bx_days = 0; g_bx_dhi = 0; g_bx_dlo = 0; g_bx_squeeze = false;
}
void BrxAddLevel(const int i, const double price, const bool is_high, const int src)
{
   if(price <= 0) return;
   double tol = AtrAt(i) * 0.15;
   int slot = -1, oldest = -1;
   for(int k = 0; k < BRX_MAXL; k++)
   {
      if(g_bl[k].st == BRX_FREE) { if(slot < 0) slot = k; continue; }
      if(g_bl[k].is_high == is_high && MathAbs(g_bl[k].price - price) <= tol)
      {
         if(src > g_bl[k].src) g_bl[k].src = src;
         return;
      }
      if(g_bl[k].st == BRX_ARMED && (oldest < 0 || g_bl[k].born < g_bl[oldest].born)) oldest = k;
   }
   if(slot < 0) slot = oldest;
   if(slot < 0) return;
   g_bl[slot].st = BRX_ARMED; g_bl[slot].src = src; g_bl[slot].born = i; g_bl[slot].event_bar = -1;
   g_bl[slot].score = 0; g_bl[slot].dir = 0; g_bl[slot].is_high = is_high; g_bl[slot].fake = false;
   g_bl[slot].price = price; g_bl[slot].extreme = price;
}
void BrxCollectLevels(const int i)
{
   int p = i - InpSwing;
   if(p >= InpSwing)
   {
      if(Fractal(p, InpSwing, true))  BrxAddLevel(i, gH[p], true,  BRX_SWING);
      if(Fractal(p, InpSwing, false)) BrxAddLevel(i, gL[p], false, BRX_SWING);
   }
   if(g_asia_done && g_asia_day != g_bx_asia_day)
   {
      g_bx_asia_day = g_asia_day;
      BrxAddLevel(i - 1, g_asia_hi, true,  BRX_ASIA);
      BrxAddLevel(i - 1, g_asia_lo, false, BRX_ASIA);
   }
   long day = DayKey(gT[i]);   // broker day = same candle as the chart D1
   if(day != g_bx_day)
   {
      // first loaded day is partial, so it is never published as previous day
      if(g_bx_days >= 2) { BrxAddLevel(i - 1, g_bx_dhi, true, BRX_PDAY); BrxAddLevel(i - 1, g_bx_dlo, false, BRX_PDAY); }
      g_bx_day = day; g_bx_days++;
      g_bx_dhi = gH[i]; g_bx_dlo = gL[i];
   }
   else
   {
      g_bx_dhi = MathMax(g_bx_dhi, gH[i]);
      g_bx_dlo = MathMin(g_bx_dlo, gL[i]);
   }
}
// true when the 12 bars BEFORE bar i were compressed versus the 50 bars before them
bool BrxSqueeze(const int i)
{
   if(i < 64) return false;
   double s = 0, l = 0;
   for(int k = i - 62; k <= i - 1; k++)
   {
      double tr = MathMax(gH[k], gC[k - 1]) - MathMin(gL[k], gC[k - 1]);
      if(k >= i - 12) s += tr; else l += tr;
   }
   return (l > 0 && s / 12.0 < 0.75 * l / 50.0);
}
bool BrxNearMapZone(const int i, const int dir)
{
   if(!g_map_ready) return false;
   double tol = AtrAt(i) * 0.25;
   for(int k = 0; k < ArraySize(zones); k++)
   {
      if(zones[k].score < InpMapMinScore) continue;
      if(zones[k].dir != 0 && zones[k].dir != dir) continue;
      if(gL[i] <= zones[k].top + tol && gH[i] >= zones[k].bot - tol) return true;
   }
   return false;
}
int BrxBreakScore(const int i, const double level, const int dir)
{
   double atr = AtrAt(i), rng = gH[i] - gL[i], body = (gC[i] - gO[i]) * dir;
   if(rng <= 0) return 0;
   double close_pos = (dir > 0) ? (gC[i] - gL[i]) / rng : (gH[i] - gC[i]) / rng;
   double against_wick = 1.0 - close_pos;
   double avg = AvgVol(i);
   int s = 0;
   if(body >= atr * InpImpulseBodyATR && body / rng >= 0.60) s += 20;
   if(close_pos >= 0.75) s += 10;
   if(avg > 0 && gV[i] >= avg * InpVolumeImpulseMult) s += 15;
   if(BrxSqueeze(i)) s += 10;
   if(g_htf == dir) s += 10; else if(g_htf == -dir) s -= 10;
   if(g_h1_trend == dir) s += 10;
   if(g_ema_align == dir) s += 10;
   double sl = level - dir * atr * InpSLBufferATR;
   double room = Room(dir > 0, gC[i], MathAbs(gC[i] - sl), true);
   if(room >= InpMinRR1) s += 15;
   if(against_wick > 0.40) s -= 15;
   if((gC[i] - level) * dir > atr * 1.5) s -= 10;   // over-extended: chasing
   return (int)MathMax(0, MathMin(100, s));
}
// Reversal / fakeout quality. dir = direction of the reversal
int BrxReversalScore(const int i, const double level, const double extreme, const int dir)
{
   double atr = AtrAt(i), rng = gH[i] - gL[i];
   if(rng <= 0) return 0;
   double wick = (dir > 0) ? MathMin(gO[i], gC[i]) - gL[i] : gH[i] - MathMax(gO[i], gC[i]);
   double body = (gC[i] - gO[i]) * dir;
   double avg = AvgVol(i);
   int s = 0;
   if(MathAbs(extreme - level) >= atr * 0.10) s += 20;                    // real liquidity taken
   if(wick / rng >= InpMinRejectionWickRatio || body >= atr * 0.60) s += 15;
   if(avg > 0 && gV[i] >= avg * InpVolumeImpulseMult) s += 10;
   if(g_div == dir && g_div_bar >= 0 && i - g_div_bar <= BarsFromM5(InpDivValidBars)) s += 15;
   if(avg > 0 && gV[i] >= avg * InpAbsorptionVolMult && wick / rng >= InpAbsorptionWickRatio) s += 10;
   if(g_rng_hi > g_rng_lo)
   {
      double eq = (g_rng_hi + g_rng_lo) * 0.5;
      if((dir > 0 && level <= eq) || (dir < 0 && level >= eq)) s += 10;   // discount / premium
   }
   if(BrxNearMapZone(i, dir)) s += 10;
   if(g_htf != -dir) s += 10;
   if(SweepDeltaFlip(i, dir)) s += 10;
   return (int)MathMax(0, MathMin(100, s));
}
void BrxEmit(const int i, const bool live, const int type, const int dir, const int score, const double sl)
{
   if(score < InpBrxMinScore) return;
   string why = "";
   if(Blocked(i, live, why)) return;
   double atr = AtrAt(i), sp = SpreadPriceAt(i, live);
   double entry = (dir > 0) ? gC[i] + sp : gC[i];
   double risk = dir * (entry - sl);
   if(!ValidateTradeRisk(risk, atr, sp, why)) return;
   double tp = entry + dir * risk * InpMinRR1;
   for(int k = 0; k < BRX_MAXT; k++)
   {
      // one open tracked signal per type and direction (avoids counting a cluster of levels twice)
      if(g_bt[k].open && g_bt[k].type == type && g_bt[k].dir == dir) return;
   }
   for(int k = 0; k < BRX_MAXT; k++)
   {
      if(g_bt[k].open) continue;
      g_bt[k].open = true; g_bt[k].type = type; g_bt[k].dir = dir; g_bt[k].bar = i;
      g_bt[k].high_conf = (score >= InpBrxHighScore);
      g_bt[k].entry = entry; g_bt[k].sl = sl; g_bt[k].tp = tp;
      g_bt[k].cost_r = (InpCommPriceRT + 2.0 * InpSlippagePoints * _Point) / risk;
      BrxOnSignal(i, live, type, dir, score, entry, sl, tp);
      return;
   }
}
void BrxClose(const int k, const double r_exec)
{
   double net = r_exec - g_bt[k].cost_r;
   int t = g_bt[k].type;
   g_bx_n[t]++; g_bx_r[t] += net;
   if(net > 0) g_bx_w[t]++;
   if(g_bt[k].high_conf) { g_bx_hn++; g_bx_hr += net; if(net > 0) g_bx_hw++; }
   g_bt[k].open = false;
}
// Outcome tracking: single target, stop checked first on ambiguous bars
void BrxTrack(const int i, const bool live)
{
   double sp = SpreadPriceAt(i, live);
   for(int k = 0; k < BRX_MAXT; k++)
   {
      if(!g_bt[k].open || i <= g_bt[k].bar) continue;
      int d = g_bt[k].dir;
      double risk = d * (g_bt[k].entry - g_bt[k].sl);
      bool sl = (d > 0) ? gL[i] <= g_bt[k].sl : gH[i] + sp >= g_bt[k].sl;
      bool tp = (d > 0) ? gH[i] >= g_bt[k].tp : gL[i] + sp <= g_bt[k].tp;
      if(sl) BrxClose(k, -1.0);
      else if(tp) BrxClose(k, InpMinRR1);
      else if(i - g_bt[k].bar >= BarsFromM5(InpMaxTradeBars))
      {
         double exit_px = (d > 0) ? gC[i] : gC[i] + sp;
         BrxClose(k, d * (exit_px - g_bt[k].entry) / risk);
      }
   }
}
void BrxStep(const int i, const bool live, const int k)
{
   double atr = AtrAt(i), buf = atr * InpBrxBufferATR;
   int side = g_bl[k].is_high ? 1 : -1;     // direction that breaks this level
   double px = g_bl[k].price;
   if(g_bl[k].st == BRX_ARMED)
   {
      if(i <= g_bl[k].born) return;
      if(i - g_bl[k].born > BarsFromM5(InpBrxLevelAge)) { g_bl[k].st = BRX_FREE; return; }
      double reach = (side > 0) ? gH[i] : gL[i];
      if((reach - px) * side <= 0) return;
      if((gC[i] - px) * side > buf)
      {
         g_bl[k].st = BRX_BROKEN; g_bl[k].dir = side; g_bl[k].event_bar = i; g_bl[k].extreme = reach;
         g_bl[k].score = BrxBreakScore(i, px, side);
         BrxEmit(i, live, SIG_BREAKOUT, side, g_bl[k].score, px - side * atr * MathMax(InpSLBufferATR, 0.5));
      }
      else if((gC[i] - px) * side < 0)
      {
         // wick through and close back inside = liquidity sweep, wait for structure shift
         g_bl[k].st = BRX_WAIT_MSS; g_bl[k].dir = -side; g_bl[k].event_bar = i; g_bl[k].extreme = reach;
         g_bl[k].fake = false;
         g_bl[k].score = BrxReversalScore(i, px, reach, -side);
      }
      return;
   }
   if(g_bl[k].st == BRX_BROKEN)
   {
      int d = g_bl[k].dir, age = i - g_bl[k].event_bar;
      g_bl[k].extreme = (d > 0) ? MathMax(g_bl[k].extreme, gH[i]) : MathMin(g_bl[k].extreme, gL[i]);
      if((gC[i] - px) * d < -buf)
      {
         if(age <= BarsFromM5(InpBrxFakeBars))
         {
            g_bl[k].st = BRX_WAIT_MSS; g_bl[k].fake = true; g_bl[k].dir = -d; g_bl[k].event_bar = i;
            g_bl[k].score = BrxReversalScore(i, px, g_bl[k].extreme, -d);
         }
         else g_bl[k].st = BRX_FREE;
         return;
      }
      if(age > BarsFromM5(InpBrxRetestBars)) { g_bl[k].st = BRX_FREE; return; }
      double back = (d > 0) ? gL[i] : gH[i];
      bool touched = (back - px) * d <= atr * 0.15;
      bool held = (gC[i] - px) * d > 0 && (gC[i] - gO[i]) * d > 0;
      if(age >= 1 && touched && held)
      {
         double rng = gH[i] - gL[i];
         double wick = (d > 0) ? MathMin(gO[i], gC[i]) - gL[i] : gH[i] - MathMax(gO[i], gC[i]);
         int s = (int)(g_bl[k].score * 0.6) + 10;                      // breakout quality + successful hold
         if(rng > 0 && wick / rng >= InpMinRejectionWickRatio) s += 15;
         if(g_trend == d) s += 10;
         if(g_htf != -d) s += 10;
         double anchor = (d > 0) ? MathMin(back, px) : MathMax(back, px);
         BrxEmit(i, live, SIG_RETEST, d, (int)MathMin(100, s), anchor - d * atr * InpSLBufferATR);
         g_bl[k].st = BRX_FREE;
      }
      return;
   }
   if(g_bl[k].st == BRX_WAIT_MSS)
   {
      int d = g_bl[k].dir;
      double ext = g_bl[k].extreme;
      double against = (d > 0) ? gL[i] : gH[i];
      // a new extreme beyond the sweep cancels the reversal idea
      if(i > g_bl[k].event_bar && (against - ext) * d < -buf) { g_bl[k].st = BRX_FREE; return; }
      if(i - g_bl[k].event_bar > BarsFromM5(InpBrxMssBars)) { g_bl[k].st = BRX_FREE; return; }
      ext = (d > 0) ? MathMin(ext, against) : MathMax(ext, against);
      g_bl[k].extreme = ext;
      if(g_int_mss == d && g_int_mss_bar == i && (gC[i] - px) * d > 0)
      {
         int s = g_bl[k].score + (g_bl[k].fake ? 10 : 0) + (g_bl[k].src != BRX_SWING ? 5 : 0);
         BrxEmit(i, live, SIG_REVERSAL, d, (int)MathMin(100, s), ext - d * atr * InpSLBufferATR);
         g_bl[k].st = BRX_FREE;
      }
   }
}
void BrxProcess(const int i, const bool live)
{
   if(!InpBrxEnable || i < 120) return;
   BrxTrack(i, live);
   BrxCollectLevels(i);
   for(int k = 0; k < BRX_MAXL; k++)
      if(g_bl[k].st != BRX_FREE) BrxStep(i, live, k);
   g_bx_squeeze = BrxSqueeze(i + 1);
}
//BRX-CORE-END
//================ REACTION, SCENARIO & CHECKLIST ================
string React(const Zone &z, const MqlRates &a[], int na, const MqlRates &b[], int nb, double px, double atr, int &dir, int &rank)
{
   double buf = 0.10*atr;
   dir = 0; rank = 0;
   for(int j = na-1; j >= MathMax(1, na-8); j--)
   {
      bool strong = MathAbs(a[j].close - a[j].open) >= 0.5*(a[j].high - a[j].low);
      int d = 0;
      if(strong && a[j].close > z.top + buf && a[j-1].close <= z.top) d = 1;
      if(strong && a[j].close < z.bot - buf && a[j-1].close >= z.bot) d = -1;
      if(d == 0) continue;
      double last = a[na-1].close;
      if((d > 0 && last < z.top) || (d < 0 && last > z.bot)) { dir = -d; rank = 6; return "FAKE BREAK"; }
      bool back = false;
      for(int k = j+1; k < na; k++)
         if((d > 0 && a[k].low <= z.top) || (d < 0 && a[k].high >= z.bot)) back = true;
      dir = d;
      if(back) { rank = 5; return "RETEST HELD"; }
      rank = 4;
      return "BREAKOUT";
   }
   MqlRates c = b[nb-1], p = b[nb-2];
   double rg = c.high - c.low;
   if(p.close < z.bot && c.high > z.top && c.close < z.top) { dir = -1; rank = 5; return "SWEEP"; }
   if(p.close > z.top && c.low < z.bot  && c.close > z.bot) { dir = 1;  rank = 5; return "SWEEP"; }
   if(rg > 0 && c.high >= z.bot && c.close < z.bot && c.high - MathMax(c.open, c.close) >= 0.4*rg) { dir = -1; rank = 4; return "REJECTION"; }
   if(rg > 0 && c.low <= z.top  && c.close > z.top && MathMin(c.open, c.close) - c.low >= 0.4*rg)  { dir = 1;  rank = 4; return "REJECTION"; }
   if(px >= z.bot && px <= z.top)
   {
      double vol = 0;
      for(int i = MathMax(0, nb-21); i < nb-1; i++) vol += (double)b[i].tick_volume;
      rank = 3;
      if(c.tick_volume > 1.8*vol/20.0 && MathAbs(c.close - c.open) < 0.35*rg) return "ABSORPTION?";
      return "INSIDE";
   }
   double dist = (px < z.bot) ? z.bot - px : px - z.top;
   bool toward = (px < z.bot) ? c.close > b[nb-4].close : c.close < b[nb-4].close;
   if(dist <= atr && toward) { rank = 2; return "APPROACHING"; }
   return "MID RANGE";
}
int MSS(const MqlRates &b[], int n)
{
   for(int j = n-1; j >= n-6; j--)
   {
      double h = 0, l = 0;
      for(int i = j-1-InpInternalSwing; i >= InpInternalSwing && (h == 0 || l == 0); i--)
      {
         if(h == 0 && i >= InpInternalSwing && i < j - InpInternalSwing)
         {
            bool okH = true;
            for(int k = 1; k <= InpInternalSwing && okH; k++)
               if(b[i].high <= b[i-k].high || b[i].high < b[i+k].high) okH = false;
            if(okH) h = b[i].high;
         }
         if(l == 0 && i >= InpInternalSwing && i < j - InpInternalSwing)
         {
            bool okL = true;
            for(int k = 1; k <= InpInternalSwing && okL; k++)
               if(b[i].low >= b[i-k].low || b[i].low > b[i+k].low) okL = false;
            if(okL) l = b[i].low;
         }
      }
      if(h > 0 && b[j-1].close <= h && b[j].close > h && b[n-1].close > h) return 1;
      if(l > 0 && b[j-1].close >= l && b[j].close < l && b[n-1].close < l) return -1;
   }
   return 0;
}
void RefreshLiveRates()
{
   datetime tm15 = iTime(_Symbol, PERIOD_M15, 0);
   if(tm15 != g_live_m15_t || g_live_m15_n < 10)
   {
      ArraySetAsSeries(g_live_m15, false);
      int n = CopyRates(_Symbol, PERIOD_M15, 1, 20, g_live_m15);
      if(n > 0) { g_live_m15_n = n; g_live_m15_t = tm15; }
   }
   datetime tm5 = iTime(_Symbol, PERIOD_M5, 0);
   if(tm5 != g_live_m5_t || g_live_m5_n < 30)
   {
      ArraySetAsSeries(g_live_m5, false);
      int n = CopyRates(_Symbol, PERIOD_M5, 1, 100, g_live_m5);
      if(n > 0) { g_live_m5_n = n; g_live_m5_t = tm5; }
   }
}
string Scenario(int bias, double last)
{
   if(curSess == 0) return "Asia: range building, watch limits";
   if(curSess == 3) return "Off hours: no scenario";
   double h = (curSess == 1) ? sAsiaH : prevH, l = (curSess == 1) ? sAsiaL : prevL;
   if(h == 0) return "No session range yet";
   if(g_live_m15_n < 12) return "Loading";
   int start = g_live_m15_n - 12;
   double hi = g_live_m15[start].high, lo = g_live_m15[start].low;
   for(int i = start + 1; i < g_live_m15_n; i++)
   { hi = MathMax(hi, g_live_m15[i].high); lo = MathMin(lo, g_live_m15[i].low); }
   if(last > h) return "Above range: wait retest of " + DoubleToString(h, _Digits);
   if(last < l) return "Below range: wait retest of " + DoubleToString(l, _Digits);
   if(hi > h && lo < l) return "Both sides swept: wait";
   if(hi > h) return "High swept: watch move to " + DoubleToString(l, _Digits);
   if(lo < l) return "Low swept: watch move to " + DoubleToString(h, _Digits);
   return (bias > 0) ? "In range: wait low sweep / break up" :
          (bias < 0) ? "In range: wait high sweep / break down" : "In range: no bias, wait";
}
bool HasNearbyZone(const bool bull, const double px, const double max_dist)
{
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z.dead || z.bull != bull) continue;
      double d = MathMax(0.0, MathMax(z.bot - px, px - z.top));
      if(d <= max_dist) return true;
   }
   return false;
}
bool IsSRFlipLevel(const Zone &z, const double px)
{
   if(z.tag == "Flip") return true;
   string e = StringSubstr(z.tag, StringLen(z.tag) - 1);
   if(e == "L" && z.bot > px) return true;
   if(e == "H" && z.top < px) return true;
   return false;
}
//================ HIGH-PROBABILITY ZONE ANALYZER ================
void EvalHighProbCandidate(const Zone &cand, const int mtf_idx, const double px, const int bias, const int mss,
                           const MqlRates &m15[], int na, const MqlRates &m5[], int nb,
                           const double m15_atr, const double chart_atr, SHighProbZone &out)
{
   out.valid = false;
   if(cand.top <= cand.bot) return;

   int rdir = 0, rrank = 0;
   string rtxt = React(cand, m15, na, m5, nb, px, m15_atr, rdir, rrank);

   int role = 0;
   if(px < cand.bot)
   {
      if(cand.dir > 0) return;
      role = -1;
   }
   else if(px > cand.top)
   {
      if(cand.dir < 0) return;
      role = 1;
   }
   else
   {
      if(cand.dir != 0) role = cand.dir;
      else if(rdir != 0) role = rdir;
      else if(bias != 0) role = bias;
      else role = ((px - cand.bot) < (cand.top - px)) ? 1 : -1;
   }

   double dist = MathMax(0.0, MathMax(cand.bot - px, px - cand.top));
   double hp = (double)cand.score;
   string rsn = (mtf_idx >= 0) ? "MTF" : "CHT";

   if(rtxt == "FAKE BREAK")       { hp += 16.0; rsn += "+FAKE"; }
   else if(rtxt == "RETEST HELD") { hp += 15.0; rsn += "+RETEST"; }
   else if(rtxt == "SWEEP")       { hp += 14.0; rsn += "+SWP"; }
   else if(rtxt == "REJECTION")   { hp += 11.0; rsn += "+REJ"; }
   else if(rtxt == "BREAKOUT")    { hp += 10.0; rsn += "+BRK"; }
   else if(rtxt == "ABSORPTION?") { hp += 8.0;  rsn += "+ABS"; }
   else if(rtxt == "INSIDE")      { hp += 6.0;  rsn += "+IN"; }
   else if(rtxt == "APPROACHING") { hp += 4.0; }

   bool has_ob = false;
   bool has_brk = false;
   int best_cht = 0;
   double tol = MathMax(m15_atr, chart_atr) * 0.25;
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *cz = m_zones.At(k);
      if(cz.dead) continue;
      if(cz.bot <= cand.top + tol && cz.top >= cand.bot - tol)
      {
         if(cz.type == "BREAKER") has_brk = true;
         if(cz.bull == (role > 0) || cz.type == "BREAKER")
         {
            has_ob = true;
            if(cz.score > best_cht) best_cht = cz.score;
         }
      }
   }
   if(has_ob)
   {
      hp += (best_cht >= InpMinGoldenScore) ? 15.0 : 11.0;
      rsn += has_brk ? "+BRKR" : "+OB/FVG";
   }

   bool is_flip = IsSRFlipLevel(cand, px) || has_brk;
   if(is_flip) { hp += 10.0; rsn += "+FLIP"; }

   if(bias == role)        { hp += 8.0; rsn += "+BIAS"; }
   else if(bias == -role)  { hp -= 6.0; }
   if(g_ema_align == role) { hp += 6.0; rsn += "+EMA"; }
   if(g_htf == role)       { hp += 5.0; }
   if(mss == role)         { hp += 8.0; rsn += "+MSS"; }

   double inval = (role > 0) ? cand.bot : cand.top;
   double edge  = (role > 0) ? cand.top : cand.bot;
   double risk  = MathMax(m15_atr * 0.5, (cand.top - cand.bot) + InpSLBufferATR * m15_atr);
   double best_target_dist = DBL_MAX;
   for(int j = 0; j < ArraySize(zones); j++)
   {
      if(zones[j].score < InpMapMinScore) continue;
      if(zones[j].dir != 0 && (role > 0 ? zones[j].dir > 0 : zones[j].dir < 0)) continue;
      if(role > 0 && zones[j].bot > cand.top)
         best_target_dist = MathMin(best_target_dist, zones[j].bot - edge);
      else if(role < 0 && zones[j].top < cand.bot)
         best_target_dist = MathMin(best_target_dist, edge - zones[j].top);
   }
   double room_r = (best_target_dist == DBL_MAX || risk <= 0) ? -1.0 : (best_target_dist / risk);
   if(room_r >= InpMinRR1)           { hp += 8.0; rsn += "+ROOM"; }
   else if(room_r >= 0 && room_r < 1.2) { hp -= 10.0; }

   double dist_atr = dist / MathMax(_Point * 10.0, m15_atr);
   hp -= MathMin(22.0, dist_atr * 2.0);

   bool brk_pressure = (bias == -role && g_ema_align == -role && gN > 0 && gADX[gN - 1] >= 22.0 && dist_atr <= 1.5);
   bool is_brkout = (rtxt == "BREAKOUT" || rtxt == "RETEST HELD" || rtxt == "FAKE BREAK" || is_flip || brk_pressure);
   string mode = "";
   if(rtxt == "BREAKOUT")                                 mode = "BREAKOUT";
   else if(rtxt == "RETEST HELD" || is_flip)              mode = "BRK-RETEST";
   else if(brk_pressure)                                  mode = "BRKOUT WATCH";
   else                                                   mode = (role > 0) ? "SUP BOUNCE" : "RES BOUNCE";

   out.valid        = true;
   out.mtf_idx      = mtf_idx;
   out.bot          = cand.bot;
   out.top          = cand.top;
   out.tf           = cand.tf;
   out.tag          = cand.tag;
   out.role         = role;
   out.is_flip      = is_flip;
   out.is_breakout  = is_brkout;
   out.has_chart_ob = has_ob;
   out.chart_score  = best_cht;
   out.hp_score     = (int)MathMax(0, MathMin(100, MathRound(hp)));
   out.dist         = dist;
   out.room_r       = room_r;
   out.inval_px     = inval;
   out.react_txt    = rtxt;
   out.play_mode    = mode;
   out.reasons      = rsn;
}
void AnalyzeHighProbZones(const double px, const int bias, const int mss,
                          const MqlRates &m15[], int na, const MqlRates &m5[], int nb,
                          const double m15_atr, const double chart_atr,
                          SHighProbZone &top1, SHighProbZone &top2)
{
   top1.valid = false; top1.hp_score = -1;
   top2.valid = false; top2.hp_score = -1;

   SHighProbZone list[];
   int cnt = 0;

   for(int i = 0; i < ArraySize(zones); i++)
   {
      if(zones[i].score < InpMapMinScore) continue;
      SHighProbZone hpz;
      EvalHighProbCandidate(zones[i], i, px, bias, mss, m15, na, m5, nb, m15_atr, chart_atr, hpz);
      if(!hpz.valid) continue;
      ArrayResize(list, cnt + 1, 32);
      list[cnt++] = hpz;
   }

   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *cz = m_zones.At(k);
      if(cz.dead || cz.score < InpMinTradeScore) continue;
      bool ov = false;
      for(int j = 0; j < ArraySize(zones); j++)
      {
         if(cz.bot <= zones[j].top && cz.top >= zones[j].bot) { ov = true; break; }
      }
      if(ov) continue;
      Zone tmp;
      tmp.bot = cz.bot; tmp.top = cz.top;
      tmp.score = (int)MathRound(cz.score * 0.85);
      tmp.tf = 7; tmp.dir = cz.bull ? 1 : -1; tmp.tag = cz.type;
      SHighProbZone hpz;
      EvalHighProbCandidate(tmp, -1, px, bias, mss, m15, na, m5, nb, m15_atr, chart_atr, hpz);
      if(!hpz.valid) continue;
      ArrayResize(list, cnt + 1, 32);
      list[cnt++] = hpz;
   }

   if(cnt == 0) return;

   for(int i = 0; i < cnt; i++)
      if(!top1.valid || list[i].hp_score > top1.hp_score ||
         (list[i].hp_score == top1.hp_score && list[i].dist < top1.dist))
         top1 = list[i];

   for(int i = 0; i < cnt; i++)
   {
      if(list[i].bot <= top1.top && list[i].top >= top1.bot) continue;
      if(!top2.valid || list[i].hp_score > top2.hp_score ||
         (list[i].hp_score == top2.hp_score && list[i].dist < top2.dist))
         top2 = list[i];
   }
}
//================ HIGH-CONFIDENCE CONFIRMATION ENGINE (HCCE v17) ================
// Weighted 10-check confluence for the currently implied direction. Rule scores, NOT probabilities.
void EvaluateConfirmation(const int i, const double px, const int bias, const int want, const bool blocked)
{
   g_conf.active = false; g_conf.dir = 0; g_conf.checks = 0; g_conf.score = 0; g_conf.grade = "-";
   for(int k = 0; k < 10; k++) g_conf.c[k] = false;
   if(i < 60 || want == 0 || px <= 0) return;
   int dir = want;
   double atr = AtrAt(i);
   g_conf.c[0] = (bias == dir);                                     // 1 MTF bias
   g_conf.c[1] = (g_htf == dir);                                    // 2 HTF trend
   g_conf.c[2] = (g_trend == dir) ||                                // 3 structure (external or internal MSS)
                 (g_int_mss == dir && g_int_mss_bar >= 0 && i - g_int_mss_bar <= BarsFromM5(30));
   bool zq = false;
   for(int k = 0; k < m_zones.Total() && !zq; k++)
   {
      CZone *z = m_zones.At(k);
      if(z.dead || z.bull != (dir > 0) || z.score < InpMinTradeScore) continue;
      if(MathMax(0.0, MathMax(z.bot - px, px - z.top)) <= atr * InpMaxZoneDistATR) zq = true;
   }
   for(int k = 0; k < ArraySize(zones) && !zq; k++)
   {
      if(zones[k].score < InpMapMinScore) continue;
      if(zones[k].dir != 0 && (zones[k].dir > 0) != (dir > 0)) continue;
      if(MathMax(0.0, MathMax(zones[k].bot - px, px - zones[k].top)) <= atr * InpMaxZoneDistATR) zq = true;
   }
   g_conf.c[3] = zq;                                                // 4 quality zone in reach
   if(g_rng_hi > g_rng_lo)
   {
      double eq = (g_rng_hi + g_rng_lo) * 0.5;
      g_conf.c[4] = (dir > 0) ? (px <= eq) : (px >= eq);            // 5 discount / premium side
   }
   bool swp = false;
   int lb = BarsFromM5(30);
   for(int k = 0; k < m_liq.Total() && !swp; k++)
   {
      CLiq *q = m_liq.At(k);
      if(!q.swept || i - q.swept_bar > lb) continue;
      if((dir > 0 && !q.is_high) || (dir < 0 && q.is_high)) swp = true;
   }
   g_conf.c[5] = (swp || g_judas == dir);                           // 6 liquidity engineering taken
   g_conf.c[6] = SweepDeltaFlip(i, dir) ||                          // 7 order flow confirmation
                 (g_clx_dir == dir && g_clx_bar >= 0 && i - g_clx_bar <= BarsFromM5(15)) ||
                 (g_imb_dir == dir && g_imb_bars >= InpStackImbBars);
   g_conf.c[7] = (g_div == dir && g_div_bar >= 0 && i - g_div_bar <= BarsFromM5(InpDivValidBars)); // 8 CVD divergence
   double risk0 = MathMax(atr * InpMinRiskATR, atr * 0.9);
   g_conf.c[8] = (Room(dir > 0, px, risk0, true) >= InpMinRR1);     // 9 room to targets
   g_conf.c[9] = (!blocked && gADX[i] >= InpADXChopLevel);          // 10 timing / filters
   int w[10];
   w[0] = 12; w[1] = 10; w[2] = 14; w[3] = 14; w[4] = 10;
   w[5] = 12; w[6] = 14; w[7] = 10; w[8] = 8;  w[9] = 6;
   int passed = 0, wsum = 0;
   for(int k = 0; k < 10; k++)
      if(g_conf.c[k]) { passed++; wsum += w[k]; }
   g_conf.active = true; g_conf.dir = dir; g_conf.checks = passed;
   g_conf.score = (int)MathMin(100, MathRound((double)wsum / 110.0 * 100.0));
   g_conf.grade = (passed >= 9) ? "A+" : (passed >= 8) ? "A" : (passed >= 6) ? "B" : (passed >= 4) ? "C" : "D";
   if(g_conf.checks >= 8 && !g_tester)
   {
      string key = StringFormat("%d_%I64d", g_conf.dir, (long)gT[i]);
      if(key != g_last_conf_key)
      {
         g_last_conf_key = key;
         if(InpAlertScenario)
            Alert(StringFormat("[QSMC] %s HCCE %s %s %d/10", _Symbol,
                               g_conf.dir > 0 ? "BUY" : "SELL", g_conf.grade, g_conf.checks));
      }
   }
}
//================ GRAPHICS (FLICKER-FREE) ================
void Say(const string text, const color col)
{
   string n = PNL + "L" + IntegerToString(g_row);
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_XDISTANCE, InpPanelX + 8);
      ObjectSetString(0, n, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, InpPanelY + 6 + g_row * 15);
   ObjectSetInteger(0, n, OBJPROP_COLOR, col);
   ObjectSetString(0, n, OBJPROP_TEXT, text);
   g_report += text + "\n";
   g_row++;
}
void Box(const Zone &z, const string name, const color col, const double px)
{
   string n = DYN + "M" + IntegerToString(g_mbox_idx);
   string tn = n + "T";
   datetime t1 = TimeCurrent() - PeriodSeconds() * 60, t2 = TimeCurrent() + PeriodSeconds() * 12;
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_RECTANGLE, 0, t1, z.top, t2, z.bot);
      ObjectSetInteger(0, n, OBJPROP_FILL, true);
      ObjectSetInteger(0, n, OBJPROP_BACK, true);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, n, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, n, OBJPROP_PRICE, 0, z.top);
   ObjectSetInteger(0, n, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, n, OBJPROP_PRICE, 1, z.bot);
   ObjectSetInteger(0, n, OBJPROP_COLOR, col);
   if(ObjectFind(0, tn) < 0)
   {
      ObjectCreate(0, tn, OBJ_TEXT, 0, t2, z.top);
      ObjectSetInteger(0, tn, OBJPROP_COLOR, clrWhite);
      ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, tn, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, tn, OBJPROP_TIME, 0, t2);
   ObjectSetDouble(0, tn, OBJPROP_PRICE, 0, z.top);
   string dtag = z.dir > 0 ? "+" : (z.dir < 0 ? "-" : (IsSRFlipLevel(z, px) ? "S/R" : ""));
   ObjectSetString(0, tn, OBJPROP_TEXT, StringFormat("%s %s %s%s [%d]", name, TFN[z.tf], z.tag, dtag, z.score));
   g_mbox_idx++;
}
string PlanLine(const SPlan &p)
{
   string side = p.buy ? "BUY" : "SELL";
   if(!p.valid) return side + ": no zone in range";
   return StringFormat("%s %.2f SL %.2f TP %.2f R%d %s",
                       side, p.entry, p.sl, p.tp1, p.ready, p.note);
}
void Level(const string key, const double price, const color col, const string txt)
{
   string n = DYN + key;
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_HLINE, 0, 0, price);
      ObjectSetInteger(0, n, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
   }
   ObjectSetDouble(0, n, OBJPROP_PRICE, 0, price);   // always re-position (SL moves to BE after TP1)
   ObjectSetInteger(0, n, OBJPROP_COLOR, col);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
}
void DrawZones()
{
   ObjectsDeleteAll(0, DYN + "Z");
   ObjectsDeleteAll(0, DYN + "LV");
   if(g_set.active)
   {
      Level("LV_E", g_set.entry, clrYellow, g_set.state == ST_WAIT_FVG ? "FVG RETEST" : "ENTRY");
      if(g_set.state == ST_CONFIRMED)
      {
         Level("LV_SL", g_set.sl, clrRed, "SL");
         Level("LV_T1", g_set.tp1, clrLime, "TP1");
         Level("LV_T2", g_set.tp2, clrLime, "TP2");
      }
      else if(g_set.is_mss_mode && (g_set.state == ST_WAIT_MSS || g_set.state == ST_WAIT_FVG))
      {
         Level("LV_SW", g_set.sweep_ext, clrOrange, "SWEEP INV");
      }
   }
   if(InpZoneView == VIEW_MTF || gN < 1) return;
   datetime right = gT[gN - 1] + PeriodSeconds() * 4;
   bool drawn[];
   ArrayResize(drawn, m_zones.Total());
   ArrayInitialize(drawn, false);
   int shown[2] = {0, 0};
   for(int pass = 0; pass < m_zones.Total(); pass++)
   {
      int best = -1;
      double br = -1e9;
      for(int k = 0; k < m_zones.Total(); k++)
      {
         CZone *q = m_zones.At(k);
         double r = q.score - 2.2 * MathAbs(gC[gN - 1] - (q.top + q.bot) * 0.5) / AtrAt(gN - 1);
         if(!drawn[k] && r > br) { br = r; best = k; }
      }
      if(best < 0) break;
      drawn[best] = true;
      CZone *z = m_zones.At(best);
      int s = z.bull ? 0 : 1;
      if(shown[s] >= 3) continue;
      shown[s]++;
      color c = z.score >= InpMinGoldenScore ? clrGoldenrod : (z.bull ? clrSeaGreen : clrFireBrick);
      if(z.type == "BREAKER") c = z.bull ? clrDarkTurquoise : clrDeepPink;
      string n = DYN + "Z_" + z.id;
      ObjectCreate(0, n, OBJ_RECTANGLE, 0, gT[z.bar], z.top, right, z.bot);
      ObjectSetInteger(0, n, OBJPROP_COLOR, c);
      ObjectSetInteger(0, n, OBJPROP_FILL, false);
      ObjectSetInteger(0, n, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      string t = DYN + "ZT_" + z.id;
      ObjectCreate(0, t, OBJ_TEXT, 0, gT[z.bar], z.top);
      ObjectSetString(0, t, OBJPROP_TEXT, StringFormat("%s %s %d %s", z.bull ? "BULL" : "BEAR", z.type, z.score, z.tags));
      ObjectSetInteger(0, t, OBJPROP_COLOR, c);
      ObjectSetInteger(0, t, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, t, OBJPROP_SELECTABLE, false);
   }
}
string AuditLine(const string name, const int n, const int w, const double nr, const double gr)
{
   if(n == 0) return name + ":0";
   return StringFormat("%s:%d W%.0f%% N%+.2fR(G%+.2f)", name, n, 100.0 * w / n, nr / n, gr / n);
}
string CompactAudit(const string name, const int n, const int w, const double nr)
{
   if(n == 0) return name + ":0";
   return StringFormat("%s:%d(%.0f%%/%+.2fR)", name, n, 100.0 * w / n, nr / n);
}
string SetupStateStr(const ENUM_STATE st)
{
   if(st == ST_CONFIRMED) return "CONFIRMED";
   if(st == ST_WAIT_MSS)  return "WAIT M5 MSS";
   if(st == ST_WAIT_FVG)  return "WAIT FVG RETEST";
   if(st == ST_RETEST)    return "RETESTING";
   return "READY";
}
void CleanupPanelSurplus()
{
   for(int r = g_row; r < g_prev_rows; r++)
      ObjectDelete(0, PNL + "L" + IntegerToString(r));
   g_prev_rows = g_row;
   for(int m = g_mbox_idx; m < g_prev_mboxes; m++)
   {
      string base = DYN + "M" + IntegerToString(m);
      ObjectDelete(0, base);
      ObjectDelete(0, base + "T");
   }
   g_prev_mboxes = g_mbox_idx;
}
string g_bx_last = "-";
color  g_bx_last_col = clrSilver;
string BrxName(const int type) { return type == SIG_BREAKOUT ? "BREAKOUT" : (type == SIG_RETEST ? "RETEST" : "REVERSAL"); }
void BrxOnSignal(const int i, const bool live, const int type, const int dir, const int score,
                 const double entry, const double sl, const double tp)
{
   string conf = score >= InpBrxHighScore ? "HIGH" : "MED";
   g_bx_last = StringFormat("%s %s %d %s @%.2f SL %.2f TP %.2f (%s)", dir > 0 ? "BUY" : "SELL", BrxName(type),
                            score, conf, entry, sl, tp, TimeToString(gT[i], TIME_DATE | TIME_MINUTES));
   g_bx_last_col = dir > 0 ? clrLime : clrTomato;
   if(InpBrxDrawSignals)
   {
      string base = DYN + "BX_" + IntegerToString((long)gT[i]) + "_" + IntegerToString(type) + (dir > 0 ? "B" : "S");
      double y = dir > 0 ? gL[i] - AtrAt(i) * 0.4 : gH[i] + AtrAt(i) * 0.4;
      ObjectCreate(0, base, OBJ_TEXT, 0, gT[i], y);
      ObjectSetString(0, base, OBJPROP_TEXT, StringFormat("%s%s %d", type == SIG_BREAKOUT ? "BRK" : (type == SIG_RETEST ? "RT" : "REV"),
                                                          dir > 0 ? "+" : "-", score));
      ObjectSetInteger(0, base, OBJPROP_COLOR, score >= InpBrxHighScore ? clrGold : g_bx_last_col);
      ObjectSetInteger(0, base, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, base, OBJPROP_ANCHOR, dir > 0 ? ANCHOR_UPPER : ANCHOR_LOWER);
      ObjectSetInteger(0, base, OBJPROP_SELECTABLE, false);
   }
   if(live && InpBrxAlerts) Alert("[QSMC] ", _Symbol, " ", g_bx_last);
}
void BrxPanel(const double px)
{
   if(!InpBrxEnable) return;
   Say("--- SMART BREAKOUT / REVERSAL (rule scores) ---", clrGold);
   double up = 0, dn = 0;
   int pend_brk = 0, pend_rev = 0;
   for(int k = 0; k < BRX_MAXL; k++)
   {
      if(g_bl[k].st == BRX_BROKEN) pend_brk++;
      if(g_bl[k].st == BRX_WAIT_MSS) pend_rev++;
      if(g_bl[k].st != BRX_ARMED) continue;
      double p = g_bl[k].price;
      if(g_bl[k].is_high && p > px && (up == 0 || p < up)) up = p;
      if(!g_bl[k].is_high && p < px && (dn == 0 || p > dn)) dn = p;
   }
   Say(StringFormat("Break levels: up %.2f | down %.2f | %s", up, dn, g_bx_squeeze ? "SQUEEZE" : "normal range"),
       g_bx_squeeze ? clrYellow : clrSilver);
   Say(StringFormat("Waiting: retest %d | reversal MSS %d", pend_brk, pend_rev), clrSilver);
   Say("Last: " + g_bx_last, g_bx_last_col);
   if(InpShowDetails)
   {
      Say(CompactAudit("BRK", g_bx_n[0], g_bx_w[0], g_bx_r[0]) + " " + CompactAudit("RT", g_bx_n[1], g_bx_w[1], g_bx_r[1]) + " " +
          CompactAudit("REV", g_bx_n[2], g_bx_w[2], g_bx_r[2]), clrAqua);
      Say(CompactAudit("HIGH only", g_bx_hn, g_bx_hw, g_bx_hr) + "  (In-Sample, net)", clrAqua);
   }
}
//================ UNIFIED PANEL ================
void Render()
{
   g_row = 0; g_mbox_idx = 0; g_report = "";
   string bg = PNL + "BG";
   if(ObjectFind(0, bg) < 0)
   {
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpPanelX);
      ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, InpPanelY);
      ObjectSetInteger(0, bg, OBJPROP_XSIZE, 640);
      ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'12,14,22');
      ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
   }
   else ObjectSetInteger(0, bg, OBJPROP_XSIZE, 640);

   string emode = (InpEntryMode == MODE_HYBRID) ? "HYBRID" : (InpEntryMode == MODE_MSS_FVG ? "MSS+FVG" : "REJ");
   Say("QSMC GOLD UNIFIED v17.00 [ADV-OF] - ANALYSIS ONLY", clrGold);
   double px = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   RefreshLiveRates();
   int na = g_live_m15_n, nb = g_live_m5_n;
   if(!g_map_ready || na < 10 || nb < 30 || gN < 1)
   {
      Say("Loading MTF history...", clrOrange);
      ObjectSetInteger(0, bg, OBJPROP_YSIZE, g_row * 15 + 12);
      CleanupPanelSurplus();
      return;
   }

   double m15_atr = (atrTF[6] > 0) ? atrTF[6] : AtrAt(gN - 1);
   double chart_atr = AtrAt(gN - 1);
   int sum = 3*trend[2] + 3*trend[3] + 2*trend[4];
   int bias = (sum >= 3) ? 1 : (sum <= -3) ? -1 : 0;
   int mss = MSS(g_live_m5, nb);

   AnalyzeHighProbZones(px, bias, mss, g_live_m15, na, g_live_m5, nb, m15_atr, chart_atr, g_hp1, g_hp2);

   int n = ArraySize(zones), res = -1, sup = -1, ins = -1, k = 0;
   bool draw = (InpZoneView != VIEW_CHART);
   bool hp1_drawn = false, hp2_drawn = false;

   for(int i = 0; i < n; i++)
   {
      bool is1 = (g_hp1.valid && g_hp1.mtf_idx == i);
      bool is2 = (g_hp2.valid && g_hp2.mtf_idx == i);
      string pfx = is1 ? "#1 " : (is2 ? "#2 " : "");
      if(zones[i].bot > px && zones[i].dir <= 0)
      {
         if(res < 0) res = i;
         if(draw && (k < InpShowSide || is1 || is2))
         {
            k++;
            Box(zones[i], pfx + "R" + IntegerToString(k), (is1 || is2) ? C'135,40,40' : C'90,35,35', px);
            if(is1) hp1_drawn = true;
            if(is2) hp2_drawn = true;
         }
      }
      else if(zones[i].bot <= px && zones[i].top >= px)
      {
         ins = i;
         if(draw)
         {
            Box(zones[i], pfx + "IN", (is1 || is2) ? C'130,110,25' : C'100,85,20', px);
            if(is1) hp1_drawn = true;
            if(is2) hp2_drawn = true;
         }
      }
   }
   k = 0;
   for(int i = n - 1; i >= 0; i--)
   {
      bool is1 = (g_hp1.valid && g_hp1.mtf_idx == i);
      bool is2 = (g_hp2.valid && g_hp2.mtf_idx == i);
      string pfx = is1 ? "#1 " : (is2 ? "#2 " : "");
      if(zones[i].top < px && zones[i].dir >= 0)
      {
         if(sup < 0) sup = i;
         if(draw && (k < InpShowSide || is1 || is2))
         {
            k++;
            Box(zones[i], pfx + "S" + IntegerToString(k), (is1 || is2) ? C'30,110,70' : C'25,75,50', px);
            if(is1) hp1_drawn = true;
            if(is2) hp2_drawn = true;
         }
      }
   }
   if(draw && g_hp1.valid && !hp1_drawn)
   {
      Zone z1; z1.bot = g_hp1.bot; z1.top = g_hp1.top; z1.score = g_hp1.hp_score;
      z1.tf = g_hp1.tf; z1.dir = g_hp1.role; z1.tag = g_hp1.tag;
      Box(z1, "#1 HP", g_hp1.role > 0 ? C'30,110,70' : C'135,40,40', px);
   }
   if(draw && g_hp2.valid && !hp2_drawn)
   {
      Zone z2; z2.bot = g_hp2.bot; z2.top = g_hp2.top; z2.score = g_hp2.hp_score;
      z2.tf = g_hp2.tf; z2.dir = g_hp2.role; z2.tag = g_hp2.tag;
      Box(z2, "#2 HP", g_hp2.role > 0 ? C'30,110,70' : C'135,40,40', px);
   }

   int focus = -1, fdir = 0, frank = 0;
   string state = "MID RANGE";
   for(int i = 0; i < n; i++)
   {
      double dist = MathMax(0.0, MathMax(zones[i].bot - px, px - zones[i].top));
      if(dist > 1.5*m15_atr) continue;
      int d, rk;
      string s = React(zones[i], g_live_m15, na, g_live_m5, nb, px, m15_atr, d, rk);
      if(rk > 0 && (focus < 0 || rk > frank || (rk == frank && zones[i].score > zones[focus].score)))
      { frank = rk; fdir = d; focus = i; state = s; }
   }

   // ===== 1. SESSION DETAILS =====
   datetime srv_now = g_tester ? TimeCurrent() : TimeTradeServer();
   if(srv_now <= 0) srv_now = TimeCurrent();
   datetime gmt_now = srv_now - GmtOffsetAt(srv_now);
   MqlDateTime d_gmt;
   TimeToStruct(gmt_now, d_gmt);
   string sess = (curSess == 0) ? "ASIA" : (curSess == 1) ? "LONDON" : (curSess == 2) ? "NEW YORK" : "OFF HOURS";
   string sess_why = "";
   bool is_dead = Blocked(gN - 1, true, sess_why);
   bool in_kz   = Killzone(srv_now);
   string sess_stat = is_dead ? ("BLOCK:" + sess_why) : (in_kz ? "KILLZONE" : "ACTIVE");
   color  sess_col  = is_dead ? clrOrange : (in_kz ? clrLime : clrAqua);
   string loc = (ins >= 0) ? "Inside zone" : (res >= 0 && sup >= 0) ? "Between S1/R1" :
                (res >= 0) ? "Below R1" : (sup >= 0) ? "Above S1" : "No zones";
   Say(StringFormat("SESSION: %s [%s] | GMT %02d:%02d | MTF %s | %s",
                    sess, sess_stat, d_gmt.hour, d_gmt.min, Side(bias), loc), sess_col);

   double aH = (sAsiaH > 0) ? sAsiaH : g_asia_hi;
   double aL = (sAsiaL > 0) ? sAsiaL : g_asia_lo;
   string asia_str = (aH > 0 && aL > 0) ? StringFormat("%.2f-%.2f (%.1f)", aL, aH, aH - aL) : "-";
   string prev_str = (prevH > 0 && prevL > 0) ? StringFormat("%.2f-%.2f", prevL, prevH) : "-";
   string jds_str  = (g_judas != 0) ? Side(g_judas) : "-";
   Say(StringFormat("Asia:%s | Prev:%s | Judas:%s", asia_str, prev_str, jds_str), clrSilver);

   if(InpShowOFPanel && InpOFAdvanced)
   {
      int li = gN - 1;
      double dnow = (li >= 0) ? g_delta[li] : 0.0;
      double dpct = (li >= 0) ? g_drp[li] * 100.0 : 0.0;
      string carr = "|";
      string reg = CvdRegime(li, carr);
      color dc = (dnow > 0) ? clrLime : (dnow < 0) ? clrTomato : clrSilver;
      Say("--- ORDER FLOW (Tick-Vol Proxy) ---", clrGold);
      Say(StringFormat("Delta %+.0f (%+.1f%%) | Streak %+d | CVD %s %s",
                       dnow, dpct, g_dstreak, reg, carr), dc);
      string imb = (g_imb_dir != 0 && g_imb_bars >= InpStackImbBars)
                   ? StringFormat("%s x%d", g_imb_dir > 0 ? "BUY-IMB" : "SELL-IMB", g_imb_bars) : "-";
      string flp = SweepDeltaFlip(li, 1) ? "FLIP+ after sweep"
                 : SweepDeltaFlip(li, -1) ? "FLIP- after sweep" : "-";
      string clx = (g_clx_dir != 0 && li - g_clx_bar >= 0 && li - g_clx_bar <= BarsFromM5(15))
                   ? StringFormat("%s CLIMAX %db ago", g_clx_dir > 0 ? "BULL" : "BEAR", li - g_clx_bar) : "-";
      Say(StringFormat("Imbalance: %s | DeltaFlip: %s | Climax: %s", imb, flp, clx), clrAqua);
      string va_s = (g_vah > g_val && g_val > 0) ? StringFormat("%.2f - %.2f", g_val, g_vah) : "-";
      Say(StringFormat("Effort/Result: %s | ValueArea: %s | POC %.2f", g_er_txt, va_s, g_poc), clrSilver);
   }
   if(InpOFAdvanced && InpShowVALines && g_vah > g_val && g_val > 0)
   {
      Level("LV_VAH", g_vah, clrSlateGray, "VAH");
      Level("LV_VAL", g_val, clrSlateGray, "VAL");
   }

   Say(StringFormat("Struct %s | EMAs %s | Bias %+d ADX %.0f | POC %.2f",
                    Side(g_trend), Side(g_ema_align), g_bias, gADX[gN-1], g_poc), clrSilver);
   if(res >= 0)
      Say(StringFormat("R1 %.2f dist %.2f [%d] %s %s%s", zones[res].bot, zones[res].bot - px,
                       zones[res].score, TFN[zones[res].tf], zones[res].tag,
                       IsSRFlipLevel(zones[res], px) ? "(S->R)" : ""), clrTomato);
   if(sup >= 0)
      Say(StringFormat("S1 %.2f dist %.2f [%d] %s %s%s", zones[sup].top, px - zones[sup].top,
                       zones[sup].score, TFN[zones[sup].tf], zones[sup].tag,
                       IsSRFlipLevel(zones[sup], px) ? "(R->S)" : ""), clrLime);

   double lu = 0, ld = 0;
   for(int i = 0; i < m_liq.Total(); i++)
   {
      CLiq *q = m_liq.At(i);
      if(q.swept) continue;
      if(q.is_high && q.price > px && (lu == 0 || q.price < lu)) lu = q.price;
      if(!q.is_high && q.price < px && (ld == 0 || q.price > ld)) ld = q.price;
   }
   string eqs = EqLevels(px);
   Say(StringFormat("LIQ above %.2f | below %.2f%s", lu, ld, eqs == "" ? "" : " | " + eqs), clrSilver);

   // ===== 2. TOP 2 HIGH-PROBABILITY ZONES =====
   Say("--- TOP 2 HIGH-PROBABILITY ZONES (SUP / RES / BRKOUT) ---", clrGold);
   SHighProbZone hps[2];
   hps[0] = g_hp1;
   hps[1] = g_hp2;
   bool any_hp = false;
   for(int idx = 0; idx < 2; idx++)
   {
      if(!hps[idx].valid) continue;
      any_hp = true;
      color hcol = (hps[idx].play_mode == "BREAKOUT" || hps[idx].play_mode == "BRKOUT WATCH")
                   ? clrGold
                   : (hps[idx].role > 0 ? clrLime : clrTomato);
      string dir_lbl = (hps[idx].role > 0) ? "SUP" : "RES";
      Say(StringFormat("#%d [HP:%d%%] %-12s | %.2f-%.2f (d:%.2f) | %s %s (%s)",
                       idx + 1, hps[idx].hp_score, hps[idx].play_mode,
                       hps[idx].bot, hps[idx].top, hps[idx].dist,
                       TFN[hps[idx].tf], hps[idx].tag, dir_lbl), hcol);
      string rm_s = (hps[idx].room_r >= 0) ? StringFormat("%.1fR", hps[idx].room_r) : "Open";
      string brk_dir = (hps[idx].role > 0) ? "<" : ">";
      Say(StringFormat("   React:%s | Room:%s | Brkout:M15%s%.2f | %s",
                       hps[idx].react_txt, rm_s, brk_dir, hps[idx].inval_px, hps[idx].reasons), clrSilver);
   }
   if(!any_hp) Say("No high-probability zones in current range", clrSilver);

   if(InpShowDetails)
   {
      Say("--- TF | Trend | Nearest level ---", clrGray);
      for(int t = 0; t < NTF-1; t++)
      {
         int best = -1;
         double bd = DBL_MAX;
         for(int i = 0; i < ArraySize(raw); i++)
         {
            if(raw[i].tf != t) continue;
            double d = MathAbs((raw[i].top + raw[i].bot)/2 - px);
            if(d < bd) { bd = d; best = i; }
         }
         string lv = "-";
         if(best >= 0)
            lv = StringFormat("%s %.2f %s", raw[best].bot > px ? "Res" : raw[best].top < px ? "Sup" : "In",
                              (raw[best].top + raw[best].bot)/2, raw[best].tag);
         Say(StringFormat("%-4s| %-8s| %s", TFN[t], Dir(trend[t]), lv),
             trend[t] > 0 ? clrLime : trend[t] < 0 ? clrTomato : clrSilver);
      }
   }

   Say("--- INTERACTION & 5-POINT CHECKLIST ---", clrGray);
   Say("State: " + state + (fdir != 0 ? " " + Dir(fdir) : "") + " | M5 MSS: " + Dir(mss), clrAqua);
   double room = -1.0;
   if(focus >= 0)
   {
      Zone z = zones[focus];
      Say(StringFormat("Zone %.2f - %.2f (%s %s%s)", z.bot, z.top, TFN[z.tf], z.tag,
                       IsSRFlipLevel(z, px) ? " S/R-Flip" : ""), clrWhite);
      if(fdir != 0)
      {
         double inval = fdir > 0 ? z.bot : z.top;
         double risk = MathAbs(px - inval) + InpSLBufferATR * m15_atr;
         int tg = -1;
         for(int i = focus + fdir; i >= 0 && i < n && tg < 0; i += fdir)
         {
            if(zones[i].dir != 0 && (fdir > 0 ? zones[i].dir > 0 : zones[i].dir < 0)) continue;
            if((fdir > 0 && zones[i].bot > px) || (fdir < 0 && zones[i].top < px)) tg = i;
         }
         if(tg >= 0 && risk > 0)
         {
            double target = fdir > 0 ? zones[tg].bot : zones[tg].top;
            room = MathAbs(target - px) / risk;
            Say(StringFormat("Next area %.2f [%d] = %.1fR", target, zones[tg].score, room), clrAqua);
         }
         else
         {
            Say("Next area: NONE IN MAP RANGE (unknown room)", clrOrange);
         }
         Say(StringFormat("Invalid: M15 close %s %.2f", fdir > 0 ? "below" : "above", inval), clrOrange);
      }
   }
   Say(Scenario(bias, g_live_m15[na-1].close), clrWhite);
   int want = (fdir != 0) ? fdir : bias;
   bool c1 = (want != 0 && bias == want);
   bool c2 = (g_bias * want > 0);
   bool c3 = (fdir != 0 && frank >= 4);
   bool c4 = (want != 0 && mss == want);
   bool c5 = (fdir != 0 && room >= InpMinRR1);
   int pts = (int)c1 + (int)c2 + (int)c3 + (int)c4 + (int)c5;

   bool q1 = (focus >= 0 && (IsSRFlipLevel(zones[focus], px) || state == "SWEEP" || state == "FAKE BREAK"));
   bool q2 = (focus >= 0 && (state == "RETEST HELD" || state == "REJECTION" || state == "FAKE BREAK" || state == "SWEEP"));
   bool q3 = (want != 0 && HasNearbyZone(want > 0, px, AtrAt(gN - 1) * 1.2));
   bool q4 = (want != 0 && trend[4] == want && (g_ema_align == want || g_htf == want));
   bool q5 = (c3 && c4);
   int qpts = (int)q1 + (int)q2 + (int)q3 + (int)q4 + (int)q5;
   Say(StringFormat("5Q[%d/5]: Flip/Swp%s Retest%s FVG/OB%s H1+EMA%s Rej+MSS%s",
                    qpts, q1?"+":"-", q2?"+":"-", q3?"+":"-", q4?"+":"-", q5?"+":"-"),
       qpts >= 4 ? clrLime : (qpts >= 3 ? clrYellow : clrSilver));

   EvaluateConfirmation(gN - 1, px, bias, want, is_dead);

   string why = "", verdict = "";
   color vc = clrYellow;
   if(Blocked(gN-1, true, why))           { verdict = "STAND ASIDE: " + why; vc = clrOrange; }
   else if(gADX[gN-1] < InpADXChopLevel)  { verdict = "STAND ASIDE: choppy (low ADX)"; vc = clrOrange; }
   else if(want == 0)                     verdict = "WAIT: no clear direction";
   else if(!c3)                           verdict = "WAIT: " + Side(want) + ", no zone reaction yet";
   else if(pts >= 4 && focus >= 0)
   {
      verdict = "STRONG " + Side(want) + " SCENARIO " + IntegerToString(pts) + "/5";
      vc = want > 0 ? clrLime : clrTomato;
      string key = verdict + DoubleToString(zones[focus].bot, 1);
      if(InpAlertScenario && key != g_last_alert)
      { g_last_alert = key; Alert("[QSMC] ", _Symbol, " ", verdict, " at ", DoubleToString(px, _Digits)); }
   }
   else if(pts == 3)                      verdict = "WATCH " + Side(want) + " 3/5";
   else                                   verdict = "WEAK " + Side(want) + " " + IntegerToString(pts) + "/5: stay out";
   string conf_sfx = "";
   if(g_conf.active && g_conf.dir == want && want != 0)
      conf_sfx = StringFormat(" [HCCE %s %d/10]", g_conf.grade, g_conf.checks);
   Say(">> " + verdict + conf_sfx, vc);
   Say(StringFormat("MTF%s CHART%s ZONE%s MSS%s ROOM%s", c1?"+":"-", c2?"+":"-", c3?"+":"-", c4?"+":"-", c5?"+":"-"), clrSilver);

   if(InpShowConfEngine)
   {
      Say("--- HIGH-CONFIDENCE CONFIRMATION (HCCE) ---", clrGold);
      if(!g_conf.active || g_conf.dir == 0)
         Say("Direction: NONE (no aligned bias)", clrSilver);
      else
      {
         color gc = (g_conf.checks >= 8) ? clrLime : (g_conf.checks >= 6) ? clrYellow : clrSilver;
         Say(StringFormat("Dir: %s | Checks %d/10 | Grade %s | Weighted %d",
                          g_conf.dir > 0 ? "BUY" : "SELL", g_conf.checks, g_conf.grade, g_conf.score), gc);
         Say(StringFormat("MTF[%s] HTF[%s] STRC[%s] ZONE[%s] PDSC[%s]",
                          g_conf.c[0] ? "+" : "-", g_conf.c[1] ? "+" : "-", g_conf.c[2] ? "+" : "-",
                          g_conf.c[3] ? "+" : "-", g_conf.c[4] ? "+" : "-"), clrAqua);
         Say(StringFormat("SWP[%s] OFLW[%s] CVDV[%s] ROOM[%s] TIME[%s]",
                          g_conf.c[5] ? "+" : "-", g_conf.c[6] ? "+" : "-", g_conf.c[7] ? "+" : "-",
                          g_conf.c[8] ? "+" : "-", g_conf.c[9] ? "+" : "-"), clrAqua);
      }
   }

   BrxPanel(px);

   Say("--- CHART PLAN ---", clrGray);
   string st = "SCANNING";
   if(g_set.active)
      st = StringFormat("%s %s [%s] (conf %d)", g_set.buy ? "BUY" : "SELL",
                        SetupStateStr(g_set.state), g_set.is_mss_mode ? "MSS+FVG" : "REJ", g_set.conf);
   Say("Setup: " + st, g_set.active ? clrLime : clrSilver);
   Say("Filter: " + (g_block == "" ? "-" : g_block) + " | Last: " + g_last_result, clrOrange);
   Say(PlanLine(g_pbuy), g_pbuy.tradeable ? clrLime : clrGray);
   Say(PlanLine(g_psell), g_psell.tradeable ? clrTomato : clrGray);

   if(InpShowDetails)
   {
      Say("--- SIGNAL AUDIT (In-Sample, SL-first) ---", clrGray);
      if(g_total_trades == 0)
      {
         Say("Trades: 0", clrSilver);
      }
      else
      {
         double amb_pct = 100.0 * g_ambig_count / g_total_trades;
         Say(StringFormat("N:%d | Net:%+.1fR (W%.0f%% avg%+.2f) | Grs:%+.1fR (W%.0f%%)",
                          g_total_trades, g_net_total_r, 100.0 * g_net_wins / g_total_trades,
                          g_net_total_r / g_total_trades, g_gross_total_r,
                          100.0 * g_gross_wins / g_total_trades), clrAqua);
         Say(StringFormat("Ambig:%d (%.0f%%)%s | Net Range [%.1fR .. %.1fR]",
                          g_ambig_count, amb_pct, amb_pct > 10.0 ? " HIGH!" : "",
                          g_net_total_r, g_opt_total_r), amb_pct > 10.0 ? clrOrange : clrSilver);
         Say(AuditLine("REJ", g_mn[0], g_mw[0], g_mr[0], g_mgr[0]) + " | " +
             AuditLine("MSS", g_mn[1], g_mw[1], g_mr[1], g_mgr[1]), clrGold);
         Say(AuditLine("BUY", g_dn[0], g_dw[0], g_dr[0], g_dgr[0]) + " | " +
             AuditLine("SEL", g_dn[1], g_dw[1], g_dr[1], g_dgr[1]), clrSilver);
         Say(CompactAudit("AS", g_sn[0], g_sw[0], g_sr[0]) + " " +
             CompactAudit("LD", g_sn[1], g_sw[1], g_sr[1]) + " " +
             CompactAudit("NY", g_sn[2], g_sw[2], g_sr[2]) + " " +
             CompactAudit("OF", g_sn[3], g_sw[3], g_sr[3]), clrSilver);
         Say(CompactAudit("Z<70", g_zn[0], g_zw[0], g_zr[0]) + " " +
             CompactAudit("70-79", g_zn[1], g_zw[1], g_zr[1]) + " " +
             CompactAudit("80-89", g_zn[2], g_zw[2], g_zr[2]) + " " +
             CompactAudit("90+", g_zn[3], g_zw[3], g_zr[3]), clrAqua);
         Say(CompactAudit("C>=78", g_n[0], g_w[0], g_r[0]) + " " +
             CompactAudit("65-77", g_n[1], g_w[1], g_r[1]) + " " +
             CompactAudit("<65", g_n[2], g_w[2], g_r[2]), clrAqua);
      }
   }
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, g_row * 15 + 12);
   CleanupPanelSurplus();
}
void Update()
{
   if(gN < 1) return;
   ENUM_TIMEFRAMES trigger_tf = (_Period < PERIOD_M5) ? _Period : PERIOD_M5;
   datetime t = iTime(_Symbol, trigger_tf, 0);
   if(!g_map_ready || !g_zones_are_live || t != g_map_time)
   {
      g_map_ready = BuildMap();
      g_map_time = t;
   }
   Render();
   ChartRedraw();
}
//================ AI REPORT (FILE EXPORT) ================
void Export()
{
   if(gN < 1) return;
   string s = "ROLE: You are a skeptical institutional XAUUSD analyst. Use only the data below. Answer in Arabic.\n"
              "Apply the 5-question institutional framework (S/R Flip/Sweep, Retest, FVG/OB, H1/H4+EMA alignment, M5 MSS).\n"
              "Say BUY, SELL or NO TRADE, give the strongest reason against it, and the exact invalidation level.\n"
              "Scores are rule scores, not probabilities.\n"
              "The CONFIRMATION (HCCE) grade is a weighted 10-check confluence score for the implied direction.\n"
              "Order flow & POC are Estimated Tick-Volume Proxies (uniform candle-range distribution), NOT real volume profile.\n"
              "Backtest stats are In-Sample diagnostics using Conservative SL-First rule on intrabar conflicts.\n\n";
   s += StringFormat("Symbol %s %s | Server time %s | Bid %.2f | Spread %d | Comm %.2f | Slip %.1f pts\n",
                     _Symbol, EnumToString(_Period), TimeToString(TimeCurrent()),
                     SymbolInfoDouble(_Symbol, SYMBOL_BID), (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD),
                     InpCommPriceRT, InpSlippagePoints);
   s += StringFormat("ATR %.2f | EMA50 %.2f | EMA200 %.2f | EMA Align %+d | VWAP %.2f | Est.POC %.2f | Ambig %d/%d\n\n",
                     AtrAt(gN - 1), gEMAF[gN - 1], gEMA[gN - 1], g_ema_align, gVW[gN - 1], g_poc, g_ambig_count, g_total_trades);
   s += g_report + "\nSIGNAL AUDIT DETAIL (Gross vs Net)\n";
   s += AuditLine("REJ", g_mn[0], g_mw[0], g_mr[0], g_mgr[0]) + " | " + AuditLine("MSS+FVG", g_mn[1], g_mw[1], g_mr[1], g_mgr[1]) + "\n";
   s += AuditLine("BUY", g_dn[0], g_dw[0], g_dr[0], g_dgr[0]) + " | " + AuditLine("SELL", g_dn[1], g_dw[1], g_dr[1], g_dgr[1]) + "\n";
   s += AuditLine("AS", g_sn[0], g_sw[0], g_sr[0], g_sgr[0]) + " | " + AuditLine("LD", g_sn[1], g_sw[1], g_sr[1], g_sgr[1]) + " | " +
        AuditLine("NY", g_sn[2], g_sw[2], g_sr[2], g_sgr[2]) + " | " + AuditLine("OFF", g_sn[3], g_sw[3], g_sr[3], g_sgr[3]) + "\n";
   s += AuditLine("Z<70", g_zn[0], g_zw[0], g_zr[0], g_zgr[0]) + " | " + AuditLine("Z70-79", g_zn[1], g_zw[1], g_zr[1], g_zgr[1]) + " | " +
        AuditLine("Z80-89", g_zn[2], g_zw[2], g_zr[2], g_zgr[2]) + " | " + AuditLine("Z90+", g_zn[3], g_zw[3], g_zr[3], g_zgr[3]) + "\n";
   s += AuditLine("C>=78", g_n[0], g_w[0], g_r[0], g_rg[0]) + " | " + AuditLine("C65-77", g_n[1], g_w[1], g_r[1], g_rg[1]) + " | " +
        AuditLine("C<65", g_n[2], g_w[2], g_r[2], g_rg[2]) + "\n";
   s += "\nORDER FLOW (v17 tick-volume proxies)\n";
   int li = gN - 1;
   string carr = "|";
   string reg = (li >= 0) ? CvdRegime(li, carr) : "N/A";
   string imb_s = (g_imb_dir != 0 && g_imb_bars >= InpStackImbBars)
                  ? StringFormat("%s x%d", g_imb_dir > 0 ? "BUY" : "SELL", g_imb_bars) : "NONE";
   s += StringFormat("Delta %+.0f (%+.1f%%) | Streak %+d | CVD %s %s | Imbalance %s | E/R %s\n",
                     (li >= 0) ? g_delta[li] : 0.0, (li >= 0) ? g_drp[li] * 100.0 : 0.0,
                     g_dstreak, reg, carr, imb_s, g_er_txt);
   s += StringFormat("Climax: %s (%db ago) | DeltaFlip+ %s | DeltaFlip- %s | VA %.2f-%.2f | POC %.2f\n",
                     (g_clx_dir > 0 ? "BULL" : g_clx_dir < 0 ? "BEAR" : "NONE"),
                     (g_clx_bar >= 0 && li >= 0 && li >= g_clx_bar) ? li - g_clx_bar : -1,
                     SweepDeltaFlip(li, 1) ? "YES" : "NO", SweepDeltaFlip(li, -1) ? "YES" : "NO",
                     g_val, g_vah, g_poc);
   s += StringFormat("CONFIRMATION: dir %s | checks %d/10 | grade %s | weighted %d\n",
                     g_conf.dir > 0 ? "BUY" : g_conf.dir < 0 ? "SELL" : "NONE",
                     g_conf.checks, g_conf.grade, g_conf.score);
   s += "\nMTF ZONES\n";
   for(int k = 0; k < ArraySize(zones); k++)
      s += StringFormat("%.2f-%.2f dir %+d score %d %s %s\n", zones[k].bot, zones[k].top, zones[k].dir, zones[k].score, TFN[zones[k].tf], zones[k].tag);
   s += "\nACTIVE CHART ZONES\n";
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(!z.dead)
         s += StringFormat("%s %s %.2f-%.2f score %d tests %d %s\n", z.bull ? "BULL" : "BEAR", z.type, z.bot, z.top, z.score, z.tests, z.tags);
   }
   s += "\nLAST 30 CANDLES (time,O,H,L,C,tickvol)\n";
   for(int i = MathMax(0, gN - 30); i < gN; i++)
      s += StringFormat("%s,%.2f,%.2f,%.2f,%.2f,%I64d\n", TimeToString(gT[i]), gO[i], gH[i], gL[i], gC[i], gV[i]);
   int f = FileOpen("QuantumSMC_Payload.txt", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(f == INVALID_HANDLE) { Print("QSMC export failed: ", GetLastError()); return; }
   FileWriteString(f, s);
   FileClose(f);
   Alert("[QSMC] Report saved to MQL5/Files/QuantumSMC_Payload.txt");
}
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_KEYDOWN || !InpEnableAIBridge || StringLen(InpAIPayloadKey) == 0) return;
   string key = InpAIPayloadKey;
   StringToUpper(key);
   if(lparam == StringGetCharacter(key, 0)) Export();
}
//================ DATA INTEGRITY & LIFECYCLE ================
ulong FnvMix(ulong h, const long v)
{
   ulong x = (ulong)v;
   const ulong prime = 0x100000001B3;
   for(int b = 0; b < 8; b++)
   {
      h ^= (x & 0xFF);
      h *= prime;
      x >>= 8;
   }
   return h;
}
ulong HashInputBlock(const int start_c, const int count,
                     const datetime &time[], const double &open[], const double &high[],
                     const double &low[], const double &close[])
{
   ulong h = 0xCBF29CE484222325;
   double inv_pt = 1.0 / _Point;
   for(int k = 0; k < count; k++)
   {
      int c = start_c + k;
      h = FnvMix(h, (long)time[c]);
      h = FnvMix(h, (long)MathRound(open[c] * inv_pt));
      h = FnvMix(h, (long)MathRound(high[c] * inv_pt));
      h = FnvMix(h, (long)MathRound(low[c] * inv_pt));
      h = FnvMix(h, (long)MathRound(close[c] * inv_pt));
   }
   return h;
}
ulong HashStoredBlock(const int start_i, const int count)
{
   ulong h = 0xCBF29CE484222325;
   double inv_pt = 1.0 / _Point;
   for(int k = 0; k < count; k++)
   {
      int i = start_i + k;
      h = FnvMix(h, (long)gT[i]);
      h = FnvMix(h, (long)MathRound(gO[i] * inv_pt));
      h = FnvMix(h, (long)MathRound(gH[i] * inv_pt));
      h = FnvMix(h, (long)MathRound(gL[i] * inv_pt));
      h = FnvMix(h, (long)MathRound(gC[i] * inv_pt));
   }
   return h;
}
bool HistoryIntact(const int closed, const int prev_calculated, const int rates_total,
                   const datetime &time[], const double &open[], const double &high[],
                   const double &low[], const double &close[])
{
   if(prev_calculated <= 0 || gN <= 0 || prev_calculated > rates_total) return false;
   if(g_off < 0 || (gN - 1 + g_off) > closed) return false;
   int safe_end     = gN - 3;
   int audit_blocks = (safe_end > 0) ? safe_end / HIST_BLOCK : 0;
   if(ArraySize(g_block_hashes) != audit_blocks) return false;
   if(time[g_off] != gT[0] || time[gN - 1 + g_off] != gT[gN - 1]) return false;
   int check_from = MathMax(0, gN - 20);
   for(int k = check_from; k < gN; k++)
      if(time[k + g_off] != gT[k]) return false;
   bool cooldown_ok = (GetTickCount64() - g_last_rebuild_ms >= 5000);
   if(!cooldown_ok) return true;
   double eps = _Point * 0.1;
   int check_ohlc_to = MathMax(check_from, safe_end);
   for(int k = check_from; k < check_ohlc_to; k++)
   {
      int c = k + g_off;
      if(MathAbs(open[c] - gO[k]) > eps || MathAbs(high[c] - gH[k]) > eps ||
         MathAbs(low[c]  - gL[k]) > eps || MathAbs(close[c] - gC[k]) > eps)
         return false;
   }
   bool full_audit = (closed > gN - 1 + g_off) || (++g_audit_ticks >= 60);
   if(full_audit)
   {
      g_audit_ticks = 0;
      for(int b = 0; b < audit_blocks; b++)
         if(HashInputBlock(b * HIST_BLOCK + g_off, HIST_BLOCK, time, open, high, low, close) != g_block_hashes[b])
            return false;
      int tail_start = audit_blocks * HIST_BLOCK;
      int tail_len = MathMax(0, safe_end - tail_start);
      if(tail_len > 0 &&
         HashInputBlock(tail_start + g_off, tail_len, time, open, high, low, close) != HashStoredBlock(tail_start, tail_len))
         return false;
   }
   else if(audit_blocks > 0)
   {
      if(HashInputBlock(g_off, HIST_BLOCK, time, open, high, low, close) != g_block_hashes[0])
         return false;
      for(int step = 0; step < 2; step++)
      {
         int b = (g_audit_cursor + step) % audit_blocks;
         if(HashInputBlock(b * HIST_BLOCK + g_off, HIST_BLOCK, time, open, high, low, close) != g_block_hashes[b])
            return false;
      }
      g_audit_cursor = (g_audit_cursor + 2) % audit_blocks;
   }
   return true;
}
void LogScoreHistogram()
{
   int hist[6];
   ArrayCopy(hist, g_score_hist);
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      int sc = z.peak_score;
      int b = (sc >= 85) ? 5 : (sc >= 70) ? 4 : (sc >= 58) ? 3 : (sc >= 40) ? 2 : (sc >= 20) ? 1 : 0;
      hist[b]++;
   }
   PrintFormat("[QSMC] Zone Peak-Score Histogram (denom=%.0f): 0-19:%d | 20-39:%d | 40-57:%d | 58-69:%d | 70-84:%d | 85-100:%d",
               InpScoreDenom, hist[0], hist[1], hist[2], hist[3], hist[4], hist[5]);
}
int OnInit()
{
   if(!IsGoldSymbol())
   {
      Print("QSMC init failed: symbol ", _Symbol, " is not XAU/GOLD (disable InpStrictGoldSymbol to override).");
      return INIT_PARAMETERS_INCORRECT;
   }
   string err = "";
   if(!ValidateInputs(err))
   {
      Print("QSMC init failed: ", err);
      return INIT_PARAMETERS_INCORRECT;
   }
   if(_Period > PERIOD_H1)
      Print("QSMC warning: chart SMC engine is tuned for M1-H1 intraday charts; higher TF may reduce signal frequency.");
   SetIndexBuffer(0, BufEmaFast, INDICATOR_DATA);
   SetIndexBuffer(1, BufEmaSlow, INDICATOR_DATA);
   SetIndexBuffer(2, BufVWAP, INDICATOR_DATA);
   SetIndexBuffer(3, BufPOC, INDICATOR_DATA);
   SetIndexBuffer(4, BufDelta, INDICATOR_CALCULATIONS);
   SetIndexBuffer(5, BufCVD, INDICATOR_CALCULATIONS);
   SetIndexBuffer(6, BufATR, INDICATOR_CALCULATIONS);
   SetIndexBuffer(7, BufSig, INDICATOR_CALCULATIONS);
   SetIndexBuffer(8, BufEntry, INDICATOR_CALCULATIONS);
   SetIndexBuffer(9, BufSL, INDICATOR_CALCULATIONS);
   SetIndexBuffer(10, BufTP1, INDICATOR_CALCULATIONS);
   SetIndexBuffer(11, BufADX, INDICATOR_CALCULATIONS);
   ArraySetAsSeries(BufEmaFast, false); ArraySetAsSeries(BufEmaSlow, false);
   ArraySetAsSeries(BufVWAP, false);    ArraySetAsSeries(BufPOC, false);
   ArraySetAsSeries(BufDelta, false);   ArraySetAsSeries(BufCVD, false);
   ArraySetAsSeries(BufATR, false);     ArraySetAsSeries(BufSig, false);
   ArraySetAsSeries(BufEntry, false);   ArraySetAsSeries(BufSL, false);
   ArraySetAsSeries(BufTP1, false);     ArraySetAsSeries(BufADX, false);
   for(int p = 0; p < 4; p++) PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   hEmaFast = iMA(_Symbol, _Period, InpEMAFast, 0, MODE_EMA, PRICE_CLOSE);
   hEmaSlow = iMA(_Symbol, _Period, InpEMASlow, 0, MODE_EMA, PRICE_CLOSE);
   hATR = iATR(_Symbol, _Period, InpATRPeriod);
   hADX = iADX(_Symbol, _Period, InpADXPeriod);
   if(hEmaFast == INVALID_HANDLE || hEmaSlow == INVALID_HANDLE || hATR == INVALID_HANDLE || hADX == INVALID_HANDLE)
      return INIT_FAILED;
   g_tester = (bool)MQLInfoInteger(MQL_TESTER);
   gN = 0;
   g_map_ready = false;
   g_hp1.valid = false; g_hp2.valid = false;
   ParseWindows();
   UpdateGMT();
   LoadNews();
   ChartSetInteger(0, CHART_FOREGROUND, false);
   EventSetTimer(2);
   IndicatorSetString(INDICATOR_SHORTNAME, "QuantumSMC Gold Unified v17.0");
   return INIT_SUCCEEDED;
}
void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, DYN);
   ObjectsDeleteAll(0, PNL);
   g_prev_rows = 0; g_prev_mboxes = 0;
   IndicatorRelease(hEmaFast); IndicatorRelease(hEmaSlow);
   IndicatorRelease(hATR); IndicatorRelease(hADX);
   m_zones.Clear(); m_liq.Clear();
}
void OnTimer() { Update(); }
void Reset()
{
   m_zones.Clear(); m_liq.Clear();
   ArrayResize(g_used, 0);
   ArrayResize(raw, 0);
   ArrayResize(zones, 0);
   ArrayResize(g_block_hashes, 0);
   g_audit_cursor = 0; g_audit_ticks = 0;
   g_gofs_key = -1;
   ObjectsDeleteAll(0, DYN);
   ObjectsDeleteAll(0, PNL);
   g_prev_rows = 0; g_prev_mboxes = 0;
   gN = 0; g_off = 0; g_trend = 0; g_htf = 0; g_h1_trend = 0; g_ema_align = 0; g_bias = 0;
   g_sw_hi = 0; g_sw_lo = 0; g_sw_hi_bar = -1; g_sw_lo_bar = -1; g_hi_broken = false; g_lo_broken = false;
   g_int_hi = 0; g_int_lo = 0; g_int_hi_bar = -1; g_int_lo_bar = -1; g_int_hi_broken = false; g_int_lo_broken = false;
   g_int_mss = 0; g_int_mss_bar = -1; g_int_mss_leg = -1;
   g_rng_hi = 0; g_rng_lo = 0; g_rng_start = -1;
   for(int s = 0; s < 2; s++) { g_brk[s] = -1; g_leg[s] = -1; g_org[s] = ""; g_swp[s] = false; }
   g_piv_lo = -1; g_piv_hi = -1; g_div = 0; g_div_bar = -1;
   g_vp_day = -1; g_vp_best = -1; g_poc = 0; g_pv = 0; g_vv = 0;
   g_vah = 0; g_val = 0; g_vp_total = 0;
   g_clx_dir = 0; g_clx_bar = -1; g_imb_dir = 0; g_imb_bars = 0; g_dstreak = 0;
   g_er_code = 0; g_er_txt = "NORMAL"; g_last_conf_key = "";
   g_conf.active = false; g_conf.dir = 0; g_conf.checks = 0; g_conf.score = 0; g_conf.grade = "-";
   for(int cc = 0; cc < 10; cc++) g_conf.c[cc] = false;
   // NOTE: g_delta/g_drp are NOT shrunk here — they must stay sized with gT (resized in OnCalculate)
   g_asia_day = -1; g_asia_hi = 0; g_asia_lo = 0; g_asia_done = false; g_judas = 0;
   g_set.active = false; g_set.state = ST_NONE; g_set.zone_id = ""; g_set.used_key = ""; g_set.fvg_id = "";
   g_set.zone_gen = 0; g_set.is_mss_mode = false; g_set.is_mtf_level = false;
   g_set.ambig_hit = false; g_set.ambig_bonus = 0.0; g_set.spread_cost = 0.0; g_set.cost = 0.0; g_set.zone_score = 0;
   g_pbuy.valid = false; g_pbuy.tradeable = false; g_pbuy.is_mtf = false; g_pbuy.id = ""; g_pbuy.note = ""; g_pbuy.ready = -1;
   g_psell.valid = false; g_psell.tradeable = false; g_psell.is_mtf = false; g_psell.id = ""; g_psell.note = ""; g_psell.ready = -1;
   g_block = ""; g_last_result = "NONE"; g_last_alert = ""; g_map_time = 0;
   g_total_trades = 0; g_gross_wins = 0; g_net_wins = 0; g_ambig_count = 0;
   g_gross_total_r = 0.0; g_net_total_r = 0.0; g_opt_total_r = 0.0;
   ArrayInitialize(g_n, 0);  ArrayInitialize(g_w, 0);  ArrayInitialize(g_r, 0);  ArrayInitialize(g_rg, 0);
   ArrayInitialize(g_sn, 0); ArrayInitialize(g_sw, 0); ArrayInitialize(g_sr, 0); ArrayInitialize(g_sgr, 0);
   ArrayInitialize(g_dn, 0); ArrayInitialize(g_dw, 0); ArrayInitialize(g_dr, 0); ArrayInitialize(g_dgr, 0);
   ArrayInitialize(g_zn, 0); ArrayInitialize(g_zw, 0); ArrayInitialize(g_zr, 0); ArrayInitialize(g_zgr, 0);
   ArrayInitialize(g_mn, 0); ArrayInitialize(g_mw, 0); ArrayInitialize(g_mr, 0); ArrayInitialize(g_mgr, 0);
   ArrayInitialize(g_score_hist, 0);
   g_map_ready = false; g_zones_are_live = false; g_tf_last_sess = -1;
   for(int t = 0; t < NTF; t++)
   {
      g_hist_r[t].n = 0; ArrayResize(g_hist_r[t].r, 0);
      ArrayResize(g_tf_raw[t].items, 0);
      g_hist_cur[t] = -1; g_hist_trend[t] = 0; g_tf_atr[t] = 0;
      g_tf_last_t[t] = 0; g_hist_last_closed[t] = 0;
   }
   ArrayResize(g_htf_r, 0); g_htf_n = 0; g_htf_cur = -1; g_htf_last_closed = 0;
   g_live_m15_t = 0; g_live_m5_t = 0; g_live_m15_n = 0; g_live_m5_n = 0;
   g_hp1.valid = false; g_hp2.valid = false;
   BrxReset();
   g_bx_last = "-"; g_bx_last_col = clrSilver;
}
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
{
   if(rates_total < 300) return 0;
   ArraySetAsSeries(time, false);
   ArraySetAsSeries(open, false);
   ArraySetAsSeries(high, false);
   ArraySetAsSeries(low, false);
   ArraySetAsSeries(close, false);
   ArraySetAsSeries(tick_volume, false);
   ArraySetAsSeries(volume, false);
   ArraySetAsSeries(spread, false);
   if(BarsCalculated(hEmaFast) < rates_total || BarsCalculated(hEmaSlow) < rates_total ||
      BarsCalculated(hATR) < rates_total || BarsCalculated(hADX) < rates_total) return prev_calculated;
   int closed = rates_total - 2;
   bool rebuild = !HistoryIntact(closed, prev_calculated, rates_total, time, open, high, low, close);
   if(rebuild)
   {
      if(CopyBuffer(hEmaFast, 0, 0, rates_total, BufEmaFast) != rates_total ||
         CopyBuffer(hEmaSlow, 0, 0, rates_total, BufEmaSlow) != rates_total)
         return 0;
   }
   else
   {
      int count = MathMin(rates_total, rates_total - prev_calculated + 1);
      double tmpF[], tmpS[];
      ArraySetAsSeries(tmpF, false);
      ArraySetAsSeries(tmpS, false);
      if(CopyBuffer(hEmaFast, 0, 0, count, tmpF) != count ||
         CopyBuffer(hEmaSlow, 0, 0, count, tmpS) != count)
         return prev_calculated;
      int base = rates_total - count;
      for(int k = 0; k < count; k++)
      {
         BufEmaFast[base + k] = tmpF[k];
         BufEmaSlow[base + k] = tmpS[k];
      }
   }
   if(rebuild && Bars(_Symbol, InpHTF) < 21) return 0;
   int from = rebuild ? MathMax(1, closed - InpHistoryBars + 1) : (gN + g_off);
   if(from <= closed)
   {
      int n = closed - from + 1;
      int shift_start = rates_total - 1 - closed;
      double atr[], adx[], emaf[], ema[];
      ArraySetAsSeries(atr, false);
      ArraySetAsSeries(adx, false);
      ArraySetAsSeries(emaf, false);
      ArraySetAsSeries(ema, false);
      if(CopyBuffer(hATR, 0, shift_start, n, atr) != n || CopyBuffer(hADX, 0, shift_start, n, adx) != n ||
         CopyBuffer(hEmaFast, 0, shift_start, n, emaf) != n || CopyBuffer(hEmaSlow, 0, shift_start, n, ema) != n)
         return rebuild ? 0 : prev_calculated;
      if(rebuild)
      {
         Reset();
         g_last_rebuild_ms = GetTickCount64();
         ArrayInitialize(BufDelta, 0.0);
         ArrayInitialize(BufCVD, 0.0);
         ArrayInitialize(BufATR, EMPTY_VALUE);
         ArrayInitialize(BufADX, EMPTY_VALUE);
         ArrayInitialize(BufVWAP, EMPTY_VALUE);
         ArrayInitialize(BufPOC, EMPTY_VALUE);
         ArrayInitialize(BufSig, 0.0);
         ArrayInitialize(BufEntry, EMPTY_VALUE);
         ArrayInitialize(BufSL, EMPTY_VALUE);
         ArrayInitialize(BufTP1, EMPTY_VALUE);
      }
      UpdateGMT();
      if(!g_tester && TimeCurrent() - g_news_loaded > 3600) LoadNews();
      if(rebuild) PrepareHistMTF(time[from]);
      else        RefreshHistMTF();
      int target_sz = gN + n;
      if(ArraySize(gT) < target_sz)
      {
         int res = 4096;
         ArrayResize(gT, target_sz, res); ArrayResize(gO, target_sz, res);
         ArrayResize(gH, target_sz, res); ArrayResize(gL, target_sz, res);
         ArrayResize(gC, target_sz, res); ArrayResize(gV, target_sz, res);
         ArrayResize(gS, target_sz, res); ArrayResize(gATR, target_sz, res);
         ArrayResize(gADX, target_sz, res); ArrayResize(gEMAF, target_sz, res);
         ArrayResize(gEMA, target_sz, res); ArrayResize(gVW, target_sz, res);
         ArrayResize(gCV, target_sz, res);
         ArrayResize(g_delta, target_sz, res);
         ArrayResize(g_drp, target_sz, res);
      }
      for(int c = from; c <= closed; c++)
      {
         int i = gN++;
         gT[i] = time[c]; gO[i] = open[c]; gH[i] = high[c]; gL[i] = low[c]; gC[i] = close[c];
         gV[i] = tick_volume[c]; gS[i] = spread[c];
         gATR[i] = atr[c - from]; gADX[i] = adx[c - from];
         gEMAF[i] = emaf[c - from]; gEMA[i] = ema[c - from];
         g_off = c - i;
         if(gN >= HIST_BLOCK + 3 && ((gN - 3) % HIST_BLOCK) == 0)
         {
            int nb = ArraySize(g_block_hashes);
            ArrayResize(g_block_hashes, nb + 1, 64);
            g_block_hashes[nb] = HashStoredBlock(nb * HIST_BLOCK, HIST_BLOCK);
         }
         ProcessBar(i, !rebuild && c == closed);
      }
      if(rebuild && InpLogScoreHistogram) LogScoreHistogram();
      DrawZones();
      Update();
   }
   int f = rates_total - 1;
   double tp = (high[f] + low[f] + close[f]) / 3.0, v = MathMax(1.0, (double)tick_volume[f]);
   double rng_f = high[f] - low[f];
   double d_f = rng_f > 0 ? (double)tick_volume[f] * ((close[f] - low[f]) - (high[f] - close[f])) / rng_f : 0.0;
   bool same_day = (gN > 0 && DayKey(time[f]) == DayKey(gT[gN - 1]));
   BufDelta[f] = d_f;
   BufCVD[f]   = same_day ? (gCV[gN - 1] + d_f) : d_f;
   BufVWAP[f]  = same_day ? (g_pv + tp * v) / (g_vv + v) : tp;
   BufPOC[f]   = g_poc > 0 ? g_poc : EMPTY_VALUE;
   double liveAtr[1], liveAdx[1];
   BufATR[f]   = (CopyBuffer(hATR, 0, 0, 1, liveAtr) == 1) ? liveAtr[0] : EMPTY_VALUE;
   BufADX[f]   = (CopyBuffer(hADX, 0, 0, 1, liveAdx) == 1) ? liveAdx[0] : EMPTY_VALUE;
   BufSig[f] = 0; BufEntry[f] = EMPTY_VALUE; BufSL[f] = EMPTY_VALUE; BufTP1[f] = EMPTY_VALUE;
   return rates_total;
}
//+------------------------------------------------------------------+
