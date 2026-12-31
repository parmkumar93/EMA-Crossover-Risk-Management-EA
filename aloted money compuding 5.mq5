//+------------------------------------------------------------------+
//|                                       EMA Cross Bot EA.mq5      |
//|                                  Copyright 2024, TradingBot627   |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024, TradingBot627"
#property link      "https://www.mql5.com"
#property version   "9.00"
#property description "EMA Cross Bot - FIXED: Proper P&L Tracking with Realistic Trading"

//--- Input parameters
input group "=== CAPITAL MANAGEMENT ==="
input double   InpInvestedMoney = 100.0;        // INVESTED MONEY $
input int      InpLeverage = 50;                // LEVERAGE (50, 100, 2000)
input double   InpRiskPercent = 2.0;            // RISK PER TRADE % (increased from 0.1)
input double   InpRewardPercent = 6.0;          // REWARD PER TRADE % (0 = Cross-to-Cross Mode)

input group "=== RISK CONTROLS ==="
input int      InpMaxStopLoss = 3;              // MAX STOP LOSS (consecutive losses)
input int      InpDelayTradingHours = 2;        // DELAY TRADING Hours (after max losses)
input int      InpMinBarsBetweenSignals = 5;    // MIN BARS between signals (prevent rapid fire)

input group "=== STRATEGY SETTINGS ==="
input int      InpFastEMA = 21;                 // FAST EMA (changed for better signals)
input int      InpSlowEMA = 50;                 // SLOW EMA
input string   InpStartTime = "02:00";          // Start Trading Time
input string   InpStopTime = "23:00";           // Stop Trading Time
input int      InpMagicNumber = 13515;          // MAGIC NUMBER

//--- Global variables
int g_fastEMAHandle;
int g_slowEMAHandle;
double g_fastEMABuffer[];
double g_slowEMABuffer[];
datetime g_lastBarTime;
datetime g_startTime;
datetime g_stopTime;
datetime g_lastSignalTime;

//--- Enhanced trade statistics with risk controls
struct TradeStats
{
    double investedMoney;
    double currentBalance;
    double totalProfit;
    double totalLoss;
    int totalTrades;
    int wonTrades;
    int losingTrades;
    int consecutiveLosses;
    double wonPercent;
    double losingPercent;
    double winRatio;
    bool tradingEnabled;
    datetime nextTradingTime;
    datetime delayEndTime;
    bool inDelayPeriod;
    string lastDisableReason;
};

TradeStats g_stats;

//--- Panel variables
string g_panelObjects[] = {
    "EA_Panel_Background",
    "EA_Panel_Title",
    "EA_Panel_InvestedMoney",
    "EA_Panel_CurrentBalance",
    "EA_Panel_TotalTrades", 
    "EA_Panel_WonTrades",
    "EA_Panel_LosingTrades",
    "EA_Panel_ConsecutiveLosses",
    "EA_Panel_WonPercent",
    "EA_Panel_LosingPercent",
    "EA_Panel_WinRatio",
    "EA_Panel_TotalProfit",
    "EA_Panel_Status"
};

//--- EMA cross detection
bool g_lastCrossWasBuy = false;
bool g_crossDetected = false;
datetime g_crossCandleTime = 0;
bool g_waitingForCandleClose = false;

