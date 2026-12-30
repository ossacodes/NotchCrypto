import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: PanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let sharedState = NotchState.shared
        let c = PanelController(state: sharedState)
        controller = c

        // QA hooks (hidden): --qa-expanded --qa-detail=bitcoin --qa-tab=analysis --qa-quit-after=8 --qa-theme=light|dark|system --qa-search=turbo --qa-main-left=solana --qa-main-right=dogecoin
        let args = ProcessInfo.processInfo.arguments
        if let arg = args.first(where: { $0.hasPrefix("--qa-main-left=") }) {
            sharedState.mainLeftId = String(arg.dropFirst("--qa-main-left=".count))
        }
        if let arg = args.first(where: { $0.hasPrefix("--qa-main-right=") }) {
            sharedState.mainRightId = String(arg.dropFirst("--qa-main-right=".count))
        }
        if let searchArg = args.first(where: { $0.hasPrefix("--qa-search=") }) {
            sharedState.searchText = String(searchArg.dropFirst("--qa-search=".count))
        }
        if let themeArg = args.first(where: { $0.hasPrefix("--qa-theme=") }) {
            let raw = String(themeArg.dropFirst("--qa-theme=".count)).lowercased()
            if let theme = AppTheme(rawValue: raw.capitalized) { sharedState.appTheme = theme }
        }
        if args.contains("--qa-expanded") {
            sharedState.isExpanded = true
        }
        if let tabArg = args.first(where: { $0.hasPrefix("--qa-tab=") }) {
            let raw = String(tabArg.dropFirst("--qa-tab=".count))
            if let tab = NotchTab(rawValue: raw) { sharedState.tab = tab }
            sharedState.isExpanded = true
        }
        if let detailArg = args.first(where: { $0.hasPrefix("--qa-detail=") }) {
            let id = String(detailArg.dropFirst("--qa-detail=".count))
            if let coin = sharedState.coins.first(where: { $0.id == id }) {
                sharedState.selectedCoinId = coin.id
                sharedState.detailSeries = coin.sparkline
            } else {
                // Coin outside the loaded top 250 (e.g. a remote search hit):
                // fetch it by id and open it through the normal select path.
                let cur = sharedState.currency
                Task {
                    if let coin = await CryptoService.fetchCoinsByIds([id], currency: cur)?.first {
                        sharedState.selectCoin(coin)
                    }
                }
            }
            sharedState.isExpanded = true
        }
        if let quitArg = args.first(where: { $0.hasPrefix("--qa-quit-after=") }),
           let secs = Double(quitArg.dropFirst("--qa-quit-after=".count)) {
            DispatchQueue.main.asyncAfter(deadline: .now() + secs) {
                NSApp.terminate(nil)
            }
        }

        c.show()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct NotchCryptoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state = NotchState.shared

    var body: some Scene {
        Settings {
            EmptyView()
        }

        MenuBarExtra {
            MenuBarContent(state: state, delegate: delegate)
        } label: {
            Label("NotchCrypto", systemImage: "bitcoinsign.circle")
                .environmentObject(state)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarContent: View {
    @ObservedObject var state: NotchState
    var delegate: AppDelegate

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(DS.orange).frame(width: 26, height: 26)
                    Text("₿").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("NotchCrypto").font(.system(size: 13, weight: .bold)).foregroundStyle(DS.textPrimary)
                    Text(state.snapshot.isLive ? "Live · \(Fmt.relativeTime(state.snapshot.updatedAt))" : "Demo data")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(DS.textSecondary)
                }
                Spacer()
            }

            if let mainLeft = state.mainLeft, let mainRight = state.mainRight {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(mainLeft.upperSymbol) \(Fmt.compactPrice(mainLeft.currentPrice, currency: state.currency))")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(DS.textPrimary)
                        Text(Fmt.percent(mainLeft.priceChange24h) + " 24h")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(DS.changeColor(mainLeft.priceChange24h))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(mainRight.upperSymbol) \(Fmt.compactPrice(mainRight.currentPrice, currency: state.currency))")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(DS.textPrimary)
                        Text(Fmt.percent(mainRight.priceChange24h) + " 24h")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(DS.changeColor(mainRight.priceChange24h))
                    }
                }
                .padding(10)
                .background(DS.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack(spacing: 8) {
                Button {
                    delegate.controller?.toggle()
                } label: {
                    Label(state.isExpanded ? "Collapse notch" : "Expand notch", systemImage: "rectangle.topthird.inset.filled")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(DS.textPrimary)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(DS.fillStrong).clipShape(Capsule())

                Button {
                    Task { await state.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(DS.textPrimary)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(DS.fillStrong).clipShape(Capsule())

                Spacer()

                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Image(systemName: "power").font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(DS.textPrimary.opacity(0.8))
                .help("Quit NotchCrypto")
            }
            Text("Hover the notch to expand · Esc to collapse")
                .font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.textTertiary)
        }
        .padding(14)
        .frame(width: 280)
        .background(DS.panel)
        .preferredColorScheme(state.appTheme.colorScheme)
    }
}
