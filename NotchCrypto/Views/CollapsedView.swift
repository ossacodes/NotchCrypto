import SwiftUI

/// Compact notch strip. On notch Macs the physical camera eats the middle,
/// so the left main coin lives left of the camera and the right main coin
/// right of it (chosen in Settings → Main Coins; defaults BTC / ETH); on
/// plain displays a live sparkline + sentiment dot fill the middle.
struct CollapsedView: View {
    @EnvironmentObject var state: NotchState
    var hasNotch: Bool = false
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 0) {
            // LEFT of camera: left main coin
            if let main = state.mainLeft {
                HStack(spacing: 6) {
                    CoinAvatar(coin: main, size: 19)
                    VStack(alignment: .leading, spacing: 0) {
                        FlashPriceText(text: Fmt.compactPrice(main.currentPrice, currency: state.currency),
                                       tickID: state.tickID[main.id] ?? 0,
                                       up: state.tickUp[main.id] ?? true, fontSize: 12.5)
                        Text(Fmt.percent(main.priceChange24h))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(DS.changeColor(main.priceChange24h))
                            .lineLimit(1)
                    }
                }
                .frame(width: 112, alignment: .leading)
            }

            Spacer(minLength: 6)

            // MIDDLE: only visible on non-notch displays (camera covers it otherwise)
            if !hasNotch {
                HStack(spacing: 8) {
                    if let main = state.mainLeft {
                        SparklineView(values: Array(main.sparkline.suffix(22)),
                                      color: DS.changeColor(main.priceChange24h),
                                      lineWidth: 1.5, showArea: false, showEndDot: true)
                            .frame(width: 58, height: 18)
                    }
                    FearDot(value: state.snapshot.fearGreed.value, pulse: pulse)
                }
            }

            Spacer(minLength: 6)

            // RIGHT of camera: right main coin
            if let main = state.mainRight {
                HStack(spacing: 6) {
                    CoinAvatar(coin: main, size: 19)
                    VStack(alignment: .leading, spacing: 0) {
                        FlashPriceText(text: Fmt.compactPrice(main.currentPrice, currency: state.currency),
                                       tickID: state.tickID[main.id] ?? 0,
                                       up: state.tickUp[main.id] ?? true, fontSize: 12.5)
                        Text(Fmt.percent(main.priceChange24h))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(DS.changeColor(main.priceChange24h))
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
                .foregroundStyle(DS.textPrimary.opacity(0.85))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(DS.inputBg)
        .clipShape(Capsule())
    }
}