//--- Cross-to-Cross mode tracking
bool g_crossToCrossMode = false;
bool g_hasOpenTrade = false;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    // Validate inputs
    if(InpLeverage != 50 && InpLeverage != 100 && InpLeverage != 2000)
    {
        Print("Error: Invalid leverage. Use 50, 100, or 2000");
        return INIT_PARAMETERS_INCORRECT;
    }
    
    if(InpFastEMA >= InpSlowEMA)
    {
        Print("Error: Fast EMA must be less than Slow EMA");
        return INIT_PARAMETERS_INCORRECT;
    }
    
    if(InpMaxStopLoss <= 0)
    {
        Print("Error: MAX STOP LOSS must be greater than 0");
        return INIT_PARAMETERS_INCORRECT;
    }
    
    if(InpDelayTradingHours <= 0)
    {
        Print("Error: DELAY TRADING Hours must be greater than 0");
        return INIT_PARAMETERS_INCORRECT;
    }
    
    if(InpInvestedMoney <= 0)
    {
        Print("Error: INVESTED MONEY must be greater than 0");
        return INIT_PARAMETERS_INCORRECT;
    }
    
    // Check for Cross-to-Cross mode
    g_crossToCrossMode = (InpRewardPercent == 0.0);
    
    // Initialize indicators
    g_fastEMAHandle = iMA(_Symbol, PERIOD_CURRENT, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
    g_slowEMAHandle = iMA(_Symbol, PERIOD_CURRENT, InpSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
    
    if(g_fastEMAHandle == INVALID_HANDLE || g_slowEMAHandle == INVALID_HANDLE)
    {
        Print("Error creating EMA indicators");
        return INIT_FAILED;
    }
    
    // Set arrays as series
    ArraySetAsSeries(g_fastEMABuffer, true);
    ArraySetAsSeries(g_slowEMABuffer, true);
    
    // Parse trading times
    if(!ParseTradingTimes())
    {
        Print("Error parsing trading times");
        return INIT_PARAMETERS_INCORRECT;
    }
    
    // Initialize statistics
    g_stats.investedMoney = InpInvestedMoney;
    g_stats.currentBalance = InpInvestedMoney;
    g_stats.totalProfit = 0.0;
    g_stats.totalLoss = 0.0;
    g_stats.totalTrades = 0;
    g_stats.wonTrades = 0;
    g_stats.losingTrades = 0;
    g_stats.consecutiveLosses = 0;
    g_stats.wonPercent = 0.0;
    g_stats.losingPercent = 0.0;
    g_stats.winRatio = 0.0;
    g_stats.tradingEnabled = true;
    g_stats.nextTradingTime = 0;
    g_stats.delayEndTime = 0;
    g_stats.inDelayPeriod = false;
    g_stats.lastDisableReason = "";
    
    g_lastSignalTime = 0;
    
    // Create visual panel
    CreatePanel();
    UpdatePanel();
    
    // Print symbol information for debugging
    Print("=== SYMBOL INFORMATION ===");
    Print("Symbol: ", _Symbol);
    Print("Min Volume: ", SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN));
    Print("Max Volume: ", SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX));
    Print("Volume Step: ", SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
    Print("Contract Size: ", SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE));
    Print("Tick Value: ", SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE));
    Print("Tick Size: ", SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE));
    Print("Stops Level: ", SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL));
    int filling = (int)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
    Print("Filling Modes: ", filling, " (1=FOK, 2=IOC, 4=Return)");
    Print("=========================");
    
    Print("=== EMA Cross Bot Initialized ===");
    Print("Symbol: ", _Symbol);
    Print("Fast EMA: ", InpFastEMA, " | Slow EMA: ", InpSlowEMA);
    Print("Invested Money: $", InpInvestedMoney);
    Print("Risk per trade: $", (InpInvestedMoney * InpRiskPercent / 100.0), " (", InpRiskPercent, "% of invested money)");
    Print("Min bars between signals: ", InpMinBarsBetweenSignals);
    Print("Max consecutive losses: ", InpMaxStopLoss);
    Print("Delay after max losses: ", InpDelayTradingHours, " hours");
    if(g_crossToCrossMode)
    {
        Print("MODE: Cross-to-Cross (No TP, exits on opposite signal)");
    }
    else
    {
        Print("MODE: Fixed TP/SL (Reward: $", (InpInvestedMoney * InpRewardPercent / 100.0), " - ", InpRewardPercent, "% of invested money)");
        Print("NOTE: In Fixed TP/SL mode, trades close at TP/SL AND on opposite EMA crossovers");
    }
    Print("================================");
    
    return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    // Release indicators
    if(g_fastEMAHandle != INVALID_HANDLE)
        IndicatorRelease(g_fastEMAHandle);
    if(g_slowEMAHandle != INVALID_HANDLE)
        IndicatorRelease(g_slowEMAHandle);
    
    // Remove panel objects
    DeletePanel();
    
    Print("=== FINAL STATISTICS ===");
    Print("Total Trades: ", g_stats.totalTrades);
    Print("Won Trades: ", g_stats.wonTrades, " (", g_stats.wonPercent, "%)");
    Print("Lost Trades: ", g_stats.losingTrades, " (", g_stats.losingPercent, "%)");
    Print("Total Profit: $", g_stats.totalProfit);
    Print("Total Loss: $", g_stats.totalLoss);
    Print("Net P&L: $", (g_stats.totalProfit + g_stats.totalLoss));
    Print("Final Balance: $", g_stats.currentBalance);
    Print("========================");
    
    Print("EMA Cross Bot deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    // Check if trading is disabled due to balance loss or delay period
    if(!g_stats.tradingEnabled || g_stats.inDelayPeriod)
    {
        CheckForTradingResumption();
        return;
    }
    
    // Check if new bar formed
    if(!IsNewBar()) 
        return;
    
    // Check trading time
    if(!IsWithinTradingTime())
        return;
    
    // Update indicators
    if(!UpdateIndicators())
        return;
    
    // Update trade status
    UpdateTradeStatus();
    
    // Check for EMA crossover
    CheckEMACrossover();
    
    // Execute trade if crossover candle closed
    if(g_waitingForCandleClose && HasCandleClosed())
    {
        ExecuteCrossoverTrade();
        g_waitingForCandleClose = false;
        g_crossDetected = false;
    }
}

//+------------------------------------------------------------------+
//| Check if enough time passed since last signal                   |
//+------------------------------------------------------------------+
bool IsMinTimeBetweenSignals()
{
    datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 1);
    datetime minNextSignalTime = g_lastSignalTime + (InpMinBarsBetweenSignals * PeriodSeconds(PERIOD_CURRENT));
    
    return (currentBarTime >= minNextSignalTime);
}

