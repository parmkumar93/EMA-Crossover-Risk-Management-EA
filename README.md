# EMA-Crossover-Risk-Management-EA
EMA Crossover Expert Advisor with 30/50 EMA signals, adaptive stop loss, risk-based lot sizing, 1:50/1:100/1:2000 leverage options, 1:3 risk-reward, consecutive loss protection, trading session filters, and live performance statistics.



# MT5 EMA Crossover Risk Management EA

**MetaTrader 5 Expert Advisor | EMA Trend Following | Adaptive Risk Management**

## Overview

The EMA Crossover Risk Management EA is a MetaTrader 5 Expert Advisor designed to trade financial markets using Exponential Moving Average (EMA) crossover signals.

The EA identifies bullish and bearish crossovers between a fast EMA and a slow EMA, then executes trades after the crossover is confirmed on a completed candle.

It includes adaptive Stop Loss calculation, risk-based lot sizing, configurable leverage options, Reward-to-Risk settings, trading session controls, consecutive loss protection, and a live performance panel.

The EA is designed for strategy testing, automated trading research, and risk management experimentation.

## Features

- EMA Crossover Trading Strategy
- Configurable Fast and Slow EMA periods
- Bullish and Bearish crossover detection
- Trade execution after candle close confirmation
- Adaptive Stop Loss calculation
- Risk-based lot size calculation
- Configurable invested capital
- Leverage options: 1:50, 1:100, and 1:2000
- Adjustable risk per trade
- Adjustable reward percentage
- Fixed TP/SL trading mode
- Cross-to-Cross trading mode
- Exit on opposite EMA crossover
- Maximum consecutive loss protection
- Trading delay after consecutive losses
- Configurable trading session
- Internal balance and trade statistics
- Live chart information panel
- Win rate and trade performance monitoring
- Broker minimum lot and maximum lot consideration
- Margin availability checks

## Trading Strategy

### EMA Crossover Logic

The EA uses two Exponential Moving Averages:

- Fast EMA
- Slow EMA

A bullish signal occurs when the Fast EMA crosses above the Slow EMA.

A bearish signal occurs when the Fast EMA crosses below the Slow EMA.

The crossover is detected using completed candles rather than relying on an unfinished candle.

### Buy Entry

A BUY signal is generated when:

- The Fast EMA was below or equal to the Slow EMA on the previous completed comparison candle.
- The Fast EMA moves above the Slow EMA.
- The crossover is confirmed on a completed candle.
- Trading is enabled and within the configured trading hours.

### Sell Entry

A SELL signal is generated when:

- The Fast EMA was above or equal to the Slow EMA on the previous completed comparison candle.
- The Fast EMA moves below the Slow EMA.
- The crossover is confirmed on a completed candle.
- Trading is enabled and within the configured trading hours.

### Exit Conditions

The EA supports two trading modes.

**1. Fixed TP/SL Mode**

Trades can close through:

- Stop Loss
- Take Profit
- Opposite EMA crossover

**2. Cross-to-Cross Mode**

When Reward Percent is set to `0`, the EA operates in Cross-to-Cross mode.

In this mode:

- No Take Profit is placed.
- Trades are closed when an opposite EMA crossover is detected.
- Stop Loss remains active.

## Adaptive Stop Loss

The EA calculates Stop Loss distance according to the instrument's price level and broker stop requirements.

The calculation considers:

- Broker minimum stop level
- Entry price
- Instrument price category

The source code applies a minimum distance based on the instrument price:

- High-value instruments above 1000: at least 0.5% of entry price
- Medium-value instruments above 100: at least 1% of entry price
- Lower-value instruments: at least 2% of entry price

The final SL distance is also influenced by the broker's minimum stop-level requirements.

## Risk Management

The EA provides configurable risk management settings.

### Risk Per Trade

The target risk amount is calculated using:

`Invested Money × Risk Percent / 100`

The lot size calculation considers:

- Target risk amount
- Stop Loss distance
- Tick value
- Tick size
- Contract size
- Selected leverage
- Broker volume limits
- Available account margin

The EA compares margin-based and Stop Loss-based lot calculations and uses the smaller calculated volume.

A final margin check attempts to keep required margin within 50% of available free margin.

**Important:** Actual trade risk may differ from the configured risk because of broker minimum lot sizes, volume rounding, margin limitations, slippage, and instrument specifications.

