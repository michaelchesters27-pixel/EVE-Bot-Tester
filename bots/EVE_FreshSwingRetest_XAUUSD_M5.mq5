//+------------------------------------------------------------------+
//| EVE_FreshSwingRetest_XAUUSD_M5.mq5                              |
//| XAU/USD M5 fresh swing-high first-retest SELL LIMIT EA           |
//| Research candidate: 0.75-1.50 ATR departure, 0.50 ATR SL,        |
//| 0.75 ATR TP, maximum one filled sell trade per trading day.      |
//+------------------------------------------------------------------+
#property copyright "EVE"
#property version   "1.01"
#property strict
#property description "XAU/USD M5 fresh swing-high retest SELL LIMIT research EA"

#include <Trade/Trade.mqh>

input group "TRADING"
input bool   InpEnableTrading              = true;
input double InpRiskAmountAccountCurrency = 5.00;
input double InpFixedLots                  = 0.00;   // 0 = use risk amount
input long   InpMagicNumber                = 260825501;
input int    InpSlippagePoints             = 30;

input group "BACKTESTED STRATEGY CONSTANTS"
input double InpMinimumDepartureATR        = 0.75;
input double InpMaximumDepartureATR        = 1.50;
input double InpStopATR                    = 0.50;
input double InpTargetATR                  = 0.75;
input int    InpSwingLeftBars              = 2;      // locked research rule
input int    InpSwingRightBars             = 2;      // locked research rule
input int    InpMaximumSwingAgeHours       = 24;
input int    InpMaximumHoldMinutes         = 120;
input int    InpMaximumFilledTradesPerDay  = 1;

input group "DAY AND EXECUTION"
input int    InpDayResetHourServer         = 0;      // 0..23 broker-server hour used as daily reset
input bool   InpBlockIfForeignPosition     = true;
input bool   InpShowChartStatus            = true;
input bool   InpVerboseLogging             = true;

#define MAX_CANDIDATES 96
#define ATR_PERIOD     14

struct SwingCandidate
  {
   datetime pivot_time;
   datetime confirm_time;
   double   level;
   double   atr;
   double   min_price_seen;
   bool     armed;
   bool     invalid;
  };

CTrade trade;
SwingCandidate candidates[MAX_CANDIDATES];
int candidate_count=0;
datetime last_m5_open=0;
int cached_day_key=0;
bool traded_today=false;

//+------------------------------------------------------------------+
//| Logging                                                          |
//+------------------------------------------------------------------+
void Log(const string text)
  {
   if(InpVerboseLogging)
      Print("[EVE FSR] ",text);
  }

//+------------------------------------------------------------------+
//| Symbol / price helpers                                           |
//+------------------------------------------------------------------+
bool IsGoldSymbol()
  {
   string s=_Symbol;
   StringToUpper(s);
   return (StringFind(s,"XAU")>=0 || StringFind(s,"GOLD")>=0);
  }

double TickSize()
  {
   double v=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(v<=0.0) v=_Point;
   return v;
  }

double NormalizePriceToTick(const double price)
  {
   double tick=TickSize();
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   if(tick<=0.0) return NormalizeDouble(price,digits);
   return NormalizeDouble(MathRound(price/tick)*tick,digits);
  }

int VolumeDigitsFromStep(const double step)
  {
   if(step<=0.0) return 2;
   double x=step;
   int digits=0;
   while(digits<8 && MathAbs(x-MathRound(x))>1e-9)
     {
      x*=10.0;
      digits++;
     }
   return digits;
  }

double NormalizeVolumeDown(const double volume)
  {
   double minv=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double maxv=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(step<=0.0) step=minv;
   if(step<=0.0) return 0.0;

   double bounded=MathMin(volume,maxv);
   double result=MathFloor((bounded+1e-12)/step)*step;
   if(result<minv) return 0.0;
   return NormalizeDouble(result,VolumeDigitsFromStep(step));
  }