//+------------------------------------------------------------------+
//| Check if trading should resume                                   |
//+------------------------------------------------------------------+
void CheckForTradingResumption()
{
    datetime currentTime = TimeCurrent();
    
    // Check delay period first
    if(g_stats.inDelayPeriod && g_stats.delayEndTime > 0)
    {
        if(currentTime >= g_stats.delayEndTime)
        {
            // End delay period
            g_stats.inDelayPeriod = false;
            g_stats.delayEndTime = 0;
            g_stats.consecutiveLosses = 0; // Reset consecutive losses
            g_stats.tradingEnabled = true;
            
            Print("=== DELAY PERIOD ENDED ===");
            Print("Time: ", TimeToString(currentTime));
            Print("Consecutive losses reset to 0");
            Print("Trading resumed");
            Print("=========================");
            
            UpdatePanel();
            return;
        }
    }
    
    // Check daily reset for balance depletion
    if(!g_stats.tradingEnabled && g_stats.nextTradingTime > 0)
    {
        if(currentTime >= g_stats.nextTradingTime)
        {
            // Reset for new trading session
            g_stats.tradingEnabled = true;
            g_stats.currentBalance = g_stats.investedMoney; // Reset balance to invested money
            g_stats.consecutiveLosses = 0; // Reset consecutive losses
            g_stats.nextTradingTime = 0;
            g_stats.inDelayPeriod = false;
            g_stats.delayEndTime = 0;
            g_stats.lastDisableReason = "";
            
            Print("=== DAILY TRADING RESET ===");
            Print("Time: ", TimeToString(currentTime));
            Print("Balance reset to: $", g_stats.currentBalance);
            Print("Consecutive losses reset to 0");
            Print("==========================");
            
            UpdatePanel();
        }
    }
}

