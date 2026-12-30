# NotchCrypto — live crypto prices in your MacBook notch

A macOS menu-bar/notch app (Swift + SwiftUI + AppKit) inspired by Screen Charm / Notch Buddy:
a black panel grows out of the notch showing the crypto market at a glance, and expands
on hover/click into a full dashboard.

![NotchCrypto expanded](docs/screenshot.png)

## What you see

**Collapsed (in the notch)** — your two chosen main coins' prices + 24h change
either side of the camera (the camera physically covers the middle on notch
Macs; defaults BTC left / ETH right, changeable in Settings → Main Coins)
On non-notch displays a live sparkline + Fear & Greed pill fill the middle.

**Expanded (700 × 588, flush with the top edge)**
- Header: ⌂ title, Live/Demo pill, refresh, collapse
- 3 × 2 widget grid (mirrors the reference layout):
  - **Market Cap** — total cap, 24h change, streak bars
  - **Bitcoin** — price, 24h %, ATH, BTC dominance bar
  - **Market Health** — rings: Fear & Greed / Breadth / BTC dominance
  - **Week Trend** — BTC 7d sparkline chart
  - **Ethereum** — price, 24h/7d, volume bars
  - **Fear & Greed** — big index value + semicircular gauge
- **Top Coins** — rank, coin avatar, name, market cap, sparkline, price, 24h %,
  star to pin to the watchlist; search filters instantly and also searches live
  across *every* CoinGecko-listed coin (not just the loaded top 250), so obscure
  coins are findable and openable too
- Bottom pill toolbar (like the reference): Home · Markets · Watchlist · Analysis · Settings

**Coin detail** (click any coin) — large area chart with 24H/7D/30D/1Y ranges,
market cap / volume / circulating / ATH stat tiles, a composite **Signal score**,
and **Analysis**: momentum, RSI(14), volatility, trend slope. Plus a 24h range
position bar and distance-from-ATH card.

**Analysis tab** — market breadth, best/worst performers, 7-day momentum bars,
sentiment gauge, dominance rings, and a 24h heatmap of all coins.

**Settings** — currency (USD/EUR/GBP), full-sync interval (30/60/120s), appearance
(Dark / Light / System — light theme switches the whole panel, including the menu-bar
popover), main coins (choose which coins track either side of the notch — quick-pick
the top 10 or browse/search every listed coin), hover-to-expand toggle,
“flash on tick” toggle (disable the green/red
price-flash animation; realtime prices themselves keep updating), live feed status,
keyboard shortcuts.

## Behaviour

- Hover the notch → expands · move away / `Esc` → collapses · click toggles
- Click away in another app → collapses
- Menu-bar `₿` icon → expand/collapse, refresh, BTC/ETH quick prices, quit
- Works on notch MacBooks (panel widens around the camera) and plain displays
  (top-centre pill on the main screen), across all Spaces and full-screen apps
- Watchlist + preferences persist across launches
- `LSUIElement` agent app: no Dock icon

## Data — realtime

Prices **stream in realtime** over websocket (no API key):
- **Primary:** Binance combined trade streams (`btcusdt@trade`, …) — every trade tick,
  buffered and flushed to the UI ~4×/sec. Prices flash green/red as they move,
  sparklines grow live, and the header shows “Live · Binance” with a pulsing dot and a
  per-second “Updated Xs ago” counter.
- **Fallback:** if Binance is unreachable, the feed automatically switches to the
  Coinbase Exchange ticker websocket, then reconnects with exponential backoff.
- **Full sync** every 30/60/120s (Settings): CoinGecko markets + global stats
  (market cap, dominance), Alternative.me Fear & Greed, Binance 24h ticker stats,
  and per-coin `market_chart` history for detail ranges.

If every feed is unreachable, a realistic demo snapshot is shown and labelled
“Demo” — the panel is never blank. EUR/GBP display converts USD ticks at a fixed rate.

Debug hook: `--qa-ticklog=<file>` appends every applied tick (timestamp, coin, price, direction).

## Build & run

Requires Xcode 16+ / macOS 14+.

```sh
./build.sh            # Release build → ./NotchCrypto.app (ad-hoc signed)
open ./NotchCrypto.app
```

Or open `NotchCrypto.xcodeproj` in Xcode and press Run.

## Project structure

```
NotchCrypto/
  NotchCryptoApp.swift      App entry, menu-bar extra, QA hooks
  PanelController.swift     NSPanel at the notch, geometry, click-away/Esc
  NotchState.swift          Observable state: data, tabs, watchlist, refresh loop
  DesignSystem.swift        Colours, card chrome, formatting
  Analysis.swift            RSI / momentum / volatility / signal score
  Models/CryptoModels.swift Coin, GlobalMarket, FearGreed (+ tolerant decoding)
  Services/CryptoService.swift  CoinGecko + Fear&Greed + Binance REST, demo snapshot
  Services/RealtimeService.swift Websocket supervision: Binance trades → Coinbase fallback, reconnect backoff
  Views/
    RootView.swift          Collapsed ↔ expanded morph, hover expand/collapse
    CollapsedView.swift     Notch strip (BTC | spark+sentiment | ETH)
    WidgetCards.swift       The six dashboard widgets
    CoinViews.swift         Coin rows + detail page (chart, stats, analysis)
    DashboardView.swift     Header, tabs (Home/Markets/Watchlist/Analysis/Settings)
    Charts.swift            Smooth sparklines, area chart, bars, rings, gauge
```

Hidden QA hooks (used for design screenshot checks):
`--qa-expanded`, `--qa-tab=<Tab>`, `--qa-detail=<coin-id>`, `--qa-quit-after=<seconds>`.

*Not financial advice.*

## License

[MIT](LICENSE) — see [LICENSE](LICENSE) for details.
