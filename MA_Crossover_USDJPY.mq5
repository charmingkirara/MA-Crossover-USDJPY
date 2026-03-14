#property copyright "Breakout EA v6"
#property version   "6.00"

// USDJPY H4 ブレイクアウト戦略
// バックテスト結果: PF1.52, +15.52USD, DD0.14%
// 最適パラメータ: BreakoutPeriod=10, SL=150, TP=450, ADX_Min=25

input int      BreakoutPeriod = 10;   // ブレイクアウト期間
input double   LotSize        = 0.01; // ロットサイズ
input int      StopLoss       = 150;  // ストップロス
input int      TakeProfit     = 450;  // テイクプロフィット
input int      ADX_Period     = 14;   // ADX期間
input double   ADX_Min        = 25.0; // ADX最小値
input int      MaxSpread      = 50;   // 最大スプレッド
input int      StartHour      = 3;    // 取引開始時間
input int      EndHour        = 20;   // 取引終了時間
input double   MaxDailyLoss   = 40.0; // 1日最大損失
input int      MA200_Period   = 200;  // MA200期間

int      adx_handle;
int      ma200_handle;
double   dailyLoss = 0;
datetime lastDay   = 0;
datetime lastBar   = 0;

int OnInit()
{
   adx_handle   = iADX(_Symbol, PERIOD_CURRENT, ADX_Period);
   ma200_handle = iMA(_Symbol, PERIOD_CURRENT, MA200_Period, 0, MODE_SMA, PRICE_CLOSE);
   if(adx_handle==INVALID_HANDLE || ma200_handle==INVALID_HANDLE)
   { Print("初期化失敗"); return INIT_FAILED; }
   Print("Breakout EA v6.00 起動");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   IndicatorRelease(adx_handle);
   IndicatorRelease(ma200_handle);
}

bool HasPosition()
{
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetSymbol(i) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == 20250202)
         return true;
   }
   return false;
}

void OnTick()
{
   datetime currentBar = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(currentBar == lastBar) return;
   lastBar = currentBar;

   datetime today = StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
   if(today != lastDay) { dailyLoss = 0; lastDay = today; }
   if(dailyLoss >= MaxDailyLoss) return;

   MqlDateTime ts;
   TimeToStruct(TimeCurrent(), ts);
   if(ts.hour < StartHour || ts.hour >= EndHour) return;
   if((int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > MaxSpread) return;
   if(HasPosition()) return;

   double adx[1], ma200[1];
   if(CopyBuffer(adx_handle,   0, 0, 1, adx)   < 1) return;
   if(CopyBuffer(ma200_handle, 0, 0, 1, ma200) < 1) return;

   double highArr[], lowArr[];
   if(CopyHigh(_Symbol, PERIOD_CURRENT, 1, BreakoutPeriod, highArr) < BreakoutPeriod) return;
   if(CopyLow (_Symbol, PERIOD_CURRENT, 1, BreakoutPeriod, lowArr)  < BreakoutPeriod) return;

   double highestHigh = highArr[ArrayMaximum(highArr)];
   double lowestLow   = lowArr[ArrayMinimum(lowArr)];
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   bool upTrend   = (bid > ma200[0]);
   bool downTrend = (bid < ma200[0]);
   bool trendOK   = (adx[0] >= ADX_Min);

   if(ask > highestHigh && upTrend && trendOK)
      OpenOrder(ORDER_TYPE_BUY);
   else if(bid < lowestLow && downTrend && trendOK)
      OpenOrder(ORDER_TYPE_SELL);
}

void OpenOrder(ENUM_ORDER_TYPE type)
{
   MqlTradeRequest req = {};
   MqlTradeResult  res = {};
   double price  = (type==ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol,SYMBOL_ASK)
                                           : SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double point  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   int    dir    = (type==ORDER_TYPE_BUY) ? 1 : -1;
   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.volume       = LotSize;
   req.type         = type;
   req.price        = price;
   req.sl           = NormalizeDouble(price - dir*StopLoss  *point, digits);
   req.tp           = NormalizeDouble(price + dir*TakeProfit*point, digits);
   req.deviation    = 10;
   req.magic        = 20250202;
   req.type_filling = ORDER_FILLING_IOC;
   req.comment      = (type==ORDER_TYPE_BUY) ? "Break_Buy_v6" : "Break_Sell_v6";
   if(!OrderSend(req, res)) Print("注文失敗: ", res.retcode);
   else Print("注文成功: ticket=", res.order);
}

void OnTradeTransaction(const MqlTradeTransaction& trans,
                        const MqlTradeRequest& request,
                        const MqlTradeResult& result)
{
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
      if(HistoryDealSelect(trans.deal))
      {
         double p = HistoryDealGetDouble(trans.deal, DEAL_PROFIT);
         if(p < 0) dailyLoss += MathAbs(p);
      }
}