//+------------------------------------------------------------------+
//| Update trade status                                              |
//+------------------------------------------------------------------+
void UpdateTradeStatus()
{
    g_hasOpenTrade = false;
    
    // Check for open positions
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(PositionSelectByTicket(ticket))
        {
            if(PositionGetString(POSITION_SYMBOL) == _Symbol && 
               PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
            {
                g_hasOpenTrade = true;
                break;
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Check for new bar                                               |
//+------------------------------------------------------------------+
bool IsNewBar()
{
    datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
    if(currentBarTime != g_lastBarTime)
    {
        g_lastBarTime = currentBarTime;
        return true;
    }
    return false;
}

//+------------------------------------------------------------------+
//| Parse trading times                                              |
//+------------------------------------------------------------------+
bool ParseTradingTimes()
{
    string startParts[];
    string stopParts[];
    
    if(StringSplit(InpStartTime, ':', startParts) != 2 ||
       StringSplit(InpStopTime, ':', stopParts) != 2)
    {
        return false;
    }
    
    int startHour = (int)StringToInteger(startParts[0]);
    int startMin = (int)StringToInteger(startParts[1]);
    int stopHour = (int)StringToInteger(stopParts[0]);
    int stopMin = (int)StringToInteger(stopParts[1]);
    
    // Validate time ranges
    if(startHour < 0 || startHour > 23 || stopHour < 0 || stopHour > 23 ||
       startMin < 0 || startMin > 59 || stopMin < 0 || stopMin > 59)
    {
        return false;
    }
    
    MqlDateTime timeStruct = {};
    TimeCurrent(timeStruct);
    
    timeStruct.hour = startHour;
    timeStruct.min = startMin;
    timeStruct.sec = 0;
    g_startTime = StructToTime(timeStruct);
    
    timeStruct.hour = stopHour;
    timeStruct.min = stopMin;
    g_stopTime = StructToTime(timeStruct);
    
    return true;
}

//+------------------------------------------------------------------+
//| Check if within trading time                                    |
//+------------------------------------------------------------------+
bool IsWithinTradingTime()
{
    MqlDateTime currentTime = {};
    TimeCurrent(currentTime);
    
    MqlDateTime startTime = {};
    MqlDateTime stopTime = {};
    TimeToStruct(g_startTime, startTime);
    TimeToStruct(g_stopTime, stopTime);
    
    int currentMinutes = currentTime.hour * 60 + currentTime.min;
    int startMinutes = startTime.hour * 60 + startTime.min;
    int stopMinutes = stopTime.hour * 60 + stopTime.min;
    
    if(startMinutes <= stopMinutes)
    {
        return (currentMinutes >= startMinutes && currentMinutes <= stopMinutes);
    }
    else
    {
        return (currentMinutes >= startMinutes || currentMinutes <= stopMinutes);
    }
}

//+------------------------------------------------------------------+
//| Update indicators                                                |
//+------------------------------------------------------------------+
bool UpdateIndicators()
{
    if(CopyBuffer(g_fastEMAHandle, 0, 0, 3, g_fastEMABuffer) < 3 ||
       CopyBuffer(g_slowEMAHandle, 0, 0, 3, g_slowEMABuffer) < 3)
    {
        Print("Error copying EMA buffers");
        return false;
    }
    return true;
}

//+------------------------------------------------------------------+
//| Check for EMA crossover                                         |
//+------------------------------------------------------------------+
void CheckEMACrossover()
{
    // Current and previous EMA values (completed bars)
    double fastEMA_1 = g_fastEMABuffer[1];  // Previous completed bar
    double fastEMA_2 = g_fastEMABuffer[2];  // Bar before that
    double slowEMA_1 = g_slowEMABuffer[1];  // Previous completed bar
    double slowEMA_2 = g_slowEMABuffer[2];  // Bar before that
    
    bool bullishCross = (fastEMA_2 <= slowEMA_2 && fastEMA_1 > slowEMA_1);
    bool bearishCross = (fastEMA_2 >= slowEMA_2 && fastEMA_1 < slowEMA_1);
    
    // BOTH MODES: Close opposite trades on crossover
    if(g_hasOpenTrade)
    {
        if(bullishCross && !g_lastCrossWasBuy)
        {
            Print("Bearish to Bullish crossover - Closing Sell trade (Mode: ", g_crossToCrossMode ? "C2C" : "TP/SL", ")");
            CloseAllPositions();
            g_hasOpenTrade = false;
        }
        else if(bearishCross && g_lastCrossWasBuy)
        {
            Print("Bullish to Bearish crossover - Closing Buy trade (Mode: ", g_crossToCrossMode ? "C2C" : "TP/SL", ")");
            CloseAllPositions();
            g_hasOpenTrade = false;
        }
    }
    
    // Check for new crossover signals with minimum time filter
    if((bullishCross || bearishCross) && IsMinTimeBetweenSignals())
    {
        if(bullishCross)
        {
            if(!g_waitingForCandleClose && !g_hasOpenTrade)
            {
                g_crossDetected = true;
                g_lastCrossWasBuy = true;
                g_crossCandleTime = iTime(_Symbol, PERIOD_CURRENT, 1);
                g_waitingForCandleClose = true;
                g_lastSignalTime = g_crossCandleTime;
                Print("Bullish EMA crossover detected. Signal time: ", TimeToString(g_crossCandleTime));
            }
        }
        else if(bearishCross)
        {
            if(!g_waitingForCandleClose && !g_hasOpenTrade)
            {
                g_crossDetected = true;
                g_lastCrossWasBuy = false;
                g_crossCandleTime = iTime(_Symbol, PERIOD_CURRENT, 1);
                g_waitingForCandleClose = true;
                g_lastSignalTime = g_crossCandleTime;
                Print("Bearish EMA crossover detected. Signal time: ", TimeToString(g_crossCandleTime));
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Check if crossover candle has closed                           |
//+------------------------------------------------------------------+
bool HasCandleClosed()
{
    return true; // Crossover was detected on completed bar
}

//+------------------------------------------------------------------+
//| Execute crossover trade                                          |
//+------------------------------------------------------------------+
void ExecuteCrossoverTrade()
{
    // Check if balance allows trading
    if(g_stats.currentBalance <= 0)
    {
        DisableTrading("Balance depleted");
        return;
    }
    
    Print("Executing crossover trade. Direction: ", g_lastCrossWasBuy ? "BUY" : "SELL");
    
    // Open new position based on crossover direction
    if(g_lastCrossWasBuy)
    {
        OpenTrade(ORDER_TYPE_BUY);
    }
    else
    {
        OpenTrade(ORDER_TYPE_SELL);
    }
}

//+------------------------------------------------------------------+
//| Disable trading and set appropriate resume time                 |
//+------------------------------------------------------------------+
void DisableTrading(string reason)
{
    g_stats.tradingEnabled = false;
    g_stats.lastDisableReason = reason;
    
    if(reason == "Max consecutive losses")
    {
        // Set delay period
        g_stats.inDelayPeriod = true;
        g_stats.delayEndTime = TimeCurrent() + (InpDelayTradingHours * 3600); // Convert hours to seconds
        
        Print("=== TRADING DISABLED ===");
        Print("Reason: ", reason, " (", g_stats.consecutiveLosses, " losses)");
        Print("Delay until: ", TimeToString(g_stats.delayEndTime));
        Print("========================");
    }
    else if(reason == "Balance depleted")
    {
        // Calculate next trading time (next occurrence of start time)
        MqlDateTime currentTime = {};
        TimeCurrent(currentTime);
        
        MqlDateTime nextTradingTime = currentTime;
        MqlDateTime startTime = {};
        TimeToStruct(g_startTime, startTime);
        
        nextTradingTime.hour = startTime.hour;
        nextTradingTime.min = startTime.min;
        nextTradingTime.sec = 0;
        
        // If current time is past today's start time, set for next day
        datetime todayStartTime = StructToTime(nextTradingTime);
        if(TimeCurrent() >= todayStartTime)
        {
            nextTradingTime.day += 1;
        }
        
        g_stats.nextTradingTime = StructToTime(nextTradingTime);
        
        Print("=== TRADING DISABLED ===");
        Print("Reason: ", reason, " ($", g_stats.currentBalance, ")");
        Print("Next trading time: ", TimeToString(g_stats.nextTradingTime));
        Print("========================");
    }
    
    UpdatePanel();
}

//+------------------------------------------------------------------+
//| Get appropriate filling mode for the symbol                     |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING GetSupportedFillingMode()
{
    int filling = (int)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
    
    // Check filling modes in order of preference
    if((filling & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
        return ORDER_FILLING_FOK;
    else if((filling & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
        return ORDER_FILLING_IOC;
    else
        return ORDER_FILLING_RETURN;
}

//+------------------------------------------------------------------+
//| Calculate optimal lot size for meaningful P&L                   |
//+------------------------------------------------------------------+
double CalculateOptimalLotSize(double entryPrice, double slPrice)
{
    // Calculate risk amount in dollars
    double riskDollars = g_stats.investedMoney * (InpRiskPercent / 100.0);
    
    // Calculate SL distance in price
    double slDistance = MathAbs(entryPrice - slPrice);
    
    if(slDistance <= 0)
    {
        Print("Error: Invalid SL distance: ", slDistance);
        return 0.01; // Use minimum lot
    }
    
    // Get symbol specifications
    double contractSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
    double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
    double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
    
    if(contractSize <= 0 || tickValue <= 0 || tickSize <= 0)
    {
        Print("Error: Invalid symbol specifications");
        return 0.01;
    }
    
    // Calculate lot size for exact risk amount
    double slDistanceInTicks = slDistance / tickSize;
    double dollarsLossPerLot = slDistanceInTicks * tickValue;
    double calculatedLot = riskDollars / dollarsLossPerLot;
    
    // Apply broker limits
    double minLot = MathMax(0.01, SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN));
    double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
    double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
    
    if(stepLot <= 0) stepLot = 0.01;
    
    calculatedLot = MathMax(calculatedLot, minLot);
    calculatedLot = MathMin(calculatedLot, maxLot);
    calculatedLot = NormalizeDouble(MathRound(calculatedLot / stepLot) * stepLot, 8);
    
    // Ensure minimum lot for meaningful trades
    if(calculatedLot < minLot)
    {
        calculatedLot = minLot;
        Print("Using minimum lot size for meaningful P&L: ", calculatedLot);
    }
    
    // Final margin check
    double marginPerLot = (contractSize * entryPrice) / InpLeverage;
    double finalMarginRequired = marginPerLot * calculatedLot;
    double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
    
    if(finalMarginRequired > freeMargin * 0.8)
    {
        calculatedLot = (freeMargin * 0.8) / marginPerLot;
        calculatedLot = MathMax(calculatedLot, minLot);
        calculatedLot = NormalizeDouble(MathRound(calculatedLot / stepLot) * stepLot, 8);
        Print("Lot size reduced due to insufficient margin. New lot: ", calculatedLot);
    }
    
    // Calculate actual expected P&L
    double expectedRisk = (slDistanceInTicks * tickValue) * calculatedLot;
    
    Print("=== OPTIMAL LOT CALCULATION ===");
    Print("Target Risk: $", riskDollars, " (", InpRiskPercent, "%)");
    Print("SL Distance: ", slDistance, " (", slDistanceInTicks, " ticks)");
    Print("$ Loss per 1 lot: $", dollarsLossPerLot);
    Print("Calculated lot: ", calculatedLot);
    Print("Expected risk: $", expectedRisk);
    Print("Margin required: $", finalMarginRequired);
    Print("==============================");
    
    return calculatedLot;
}

//+------------------------------------------------------------------+
//| Calculate meaningful SL distance for Bitcoin                    |
//+------------------------------------------------------------------+
double CalculateMeaningfulSLDistance(double entryPrice)
{
    // Get minimum stop level requirement
    double minStopLevel = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * SymbolInfoDouble(_Symbol, SYMBOL_POINT);
    
    // For Bitcoin, use larger percentage for meaningful moves
    double slDistance = 0;
    
    if(entryPrice > 50000) // Bitcoin-level prices
    {
        slDistance = entryPrice * 0.03; // 3% for meaningful Bitcoin moves
    }
    else if(entryPrice > 10000) // High-value instruments
    {
        slDistance = entryPrice * 0.02; // 2% for high-value
    }
    else if(entryPrice > 1000) // Medium-value
    {
        slDistance = entryPrice * 0.015; // 1.5% for medium-value
    }
    else // Low-value
    {
        slDistance = entryPrice * 0.02; // 2% for low-value
    }
    
    // Ensure minimum stop level
    slDistance = MathMax(slDistance, minStopLevel * 3);
    
    Print("=== MEANINGFUL SL CALCULATION ===");
    Print("Entry Price: ", entryPrice);
    Print("Min Stop Level: ", minStopLevel);
    Print("Calculated SL Distance: ", slDistance, " (", (slDistance/entryPrice)*100, "%)");
    Print("=================================");
    
    return slDistance;
}

//+------------------------------------------------------------------+
//| Open new trade with meaningful P&L potential                    |
//+------------------------------------------------------------------+
void OpenTrade(ENUM_ORDER_TYPE orderType)
{
    double entryPrice = (orderType == ORDER_TYPE_BUY) ? 
                       SymbolInfoDouble(_Symbol, SYMBOL_ASK) : 
                       SymbolInfoDouble(_Symbol, SYMBOL_BID);
    
    // Calculate meaningful SL distance
    double slDistance = CalculateMeaningfulSLDistance(entryPrice);
    
    // Calculate SL and TP prices
    double sl = 0;
    double tp = 0;
    
    if(orderType == ORDER_TYPE_BUY)
    {
        sl = entryPrice - slDistance;
        if(!g_crossToCrossMode && InpRewardPercent > 0)
        {
            double rewardRatio = InpRewardPercent / InpRiskPercent;
            tp = entryPrice + (slDistance * rewardRatio);
        }
    }
    else
    {
        sl = entryPrice + slDistance;
        if(!g_crossToCrossMode && InpRewardPercent > 0)
        {
            double rewardRatio = InpRewardPercent / InpRiskPercent;
            tp = entryPrice - (slDistance * rewardRatio);
        }
    }
    
    // Calculate optimal lot size
    double lotSize = CalculateOptimalLotSize(entryPrice, sl);
    
    if(lotSize <= 0)
    {
        Print("Error: Invalid lot size calculated: ", lotSize);
        return;
    }
    
    // Get supported filling mode
    ENUM_ORDER_TYPE_FILLING fillingMode = GetSupportedFillingMode();
    
    // Execute trade
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = lotSize;
    request.type = orderType;
    request.price = entryPrice;
    request.sl = sl;
    
    // Set TP only if not in Cross-to-Cross mode
    if(!g_crossToCrossMode && tp > 0)
    {
        request.tp = tp;
    }
    
    request.magic = InpMagicNumber;
    request.comment = g_crossToCrossMode ? "EMA Cross C2C" : "EMA Cross TP/SL";
    request.deviation = 50;
    request.type_filling = fillingMode;
    
    Print("=== TRADE EXECUTION ATTEMPT ===");
    Print("Filling Mode: ", EnumToString(fillingMode));
    Print("Volume: ", lotSize);
    Print("Entry: ", entryPrice);
    Print("SL: ", sl);
    if(!g_crossToCrossMode && tp > 0) Print("TP: ", tp);
    Print("==============================");
    
    if(OrderSend(request, result))
    {
        g_hasOpenTrade = true;
        
        double riskDollars = g_stats.investedMoney * (InpRiskPercent / 100.0);
        double rewardDollars = g_stats.investedMoney * (InpRewardPercent / 100.0);
        
        Print("=== TRADE OPENED SUCCESSFULLY ===");
        Print("Type: ", EnumToString(orderType));
        Print("Mode: ", g_crossToCrossMode ? "Cross-to-Cross" : "Fixed TP/SL + EMA Cross Exit");
        Print("Lot: ", lotSize);
        Print("Entry: ", entryPrice);
        Print("SL: ", sl, " (Distance: ", slDistance, " = ", (slDistance/entryPrice)*100, "%)");
        Print("Expected Risk: $", riskDollars, " (", InpRiskPercent, "% of $", g_stats.investedMoney, ")");
        if(!g_crossToCrossMode && tp > 0)
        {
            Print("TP: ", tp, " (Distance: ", MathAbs(tp-entryPrice), " = ", (MathAbs(tp-entryPrice)/entryPrice)*100, "%)");
            Print("Expected Reward: $", rewardDollars, " (", InpRewardPercent, "% of $", g_stats.investedMoney, ")");
        }
        Print("Exit Conditions: ", g_crossToCrossMode ? "Opposite EMA Cross ONLY" : "TP/SL OR Opposite EMA Cross");
        Print("Current Balance: $", g_stats.currentBalance);
        Print("Consecutive Losses: ", g_stats.consecutiveLosses);
        Print("Ticket: ", result.order);
        Print("================================");
    }
    else
    {
        Print("=== TRADE FAILED ===");
        Print("Error: ", result.retcode, " - ", result.comment);
        Print("Filling Mode Attempted: ", EnumToString(fillingMode));
        Print("Details - Symbol: ", _Symbol, " Volume: ", lotSize, " Price: ", entryPrice, " SL: ", sl, " TP: ", tp);
        
        // Try alternative filling modes if first attempt failed
        if(fillingMode != ORDER_FILLING_RETURN)
        {
            Print("Retrying with ORDER_FILLING_RETURN...");
            request.type_filling = ORDER_FILLING_RETURN;
            
            if(OrderSend(request, result))
            {
                g_hasOpenTrade = true;
                Print("=== TRADE OPENED (RETRY SUCCESS) ===");
                Print("Filling Mode Used: ORDER_FILLING_RETURN");
                Print("Ticket: ", result.order);
                Print("===================================");
            }
            else
            {
                Print("Retry also failed. Error: ", result.retcode, " - ", result.comment);
            }
        }
        Print("==================");
    }
}

//+------------------------------------------------------------------+
//| Close all positions                                             |
//+------------------------------------------------------------------+
void CloseAllPositions()
{
    int closed = 0;
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        ulong ticket = PositionGetTicket(i);
        if(PositionSelectByTicket(ticket))
        {
            if(PositionGetString(POSITION_SYMBOL) == _Symbol && 
               PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
            {
                MqlTradeRequest request = {};
                MqlTradeResult result = {};
                
                request.action = TRADE_ACTION_DEAL;
                request.symbol = _Symbol;
                request.position = ticket;
                request.volume = PositionGetDouble(POSITION_VOLUME);
                request.type = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 
                              ORDER_TYPE_SELL : ORDER_TYPE_BUY;
                request.price = (request.type == ORDER_TYPE_SELL) ? 
                               SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                               SymbolInfoDouble(_Symbol, SYMBOL_ASK);
                request.magic = InpMagicNumber;
                request.comment = "EMA Cross Close";
                request.deviation = 50;
                request.type_filling = GetSupportedFillingMode();
                
                if(OrderSend(request, result))
                {
                    double profit = PositionGetDouble(POSITION_PROFIT);
                    Print("Position closed by EMA crossover. Ticket: ", ticket, " Profit: $", profit);
                    closed++;
                }
                else
                {
                    // Try alternative filling mode for closing
                    request.type_filling = ORDER_FILLING_RETURN;
                    if(OrderSend(request, result))
                    {
                        double profit = PositionGetDouble(POSITION_PROFIT);
                        Print("Position closed (retry). Ticket: ", ticket, " Profit: $", profit);
                        closed++;
                    }
                }
            }
        }
    }
    
    if(closed > 0)
    {
        g_hasOpenTrade = false;
        Print("Closed ", closed, " position(s) due to EMA crossover");
    }
}

//+------------------------------------------------------------------+
//| Create visual panel                                             |
//+------------------------------------------------------------------+
void CreatePanel()
{
    int panelX = 20;
    int panelY = 50;
    int panelWidth = 320;
    int panelHeight = 280;
    
    // Background panel
    ObjectCreate(0, g_panelObjects[0], OBJ_RECTANGLE_LABEL, 0, 0, 0);
    ObjectSetInteger(0, g_panelObjects[0], OBJPROP_XDISTANCE, panelX);
    ObjectSetInteger(0, g_panelObjects[0], OBJPROP_YDISTANCE, panelY);
    ObjectSetInteger(0, g_panelObjects[0], OBJPROP_XSIZE, panelWidth);
    ObjectSetInteger(0, g_panelObjects[0], OBJPROP_YSIZE, panelHeight);
    ObjectSetInteger(0, g_panelObjects[0], OBJPROP_BGCOLOR, clrDarkSlateGray);
    ObjectSetInteger(0, g_panelObjects[0], OBJPROP_BORDER_TYPE, BORDER_FLAT);
    ObjectSetInteger(0, g_panelObjects[0], OBJPROP_CORNER, CORNER_LEFT_UPPER);
    
    // Title
    ObjectCreate(0, g_panelObjects[1], OBJ_LABEL, 0, 0, 0);
    ObjectSetInteger(0, g_panelObjects[1], OBJPROP_XDISTANCE, panelX + 10);
    ObjectSetInteger(0, g_panelObjects[1], OBJPROP_YDISTANCE, panelY + 10);
    ObjectSetInteger(0, g_panelObjects[1], OBJPROP_COLOR, clrWhite);
    ObjectSetInteger(0, g_panelObjects[1], OBJPROP_FONTSIZE, 12);
    ObjectSetString(0, g_panelObjects[1], OBJPROP_FONT, "Arial Bold");
    ObjectSetString(0, g_panelObjects[1], OBJPROP_TEXT, "EMA Cross Bot - " + _Symbol);
    
    // Create labels for statistics
    string labels[] = {
        "INVESTED MONEY $:",
        "CURRENT BALANCE $:",
        "TOTAL TRADES:",
        "WON TRADES:",
        "LOSING TRADES:",
        "CONSECUTIVE LOSSES:",
        "WON %:",
        "LOSING %:",
        "WIN RATIO %:",
        "TOTAL PROFIT $:",
        "STATUS:"
    };
    
    for(int i = 0; i < ArraySize(labels); i++)
    {
        ObjectCreate(0, g_panelObjects[i + 2], OBJ_LABEL, 0, 0, 0);
        ObjectSetInteger(0, g_panelObjects[i + 2], OBJPROP_XDISTANCE, panelX + 10);
        ObjectSetInteger(0, g_panelObjects[i + 2], OBJPROP_YDISTANCE, panelY + 35 + (i * 20));
        ObjectSetInteger(0, g_panelObjects[i + 2], OBJPROP_COLOR, clrLightGray);
        ObjectSetInteger(0, g_panelObjects[i + 2], OBJPROP_FONTSIZE, 9);
        ObjectSetString(0, g_panelObjects[i + 2], OBJPROP_FONT, "Arial");
        ObjectSetString(0, g_panelObjects[i + 2], OBJPROP_TEXT, labels[i]);
    }
}

//+------------------------------------------------------------------+
//| Update panel with current statistics                            |
//+------------------------------------------------------------------+
void UpdatePanel()
{
    // Calculate percentages
    if(g_stats.totalTrades > 0)
    {
        g_stats.wonPercent = (double)g_stats.wonTrades / g_stats.totalTrades * 100.0;
        g_stats.losingPercent = (double)g_stats.losingTrades / g_stats.totalTrades * 100.0;
        g_stats.winRatio = g_stats.wonPercent;
    }
    
    // Determine status
    string status = "";
    color statusColor = clrLightGray;
    
    if(g_stats.inDelayPeriod)
    {
        int remainingMinutes = (int)((g_stats.delayEndTime - TimeCurrent()) / 60);
        status = "DELAYED - " + IntegerToString(remainingMinutes) + " min left";
        statusColor = clrOrange;
    }
    else if(!g_stats.tradingEnabled)
    {
        status = "DISABLED - " + g_stats.lastDisableReason;
        statusColor = clrRed;
        if(g_stats.nextTradingTime > 0)
        {
            status += " (Resumes: " + TimeToString(g_stats.nextTradingTime, TIME_DATE|TIME_MINUTES) + ")";
        }
    }
    else if(g_crossToCrossMode)
    {
        status = "ACTIVE - Cross-to-Cross Mode";
        statusColor = clrLime;
    }
    else
    {
        status = "ACTIVE - TP/SL + EMA Exit Mode";
        statusColor = clrYellow;
    }
    
    // Calculate net profit
    double netProfit = g_stats.totalProfit + g_stats.totalLoss;
    
    // Update text values
    string values[] = {
        DoubleToString(g_stats.investedMoney, 2),
        DoubleToString(g_stats.currentBalance, 2),
        IntegerToString(g_stats.totalTrades),
        IntegerToString(g_stats.wonTrades),
        IntegerToString(g_stats.losingTrades),
        IntegerToString(g_stats.consecutiveLosses) + "/" + IntegerToString(InpMaxStopLoss),
        DoubleToString(g_stats.wonPercent, 1) + "%",
        DoubleToString(g_stats.losingPercent, 1) + "%",
        DoubleToString(g_stats.winRatio, 1) + "%",
        DoubleToString(netProfit, 2),
        status
    };
    
    // Color coding
    color colors[] = {
        clrLightGray,
        g_stats.currentBalance >= g_stats.investedMoney ? clrLime : clrRed,
        clrLightGray,
        clrLime,
        clrRed,
        g_stats.consecutiveLosses >= InpMaxStopLoss ? clrRed : (g_stats.consecutiveLosses >= InpMaxStopLoss - 1 ? clrOrange : clrLightGray),
        g_stats.winRatio >= 60 ? clrLime : (g_stats.winRatio >= 40 ? clrYellow : clrRed),
        clrRed,
        g_stats.winRatio >= 60 ? clrLime : (g_stats.winRatio >= 40 ? clrYellow : clrRed),
        netProfit >= 0 ? clrLime : clrRed,
        statusColor
    };
    
    for(int i = 0; i < ArraySize(values); i++)
    {
        string currentText = ObjectGetString(0, g_panelObjects[i + 2], OBJPROP_TEXT);
        string labelPart = StringSubstr(currentText, 0, StringFind(currentText, ":") + 1);
        string newText = labelPart + " " + values[i];
        ObjectSetString(0, g_panelObjects[i + 2], OBJPROP_TEXT, newText);
        ObjectSetInteger(0, g_panelObjects[i + 2], OBJPROP_COLOR, colors[i]);
    }
    
    ChartRedraw();
}

//+------------------------------------------------------------------+
//| Delete panel objects                                            |
//+------------------------------------------------------------------+
void DeletePanel()
{
    for(int i = 0; i < ArraySize(g_panelObjects); i++)
    {
        ObjectDelete(0, g_panelObjects[i]);
    }
    ChartRedraw();
}

//+------------------------------------------------------------------+
//| OnTrade function                                                 |
//+------------------------------------------------------------------+
void OnTrade()
{
    static int lastHistoryTotal = 0;
    
    HistorySelect(0, TimeCurrent());
    int currentHistoryTotal = HistoryDealsTotal();
    
    if(currentHistoryTotal > lastHistoryTotal)
    {
        for(int i = currentHistoryTotal - 1; i >= lastHistoryTotal; i--)
        {
            ulong dealTicket = HistoryDealGetTicket(i);
            if(HistoryDealSelect(dealTicket))
            {
                if(HistoryDealGetString(dealTicket, DEAL_SYMBOL) == _Symbol &&
                   HistoryDealGetInteger(dealTicket, DEAL_MAGIC) == InpMagicNumber &&
                   HistoryDealGetInteger(dealTicket, DEAL_ENTRY) == DEAL_ENTRY_OUT)
                {
                    double profit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT);
                    double swap = HistoryDealGetDouble(dealTicket, DEAL_SWAP);
                    double commission = HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);
                    double totalResult = profit + swap + commission;
                    
                    // Update balance
                    g_stats.currentBalance += totalResult;
                    
                    // Update profit/loss tracking
                    if(totalResult > 0)
                    {
                        g_stats.totalProfit += totalResult;
                    }
                    else
                    {
                        g_stats.totalLoss += totalResult;
                    }
                    
                    // Update statistics
                    g_stats.totalTrades++;
                    if(totalResult > 0)
                    {
                        g_stats.wonTrades++;
                        g_stats.consecutiveLosses = 0; // Reset consecutive losses on win
                    }
                    else
                    {
                        g_stats.losingTrades++;
                        g_stats.consecutiveLosses++; // Increment consecutive losses
                    }
                    
                    // Check for max consecutive losses
                    if(g_stats.consecutiveLosses >= InpMaxStopLoss)
                    {
                        DisableTrading("Max consecutive losses");
                    }
                    // Check if balance is depleted
                    else if(g_stats.currentBalance <= 0)
                    {
                        DisableTrading("Balance depleted");
                    }
                    
                    UpdatePanel();
                    
                    Print("=== TRADE COMPLETED ===");
                    Print("Profit: $", profit);
                    Print("Swap: $", swap);
                    Print("Commission: $", commission);
                    Print("Total Result: $", totalResult);
                    Print("Current Balance: $", g_stats.currentBalance);
                    Print("Total Profit: $", g_stats.totalProfit);
                    Print("Total Loss: $", g_stats.totalLoss);
                    Print("Net P&L: $", (g_stats.totalProfit + g_stats.totalLoss));
                    Print("Consecutive Losses: ", g_stats.consecutiveLosses, "/", InpMaxStopLoss);
                    Print("Win Rate: ", g_stats.winRatio, "%");
                    
                    if(g_stats.consecutiveLosses >= InpMaxStopLoss)
                    {
                        Print("MAX LOSSES REACHED - Trading delayed for ", InpDelayTradingHours, " hours");
                    }
                    else if(g_stats.currentBalance <= 0)
                    {
                        Print("BALANCE DEPLETED - Trading disabled until ", TimeToString(g_stats.nextTradingTime));
                    }
                    Print("======================");
                    
                    break;
                }
            }
        }
        lastHistoryTotal = currentHistoryTotal;
    }
}