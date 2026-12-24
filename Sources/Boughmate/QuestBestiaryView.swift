import SwiftUI

/// How the monsters line up in the field while nobody is at work: in one row, or in two and
/// smaller where the page is narrow. They stand where the fights were, so the page grows no taller.
struct BestiaryLayout: Equatable {
    let columns: Int
    let cell: CGFloat
    /// Points for each pixel.
    let unit: CGFloat

    static let titleHeight: CGFloat = 18
    static let countHeight: CGFloat = 14
    private static let widest = CGFloat(Foe.allCases.map(\.art.width).max() ?? 1)
    private static let tallest = CGFloat(Foe.allCases.map(\.art.rows.count).max() ?? 1)

    /// Nil where not even the smallest would fit.
    init?(width: CGFloat) {
        let kinds = Foe.allCases.count, room = width - QuestLayout.campWidth - 2 * Self.margin
        columns = room / CGFloat(kinds) >= Self.widest * 1.5 + 4 ? kinds : (kinds + 1) / 2
        cell = room / CGFloat(columns)
        let rows = (kinds + columns - 1) / columns, height = QuestLayout.height - QuestLayout.horizon - Self.titleHeight - 8
        let widest = Self.widest, tallest = Self.tallest, space = cell
        guard let unit = [2, 1.5, 1].first(where: { unit in
            widest * unit + 4 <= space && CGFloat(rows) * (tallest * unit + Self.countHeight) <= height
        }) else { return nil }
        self.unit = unit
    }

    static let margin: CGFloat = 8
    var rows: [[Foe]] {
        stride(from: 0, to: Foe.allCases.count, by: columns).map { Array(Foe.allCases[$0..<min($0 + columns, Foe.allCases.count)]) }
    }
    var rowHeight: CGFloat { Self.tallest * unit + Self.countHeight }
}

/// Every kind of monster: those beaten in colour with how often, the others as dark shapes to find.
struct BestiaryView: View {
    let bestiary: QuestBestiary
    let layout: BestiaryLayout
    let language: SettingsLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(language.text("怪物圖鑑")).font(.system(size: 12, weight: .semibold, design: .rounded))
                Text(verbatim: "\(bestiary.found)/\(Foe.allCases.count)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(NotchQuestView.tint)
            }
            .padding(.leading, 8)
            .frame(height: BestiaryLayout.titleHeight)
            .accessibilityElement(children: .combine)
            ForEach(layout.rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(row, id: \.self) { monster($0).frame(width: layout.cell, height: layout.rowHeight, alignment: .bottom) }
                }
            }
        }
        .shadow(color: .black.opacity(0.6), radius: 1.5)
    }

    private func monster(_ foe: Foe) -> some View {
        let count = bestiary.count(foe)
        let words = [language.text(foe.name), count > 0 ? language.format("打敗 %d 次", count) : language.text("還沒打敗過")].joined(separator: " · ")
        return VStack(spacing: 0) {
            PixelSprite(art: count > 0 ? foe.art : foe.art.silhouette, unit: layout.unit)
            Text(verbatim: count > 0 ? "×\(count)" : " ")
                .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(height: BestiaryLayout.countHeight)
        }
        .contentShape(Rectangle())
        .help(words)
        .accessibilityElement()
        .accessibilityLabel(words)
    }
}

private extension PixelArt {
    var silhouette: PixelArt { PixelArt(rows: rows, colors: colors.mapValues { _ in Color(red: 0.03, green: 0.06, blue: 0.08).opacity(0.75) }) }
}
