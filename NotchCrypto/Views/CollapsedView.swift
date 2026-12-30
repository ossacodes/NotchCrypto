import SwiftUI

/// Compact notch strip. On notch Macs the physical camera eats the middle,
/// so BTC lives left of the camera and ETH right of it; on plain displays
/// a live sparkline + sentiment dot fill the middle.
struct CollapsedView: View {
    @EnvironmentObject var state: NotchState
    var hasNotch: Bool = false
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 0) {
            // LEFT of camera: BTC
            if let btc = state.btc {
                HStack(spacing: 6) {
                    CoinAvatar(coin: btc, size: 19)
                    VStack(alignment: .leading, spacing: 0) {
                        FlashPriceText(text: Fmt.compactPrice(btc.currentPrice, currency: state.currency),
                                       tickID: state.tickID[btc.id] ?? 0,
                                       up: state.tickUp[btc.id] ?? true, fontSize: 12.5)
                        Text(Fmt.percent(btc.priceChange24h))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(DS.changeColor(btc.priceChange24h))
                            .lineLimit(1)
                    }
                }
                .frame(width: 112, alignment: .leading)
            }

            Spacer(minLength: 6)

            // MIDDLE: only visible on non-notch displays (camera covers it otherwise)
            if !hasNotch {
                HStack(spacing: 8) {
                    if let btc = state.btc {
                        SparklineView(values: Array(btc.sparkline.suffix(22)),
                                      color: DS.changeColor(btc.priceChange24h),
                                      lineWidth: 1.5, showArea: false, showEndDot: true)
                            .frame(width: 58, height: 18)
                    }
                    FearDot(value: state.snapshot.fearGreed.value, pulse: pulse)
                }
            }

            Spacer(minLength: 6)

            // RIGHT of camera: ETH
            if let eth = state.eth {
                HStack(spacing: 6) {
                    CoinAvatar(coin: eth, size: 19)
                    VStack(alignment: .leading, spacing: 0) {
                        FlashPriceText(text: Fmt.compactPrice(eth.currentPrice, currency: state.currency),
                                       tickID: state.tickID[eth.id] ?? 0,
                                       up: state.tickUp[eth.id] ?? true, fontSize: 12.5)
                        Text(Fmt.percent(eth.priceChange24h))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(DS.changeColor(eth.priceChange24h))
                            .lineLimit(1)
                    }
                }
                .frame(width: 104, alignment: .leading)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true } }
    }
}

private struct FearDot: View {
    var value: Int
    var pulse: Bool
    var body: some View {
        HStack(spacing: 3) {
            Circle()
                .fill(DS.green.opacity(pulse ? 1 : 0.45))
                .frame(width: 6, height: 6)
            Text("\(value)")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color.white.opacity(0.07))
        .clipShape(Capsule())
    }
}