double VolumeForRisk(const double entry,const double stop)
  {
   if(InpFixedLots>0.0)
      return NormalizeVolumeDown(InpFixedLots);

   double distance=MathAbs(stop-entry);
   double tick_size=TickSize();
   double tick_value=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tick_value<=0.0)
      tick_value=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);

   if(distance<=0.0 || tick_size<=0.0 || tick_value<=0.0 || InpRiskAmountAccountCurrency<=0.0)
      return 0.0;

   double loss_per_lot=(distance/tick_size)*tick_value;
   if(loss_per_lot<=0.0) return 0.0;

   return NormalizeVolumeDown(InpRiskAmountAccountCurrency/loss_per_lot);
  }

//+------------------------------------------------------------------+
//| EVE research ATR: SMA(14) of True Range                          |
//| This deliberately does NOT use MT5 iATR/Wilder smoothing.        |
//+------------------------------------------------------------------+
double ResearchATRAtShift(const int shift)
  {
   double sum=0.0;
   for(int j=0;j<ATR_PERIOD;j++)
     {
      int s=shift+j;
      double h=iHigh(_Symbol,PERIOD_M5,s);
      double l=iLow(_Symbol,PERIOD_M5,s);
      double prev_close=iClose(_Symbol,PERIOD_M5,s+1);
      if(h<=0.0 || l<=0.0 || prev_close<=0.0)
         return 0.0;

      double tr=MathMax(h-l,MathMax(MathAbs(h-prev_close),MathAbs(l-prev_close)));
      sum+=tr;
     }
   return sum/(double)ATR_PERIOD;
  }

//+------------------------------------------------------------------+
//| Day helpers                                                      |
//+------------------------------------------------------------------+
datetime TradingDayStart(const datetime when)
  {
   datetime shifted=when-(InpDayResetHourServer*3600);
   MqlDateTime dt;
   TimeToStruct(shifted,dt);
   dt.hour=0;
   dt.min=0;
   dt.sec=0;
   return StructToTime(dt)+(InpDayResetHourServer*3600);
  }

int TradingDayKey(const datetime when)
  {
   datetime shifted=when-(InpDayResetHourServer*3600);
   MqlDateTime dt;
   TimeToStruct(shifted,dt);
   return dt.year*10000+dt.mon*100+dt.day;
  }

bool HistoryShowsFilledSellToday()
  {
   datetime now=TimeCurrent();
   datetime start=TradingDayStart(now);
   if(!HistorySelect(start,now)) return false;

   int total=HistoryDealsTotal();
   int entries=0;
   for(int i=0;i<total;i++)
     {
      ulong ticket=HistoryDealGetTicket(i);
      if(ticket==0) continue;
      if(HistoryDealGetString(ticket,DEAL_SYMBOL)!=_Symbol) continue;
      if((long)HistoryDealGetInteger(ticket,DEAL_MAGIC)!=InpMagicNumber) continue;
      if((ENUM_DEAL_ENTRY)HistoryDealGetInteger(ticket,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
      if((ENUM_DEAL_TYPE)HistoryDealGetInteger(ticket,DEAL_TYPE)!=DEAL_TYPE_SELL) continue;
      entries++;
     }
   return entries>=InpMaximumFilledTradesPerDay;
  }

void RefreshDayState()
  {
   datetime now=TimeCurrent();
   int key=TradingDayKey(now);
   if(key!=cached_day_key)
     {
      cached_day_key=key;
      traded_today=HistoryShowsFilledSellToday();
      Log(StringFormat("New trading day %d; already traded=%s",key,traded_today?"yes":"no"));
     }
  }

//+------------------------------------------------------------------+
//| Position / order helpers                                         |
//+------------------------------------------------------------------+
bool FindOurPosition(ulong &ticket,datetime &opened)
  {
   ticket=0;
   opened=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong t=PositionGetTicket(i);
      if(t==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((long)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      ticket=t;
      opened=(datetime)PositionGetInteger(POSITION_TIME);
      return true;
     }
   return false;
  }

bool ForeignPositionExists()
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong t=PositionGetTicket(i);
      if(t==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((long)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber)
         return true;
     }
   return false;
  }

bool FindOurSellLimit(ulong &ticket,double &price)
  {
   ticket=0;
   price=0.0;
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong t=OrderGetTicket(i);
      if(t==0) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;
      if((long)OrderGetInteger(ORDER_MAGIC)!=InpMagicNumber) continue;
      if((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE)!=ORDER_TYPE_SELL_LIMIT) continue;
      ticket=t;
      price=OrderGetDouble(ORDER_PRICE_OPEN);
      return true;
     }
   return false;
  }

void DeleteOurPendingOrders()
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;
      if((long)OrderGetInteger(ORDER_MAGIC)!=InpMagicNumber) continue;
      if((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE)!=ORDER_TYPE_SELL_LIMIT) continue;

      if(!trade.OrderDelete(ticket))
         Log(StringFormat("OrderDelete failed ticket=%I64u ret=%u %s",ticket,trade.ResultRetcode(),trade.ResultRetcodeDescription()));
     }
  }