## Consecutive Loss Protection

The EA tracks consecutive losing trades.

When the configured maximum consecutive loss count is reached:

- Trading is disabled.
- A configurable delay period begins.
- The EA displays the delay status on the chart.
- Consecutive loss count is reset when the delay ends.
- Trading can resume after the delay period.

This feature is designed to help reduce repeated trading during unfavorable market conditions.

## Trading Session Filter

The EA allows users to configure:

- Trading Start Time
- Trading Stop Time

Default session:

- Start: 02:00
- Stop: 23:00

The trading session is evaluated using the broker's server time.

## Default Settings

| Parameter | Default |
|---|---:|
| Invested Money | $100 |
| Leverage | 1:50 |
| Risk Per Trade | 1% |
| Reward Per Trade | 3% |
| Fast EMA | 30 |
| Slow EMA | 50 |
| Maximum Consecutive Losses | 3 |
| Trading Delay | 2 Hours |
| Trading Start Time | 02:00 |
| Trading Stop Time | 23:00 |
| Magic Number | 13515 |

These are the EA's source-code defaults, not recommended settings for every market or account.

## Internal Balance Tracking

The EA maintains an internal balance starting from the configured Invested Money.

When trades close, the EA updates its internal balance using the recorded trading result, including profit, swap, and commission.

If the internal balance reaches zero or below, trading is disabled until the next configured trading session reset.

**Note:** The internal balance is an EA tracking value. It is not the same as the live MT5 account balance.

The current source code calculates trade risk using the original Invested Money input rather than automatically increasing risk based on the accumulated internal balance. Therefore, this version should not be considered a fully dynamic balance-compounding EA.

## Performance Panel

The EA displays an on-chart panel containing:

- Invested Money
- Current Internal Balance
- Total Trades
- Won Trades
- Losing Trades
- Consecutive Losses
- Win Percentage
- Losing Percentage
- Win Ratio
- Trading Status

The panel also displays whether trading is active, delayed, or disabled.

## Installation

1. Download the MQ5 source file from this repository.
2. Open MetaTrader 5.
3. Click `File → Open Data Folder`.
4. Navigate to `MQL5 → Experts`.
5. Copy the MQ5 file into the Experts folder.
6. Open MetaEditor.
7. Compile the EA.
8. Return to MetaTrader 5.
9. Refresh the Expert Advisors list.
10. Attach the EA to your preferred chart.
11. Configure the input parameters.
12. Enable Algo Trading.

## Backtesting

Before using this EA on a live account:

- Backtest using the MT5 Strategy Tester.
- Test different EMA periods.
- Evaluate performance across different market conditions.
- Check the effect of spreads, commissions, and slippage.
- Verify lot sizing for different instrument specifications.
- Test the EA on demo accounts.
- Review drawdown and consecutive loss behavior.

Results may vary depending on broker conditions, symbol specifications, timeframe, and market volatility.

## Files Included

- `aloted money compuding 5 (2).mq5` - EA source code
- `aloted money compuding 5 (2).ex5` - Compiled EA file

## Community Testing & Feedback

Feel free to download, test, and backtest this EA. If you find any bugs, weaknesses, performance issues, or areas for improvement, please share your feedback in the GitHub Issues or Discussions section.

The original MQ5 source code is included, so developers are welcome to review the logic and suggest improvements. If you make any modifications or optimizations, please share your ideas or submit a pull request with details of the changes.

I welcome constructive feedback, strategy improvements, risk management suggestions, and real backtesting results to help make this EA better.

**Please note:** This EA is experimental and has not been independently verified as profitable. Always test on a demo account before live trading.

## Developer & Contact

**Developer:** Parm Kumar

**GitHub:** https://github.com/parmkumar93

**Website:** https://mytradingkit.com

**Email:** PARMKUMAR93@GMAIL.COM

## Disclaimer

This Expert Advisor is provided for educational, research, and testing purposes.

Forex and CFD trading involve substantial financial risk. Automated strategies can experience losses, drawdowns, execution errors, and unexpected market behavior.

Past backtesting or demo performance does not guarantee future results.

Use this EA at your own risk. Always conduct independent testing and apply appropriate risk management before considering live trading.



MT5-EMA-Crossover-Risk-Management-EA/
├── README.md
├── aloted money compuding 5 (2).mq5
└── aloted money compuding 5 (2).ex5






