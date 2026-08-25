# EVE Fresh Swing Retest — XAU/USD M5

## Status

Research EA created from the historical XAU/USD reaction study. This is **SELL only** because the mirrored BUY side was less robust year by year.

Source file:

`bots/EVE_FreshSwingRetest_XAUUSD_M5.mq5`

The EA is self-contained. Trading does not depend on Railway, Netlify, Supabase, Twelve Data, or any external API once it is running inside MetaTrader 5.

## Locked strategy logic

1. Work from M5 candles only.
2. Confirm a swing high only after two M5 candles have closed to its right.
3. The swing is a strict local high versus the two candles before and two candles after it.
4. ATR is **SMA(14) of True Range**, matching the EVE historical research fabric. The EA deliberately does not use MT5's Wilder-smoothed `iATR`.
5. Price must move at least `0.75 ATR` below the confirmed swing high.
6. If price moves more than `1.50 ATR` below the swing before the first retest, cancel the setup.
7. Once qualified, place a `SELL LIMIT` at the exact swing-high price.
8. Stop loss = `0.50 ATR` above entry.
9. Take profit = `0.75 ATR` below entry.
10. Reward/risk = `1.5R`.
11. Maximum one filled SELL trade per trading day.
12. Swing candidate expires after 24 hours.
13. Any open strategy position is closed after 120 minutes if SL/TP has not already resolved it.
14. If price returns to the swing before the minimum departure is achieved, that first retest is considered consumed and the candidate is discarded.
15. If a first retest occurs while the EA did not have its pending order at that candidate, the EA does not chase the move.

## Risk sizing

Default:

- `InpRiskAmountAccountCurrency = 5.00`
- `InpFixedLots = 0.00`

With fixed lots at zero, the EA calculates volume from the 0.50 ATR stop so the planned loss is approximately the requested amount in the MT5 account currency, subject to the broker's minimum lot and lot step.

For a fixed lot size, set `InpFixedLots` above zero. Fixed lots override risk-amount sizing.

## Historical research result behind this candidate

The simpler causal SELL version tested on the EVE XAU/USD M5 archive produced:

- 1,877 trades
- 52.4% winners
- +583R gross
- +0.311R average expectancy per trade
- Profit factor 1.65
- Maximum historical drawdown 22.5R
- Longest losing streak 8 trades
- 66 of 78 trading months profitable (84.6%)

Year-by-year gross research result:

| Year | Trades | Win rate | Total R | PF |
| --- | ---: | ---: | ---: | ---: |
| 2020 | 225 | 56.4% | +92.5R | 1.94 |
| 2021 | 274 | 50.4% | +71.0R | 1.52 |
| 2022 | 278 | 56.5% | +114.5R | 1.95 |
| 2023 | 275 | 52.4% | +85.0R | 1.65 |
| 2024 | 271 | 44.6% | +31.5R | 1.21 |
| 2025 | 317 | 45.1% | +40.5R | 1.23 |
| 2026 | 237 | 65.0% | +148.0R | 2.78 |

Artificial cost stress applied in research:

- gross: +583.0R
- 0.02 ATR cost per trade: +507.9R
- 0.05 ATR cost per trade: +395.3R
- 0.10 ATR cost per trade: +207.6R

These are historical research results, not a promise of future returns.

## Important validation gate

The source has been code-reviewed for the intended state machine, but **do not call it compiled or MT5-validated until MetaEditor compiles it successfully and the official Strategy Tester runs it on real ticks**.

Use the existing repository tool:

`Run-MT5-Backtest-Proof.ps1`

Recommended first proof:

- EA: `bots/EVE_FreshSwingRetest_XAUUSD_M5.mq5`
- Symbol: the broker's exact gold symbol (`XAUUSD`, `XAUUSD.a`, `GOLD`, etc.)
- Timeframe: M5
- Model: Every tick based on real ticks
- Start with a short demo range, then expand after compilation/testing succeeds.

The proof script already refuses stale EX5 reuse and requires an explicit `0 errors` compiler result before launching the Strategy Tester.

## Live safety

First deployment should be demo-only. Do not attach the EA to a funded account until:

1. MetaEditor returns zero compile errors.
2. Real-tick MT5 Strategy Tester reproduces sensible order behaviour.
3. Pending orders visibly cancel when departure exceeds 1.50 ATR.
4. Only one filled SELL is possible per day.
5. Broker-specific gold tick value, stop distance, volume step and symbol suffix are verified.
6. Forward demo trading confirms fills, spread and slippage are acceptable.