//+------------------------------------------------------------------+
//| Swing detection                                                  |
//+------------------------------------------------------------------+
bool IsConfirmedSwingHighAtShift(const int pivot_shift)
  {
   // Research definition is a 2-left / 2-right local high.
   // A pivot at shift 3 becomes knowable at the open of the current bar.
   if(InpSwingLeftBars!=2 || InpSwingRightBars!=2)
      return false;

   double h=iHigh(_Symbol,PERIOD_M5,pivot_shift);
   if(h<=0.0) return false;

   return (h>iHigh(_Symbol,PERIOD_M5,pivot_shift+1) &&
           h>iHigh(_Symbol,PERIOD_M5,pivot_shift+2) &&
           h>iHigh(_Symbol,PERIOD_M5,pivot_shift-1) &&
           h>iHigh(_Symbol,PERIOD_M5,pivot_shift-2));
  }

bool CandidateExists(const datetime pivot_time)
  {
   for(int i=0;i<candidate_count;i++)
      if(candidates[i].pivot_time==pivot_time)
         return true;
   return false;
  }

void CompactCandidates()
  {
   datetime now=TimeCurrent();
   int w=0;
   for(int i=0;i<candidate_count;i++)
     {
      bool stale=(now-candidates[i].pivot_time)>(InpMaximumSwingAgeHours*3600);
      if(candidates[i].invalid || stale) continue;
      if(w!=i) candidates[w]=candidates[i];
      w++;
     }
   candidate_count=w;
  }

void AddCandidateFromPivotShift(const int pivot_shift,const bool rebuild)
  {
   datetime pivot_time=iTime(_Symbol,PERIOD_M5,pivot_shift);
   if(pivot_time<=0 || CandidateExists(pivot_time)) return;
   if((TimeCurrent()-pivot_time)>(InpMaximumSwingAgeHours*3600)) return;
   if(!IsConfirmedSwingHighAtShift(pivot_shift)) return;

   double atr=ResearchATRAtShift(pivot_shift);
   double level=iHigh(_Symbol,PERIOD_M5,pivot_shift);
   if(atr<=0.0 || level<=0.0) return;

   if(candidate_count>=MAX_CANDIDATES)
      CompactCandidates();
   if(candidate_count>=MAX_CANDIDATES)
      return;

   SwingCandidate c;
   c.pivot_time=pivot_time;
   // Two bars to the right have closed; candidate becomes knowable at the next bar open.
   c.confirm_time=iTime(_Symbol,PERIOD_M5,pivot_shift-3);
   c.level=level;
   c.atr=atr;
   c.min_price_seen=MathMin(iLow(_Symbol,PERIOD_M5,pivot_shift-1),iLow(_Symbol,PERIOD_M5,pivot_shift-2));
   c.armed=false;
   c.invalid=false;

   double initial_departure=(c.level-c.min_price_seen)/c.atr;
   if(initial_departure>InpMaximumDepartureATR)
      c.invalid=true;
   else if(initial_departure>=InpMinimumDepartureATR)
      c.armed=true;

   // During startup rebuild, replay completed bars that occurred after confirmation.
   if(rebuild && !c.invalid)
     {
      for(int s=pivot_shift-3;s>=1;s--)
        {
         double bh=iHigh(_Symbol,PERIOD_M5,s);
         double bl=iLow(_Symbol,PERIOD_M5,s);
         if(bh<=0.0 || bl<=0.0) continue;

         c.min_price_seen=MathMin(c.min_price_seen,bl);
         double departure=(c.level-c.min_price_seen)/c.atr;

         if(!c.armed)
           {
            // A return to the swing before qualifying departure consumes the first retest.
            if(bh>=c.level)
              {
               c.invalid=true;
               break;
              }
            if(departure>InpMaximumDepartureATR)
              {
               c.invalid=true;
               break;
              }
            if(departure>=InpMinimumDepartureATR)
               c.armed=true;
           }
         else
           {
            // Once armed, too-deep continuation cancels the setup before a retest.
            if(departure>InpMaximumDepartureATR)
              {
               c.invalid=true;
               break;
              }
            // If a completed historical bar already retested the level, the live opportunity is gone.
            if(bh>=c.level)
              {
               c.invalid=true;
               break;
              }
           }
        }
     }

   if(!c.invalid)
     {
      candidates[candidate_count]=c;
      candidate_count++;
      Log(StringFormat("Swing candidate %s level=%.*f ATR=%.3f armed=%s",
                       TimeToString(c.pivot_time,TIME_DATE|TIME_MINUTES),
                       (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),c.level,c.atr,c.armed?"yes":"no"));
     }
  }

