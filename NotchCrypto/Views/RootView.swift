import SwiftUI
import AppKit

/// Root of the panel. The AppKit window is sized by PanelController;
/// this view morphs between the collapsed notch strip and the dashboard.
struct RootView: View {
    @EnvironmentObject var state: NotchState
    @ObservedObject var geometry: PanelGeometry
    @State private var hoverTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            panelShape
            content
        }
        .frame(width: geometry.visualSize.width, height: geometry.visualSize.height)
        .onHover { hovering in
            hoverTask?.cancel()
            if hovering {
                guard state.hoverToExpand else { return }
                hoverTask = Task {
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    guard !Task.isCancelled else { return }
                    await MainActor.run { state.expand() }
                }
            } else {
                guard state.hoverToExpand else { return }
                // Don't collapse while the user is interacting with a field/button:
                // a short grace period mirrors NotchBuddy-style apps.
                hoverTask = Task {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        if state.searchText.isEmpty && state.selectedCoin == nil {
                            state.collapse()
                        }
                    }
                }
            }
        }
        .onTapGesture {
            if !state.isExpanded { state.expand() }
        }
        .onChange(of: state.isExpanded) { expanded in
            geometry.resize(expanded: expanded)
        }
        .onKeyPress(.escape) {
            if state.isExpanded { state.collapse() }
            return .handled
        }
    }

    @ViewBuilder
    private var content: some View {
        if state.isExpanded {
            DashboardView()
                .frame(width: geometry.visualSize.width, height: geometry.visualSize.height, alignment: .top)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        } else {
            CollapsedView(hasNotch: geometry.hasNotch)
                .frame(width: geometry.visualSize.width, height: geometry.visualSize.height)
                .transition(.opacity)
        }
    }

    private var corner: CGFloat {
        state.isExpanded ? DS.panelRadius : min(geometry.visualSize.height - 6, 20)
    }

    // Flush with the top edge (merges into the notch / menu bar),
    // fully rounded only at the bottom — like the reference panel.
    private var panelPath: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: corner,
                               bottomTrailingRadius: corner, topTrailingRadius: 0,
                               style: .continuous)
    }

    private var panelShape: some View {
        panelPath
            .fill(
                LinearGradient(colors: [Color(red: 0.030, green: 0.030, blue: 0.036),
                                        DS.panel],
                               startPoint: .top, endPoint: .bottom))
            .overlay(
                panelPath
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            )
            .panelShadow()
    }
}
