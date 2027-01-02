import SwiftUI

/// The servers that agents left running, as a circle left of the collapsed bar with how many there are.
/// It changes only after a scan or when a session begins or ends a turn. A click opens their page.
struct CompactDevServersButton: View {
    @ObservedObject var devServers: DevServers
    let language: SettingsLanguage
    let diameter: CGFloat
    let action: () -> Void

    /// A thinner bar has room for the icon only.
    private static let countDiameter: CGFloat = 24

    var body: some View {
        let count = devServers.forgotten.count, showsCount = diameter >= Self.countDiameter
        let tint = StatusTone.warning.tint, label = language.format("%d 個開發伺服器忘了關，打開列表", count)
        // Two digits share the width of one and the icon, both smaller, so that neither is cut.
        let iconSize = showsCount ? count < 10 ? 0.27 : 0.2 : 0.4, countSize = count < 10 ? 0.34 : 0.27
        Button(action: action) {
            ZStack {
                Circle().fill(tint.opacity(0.22))
                HStack(spacing: diameter * 0.03) {
                    Image(systemName: NotchTab.devServers.icon)
                        .font(.system(size: diameter * iconSize, weight: .semibold))
                    if showsCount {
                        Text(verbatim: "\(count)")
                            .font(.system(size: diameter * countSize, weight: .bold, design: .rounded).monospacedDigit())
                            .fixedSize()
                    }
                }
                .foregroundStyle(tint)
            }
            .compactCircle(diameter)
            .contentShape(Circle())
        }
        .buttonStyle(.press)
        .help(([label] + devServers.forgotten.map(describe)).joined(separator: "\n"))
        .accessibilityLabel(label)
    }

    /// "landing-page · vite · Agent 已結束"
    private func describe(_ server: DevServer) -> String {
        let hasEnded = if case .agent(_, .ended) = server.owner { true } else { false }
        return [server.project, server.tool, language.text(hasEnded ? "Agent 已結束" : "Agent 閒置")].joined(separator: " · ")
    }
}