void RebuildCandidatesFromHistory()
  {
   candidate_count=0;
   int bars=Bars(_Symbol,PERIOD_M5);
   if(bars<40) return;

   int oldest=MathMin(bars-ATR_PERIOD-2,320);
   for(int shift=oldest;shift>=3;shift--)
      AddCandidateFromPivotShift(shift,true);

   CompactCandidates();
   Log(StringFormat("Startup rebuild complete; active candidates=%d",candidate_count));
  }

void DetectNewestConfirmedSwing()
  {
   // At a new M5 bar, shift 3 has exactly two fully closed bars to its right.
   AddCandidateFromPivotShift(3,false);
   CompactCandidates();
  }

//+------------------------------------------------------------------+
//| Candidate state machine                                          |
//+------------------------------------------------------------------+
void UpdateCandidatesFromTick()
  {
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick)) return;
   double bid=tick.bid;
   if(bid<=0.0) return;

   datetime now=TimeCurrent();
   double epsilon=TickSize()*0.5;

   ulong pending_ticket=0;
   double pending_price=0.0;
   FindOurSellLimit(pending_ticket,pending_price);

   for(int i=0;i<candidate_count;i++)
     {
      if(candidates[i].invalid) continue;

      if((now-candidates[i].pivot_time)>(InpMaximumSwingAgeHours*3600))
        {
         candidates[i].invalid=true;
         continue;
        }

      candidates[i].min_price_seen=MathMin(candidates[i].min_price_seen,bid);
      double departure=(candidates[i].level-candidates[i].min_price_seen)/candidates[i].atr;
      bool this_is_pending=(pending_ticket>0 && MathAbs(pending_price-candidates[i].level)<=TickSize()*1.5);

      if(!candidates[i].armed)
        {
         // If price returns to the swing before 0.75 ATR departure, the first retest is consumed.
         if(bid>=candidates[i].level-epsilon)
           {
            candidates[i].invalid=true;
            continue;
           }
         if(departure>InpMaximumDepartureATR)
           {
            candidates[i].invalid=true;
            continue;
           }
         if(departure>=InpMinimumDepartureATR)
           {
            candidates[i].armed=true;
            Log(StringFormat("ARMED swing=%.*f departure=%.2f ATR",
                             (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),candidates[i].level,departure));
           }
        }
      else
        {
         if(departure>InpMaximumDepartureATR)
           {
            candidates[i].invalid=true;
            if(this_is_pending)
               DeleteOurPendingOrders();
            Log(StringFormat("CANCELLED swing=%.*f: departure exceeded %.2f ATR",
                             (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),candidates[i].level,InpMaximumDepartureATR));
            continue;
           }

         // If the level has already been touched without our pending order being there,
         // we refuse to chase: the first-retest opportunity is gone.
         if(!this_is_pending && bid>=candidates[i].level-epsilon)
           {
            candidates[i].invalid=true;
            continue;
           }
        }
     }

   CompactCandidates();
  }

int BestArmedCandidateIndex()
  {
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick)) return -1;

   double ask=tick.ask;
   double min_gap=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   int best=-1;
   double best_level=1.0e100;

   for(int i=0;i<candidate_count;i++)
     {
      if(candidates[i].invalid || !candidates[i].armed) continue;
      if(candidates[i].level<=ask+min_gap) continue;
      if(candidates[i].level<best_level)
        {
         best_level=candidates[i].level;
         best=i;
        }
     }
   return best;
  }

bool PriceMatches(const double a,const double b)
  {
   return MathAbs(a-b)<=TickSize()*1.5;
  }

void EnsureCorrectPendingOrder()
  {
   if(!InpEnableTrading)
     {
      DeleteOurPendingOrders();
      return;
     }

   if(traded_today)
     {
      DeleteOurPendingOrders();
      return;
     }

   ulong pos_ticket=0;
   datetime opened=0;
   if(FindOurPosition(pos_ticket,opened))
     {
      DeleteOurPendingOrders();
      return;
     }

   if(InpBlockIfForeignPosition && ForeignPositionExists())
     {
      DeleteOurPendingOrders();
      return;
     }

   int best=BestArmedCandidateIndex();
   ulong existing_ticket=0;
   double existing_price=0.0;
   bool have_existing=FindOurSellLimit(existing_ticket,existing_price);

   if(best<0)
     {
      if(have_existing) DeleteOurPendingOrders();
      return;
     }

   double entry=NormalizePriceToTick(candidates[best].level);
   double sl=NormalizePriceToTick(entry+(InpStopATR*candidates[best].atr));
   double tp=NormalizePriceToTick(entry-(InpTargetATR*candidates[best].atr));

   if(have_existing && PriceMatches(existing_price,entry))
      return;

   if(have_existing)
      DeleteOurPendingOrders();

   double min_stop=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   if((sl-entry)<min_stop || (entry-tp)<min_stop)
     {
      Log("Broker minimum stop distance is larger than the backtested SL/TP; setup skipped rather than altering rules.");
      return;
     }

   double volume=VolumeForRisk(entry,sl);
   if(volume<=0.0)
     {
      Log("Calculated volume is below broker minimum or risk inputs are invalid; no order placed.");
      return;
     }

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);

   string comment="EVE FSR M5 SELL";
   bool ok=trade.SellLimit(volume,entry,_Symbol,sl,tp,ORDER_TIME_GTC,0,comment);
   if(!ok)
     {
      Log(StringFormat("SellLimit failed level=%.*f vol=%.2f ret=%u %s",
                       (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),entry,volume,
                       trade.ResultRetcode(),trade.ResultRetcodeDescription()));
      return;
     }

   Log(StringFormat("SELL LIMIT placed: entry=%.*f SL=%.*f TP=%.*f lots=%.2f ATR=%.3f",
                    (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),entry,
                    (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),sl,
                    (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),tp,volume,candidates[best].atr));
  }

//+------------------------------------------------------------------+
//| Position timeout                                                 |
//+------------------------------------------------------------------+
void ManageOpenPosition()
  {
   ulong ticket=0;
   datetime opened=0;
   if(!FindOurPosition(ticket,opened)) return;

   DeleteOurPendingOrders();
   if(InpMaximumHoldMinutes<=0) return;

   if((TimeCurrent()-opened)>=(InpMaximumHoldMinutes*60))
     {
      trade.SetExpertMagicNumber(InpMagicNumber);
      trade.SetDeviationInPoints(InpSlippagePoints);
      if(trade.PositionClose(ticket))
         Log(StringFormat("Position %I64u closed at %d-minute research timeout",ticket,InpMaximumHoldMinutes));
      else
         Log(StringFormat("Timeout close failed ticket=%I64u ret=%u %s",ticket,trade.ResultRetcode(),trade.ResultRetcodeDescription()));
     }
  }

//+------------------------------------------------------------------+
//| Chart status                                                     |
//+------------------------------------------------------------------+
void DrawStatus()
  {
   if(!InpShowChartStatus)
     {
      Comment("");
      return;
     }

   ulong order_ticket=0;
   double order_price=0.0;
   bool pending=FindOurSellLimit(order_ticket,order_price);

   int armed=0;
   for(int i=0;i<candidate_count;i++)
      if(!candidates[i].invalid && candidates[i].armed) armed++;

   string s="EVE FRESH SWING RETEST — XAU/USD M5\n";
   s+="SELL ONLY | 0.75-1.50 ATR departure\n";
   s+=StringFormat("SL %.2f ATR | TP %.2f ATR | RR %.2f\n",InpStopATR,InpTargetATR,InpTargetATR/InpStopATR);
   s+=StringFormat("Candidates: %d | Armed: %d\n",candidate_count,armed);
   s+=StringFormat("Traded today: %s\n",traded_today?"YES":"NO");
   if(pending)
      s+=StringFormat("Pending SELL LIMIT: %.*f",(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),order_price);
   else
      s+="Pending SELL LIMIT: none";
   Comment(s);
  }

//+------------------------------------------------------------------+
//| Lifecycle                                                        |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(!IsGoldSymbol())
     {
      Print("[EVE FSR] This EA is for XAU/USD / GOLD symbols only. Current symbol=",_Symbol);
      return INIT_FAILED;
     }

   if(InpSwingLeftBars!=2 || InpSwingRightBars!=2)
     {
      Print("[EVE FSR] Research version requires exactly 2 left and 2 right swing bars.");
      return INIT_PARAMETERS_INCORRECT;
     }

   if(InpMinimumDepartureATR<=0.0 || InpMaximumDepartureATR<=InpMinimumDepartureATR ||
      InpStopATR<=0.0 || InpTargetATR<=0.0 || InpMaximumFilledTradesPerDay<1 ||
      InpDayResetHourServer<0 || InpDayResetHourServer>23)
      return INIT_PARAMETERS_INCORRECT;

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);

   cached_day_key=TradingDayKey(TimeCurrent());
   traded_today=HistoryShowsFilledSellToday();
   last_m5_open=iTime(_Symbol,PERIOD_M5,0);

   RebuildCandidatesFromHistory();
   UpdateCandidatesFromTick();
   EnsureCorrectPendingOrder();
   DrawStatus();

   if(_Period!=PERIOD_M5)
      Log("EA can run from this chart, but strategy calculations are locked to M5.");

   Log("Initialized. SELL-only fresh swing-high first-retest strategy active.");
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   Comment("");
  }

void OnTick()
  {
   RefreshDayState();
   ManageOpenPosition();

   datetime current=iTime(_Symbol,PERIOD_M5,0);
   if(current>0 && current!=last_m5_open)
     {
      last_m5_open=current;
      DetectNewestConfirmedSwing();
     }

   UpdateCandidatesFromTick();
   EnsureCorrectPendingOrder();
   DrawStatus();
  }

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(trans.type!=TRADE_TRANSACTION_DEAL_ADD || trans.deal==0)
      return;
   if(!HistoryDealSelect(trans.deal))
      return;
   if(HistoryDealGetString(trans.deal,DEAL_SYMBOL)!=_Symbol)
      return;
   if((long)HistoryDealGetInteger(trans.deal,DEAL_MAGIC)!=InpMagicNumber)
      return;

   ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(trans.deal,DEAL_ENTRY);
   ENUM_DEAL_TYPE type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(trans.deal,DEAL_TYPE);
   if(entry==DEAL_ENTRY_IN && type==DEAL_TYPE_SELL)
     {
      traded_today=true;
      DeleteOurPendingOrders();
      for(int i=0;i<candidate_count;i++) candidates[i].invalid=true;
      CompactCandidates();
      Log(StringFormat("SELL filled deal=%I64u. Daily trade allowance consumed.",trans.deal));
     }
  }
//+------------------------------------------------------------------+
