import SwiftUI

struct NotchSettingsView: View {
    @ObservedObject var controller: NotchController
    private enum SettingsAnchor {
        case statusSize
    }

    var body: some View {
        let category = controller.settingsCategory ?? .general
        HStack(spacing: 0) {
            List(SettingsCategory.allCases, selection: $controller.settingsCategory) { item in
                Label(tr(item.title), systemImage: item.icon)
                    .tag(item)
            }
            .listStyle(.sidebar)
            .frame(width: 162)
            .accessibilityLabel(tr("設定分類"))

            Divider()
            VStack(spacing: 0) {
                ScrollViewReader { scroll in
                    Form {
                        switch category {
                        case .general: generalSettings
                        case .notch: notchSettings
                        case .music: musicSettings
                        case .status: statusSettings
                        case .aiUsage: aiUsageSettings
                        case .pet: petSettings
                        case .notifications: notificationSettings
                        }
                    }
                    .formStyle(.grouped)
                    .id(category)
                    .task(id: category) {
                        guard category == .notch, controller.shouldRevealStatusSizeInSettings else { return }
                        await Task.yield()
                        guard !Task.isCancelled else { return }
                        scroll.scrollTo(SettingsAnchor.statusSize, anchor: .top)
                        controller.shouldRevealStatusSizeInSettings = false
                    }
                }

                if category == .notch {
                    Divider()
                    notchFooter
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .environment(\.locale, controller.settingsLanguage.locale)
    }

    @ViewBuilder
    private var generalSettings: some View {
        Section {
            Picker(tr("語言"), selection: $controller.settingsLanguage) {
                ForEach(SettingsLanguage.allCases) { language in
                    Text(verbatim: language.name).tag(language)
                }
            }
            let preferredMissing = controller.preferredDisplayID.map { preferred in
                !controller.displayOptions.contains(where: { $0.id == preferred })
            } ?? false
            Picker(tr("顯示螢幕"), selection: $controller.preferredDisplayID) {
                // Automatic names the screen it picked, so no separate row is needed.
                Text(controller.activeDisplayName.map { controller.settingsLanguage.format("自動（%@）", $0) } ?? tr("自動"))
                    .tag(nil as String?)
                ForEach(controller.displayOptions) { display in
                    Text(display.name).tag(Optional(display.id))
                }
                if preferredMissing, let preferred = controller.preferredDisplayID {
                    Text(tr("指定螢幕未連線")).tag(Optional(preferred))
                }
            }
            if preferredMissing, let current = controller.activeDisplayName {
                LabeledContent(tr("目前使用"), value: current)
            }
        }
        updateSettings
    }

    @ViewBuilder private var notificationSettings: some View {
        Section(tr("來源")) {
            Toggle(isOn: $controller.codexNoticesEnabled) { sourceToggleLabel("Codex", source: .codex) }
            Toggle(isOn: $controller.claudeNoticesEnabled) { sourceToggleLabel("Claude Code", source: .claude) }
        }
        Section(tr("橫幅")) {
            Toggle(tr("收到時自動展開"), isOn: $controller.automaticNoticeBanner)
            LabeledContent(tr("大小")) {
                HStack {
                    Slider(value: $controller.noticeSize, in: NotchController.noticeSizeRange, step: 1)
                        .accessibilityLabel(tr("通知大小"))
                        .accessibilityValue(points(controller.noticeSize))
                    measurement(points(controller.noticeSize))
                }
            }
            Picker(tr("動畫"), selection: Binding(
                get: { controller.noticeStyle },
                set: { style in
                    controller.noticeStyle = style
                    controller.previewNotice()
                }
            )) {
                ForEach(NoticeStyle.allCases, id: \.self) { style in
                    Text(tr(style.title)).tag(style)
                }
            }
            LabeledContent {
                Button(tr("測試通知")) { controller.previewNotice() }
                    .help(tr("隨機預覽批准或完成通知"))
            } label: {
                Text(tr("切換動畫時會自動預覽一次。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var petSettings: some View {
        Section {
            Toggle(tr("顯示寵物"), isOn: $controller.petEnabled)
            if let selected = controller.selectedPet {
                Picker(tr("角色"), selection: Binding(
                    get: { controller.selectedPet?.id ?? selected.id },
                    set: { controller.selectedPetID = $0 }
                )) {
                    ForEach(controller.petCatalog.pets) { pet in
                        Text(tr(pet.name)).tag(pet.id)
                    }
                }
                .disabled(!controller.petEnabled)
            }
            Text(tr("寵物大小會跟著收合橫條的厚度自動調整，可在「瀏海」設定厚度。"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        if let pet = controller.selectedPet {
            Section(tr("動作預覽")) {
                HStack(spacing: 12) {
                    ForEach(pet.poses) { pose in
                        VStack(spacing: 7) {
                            NotchPetView(pet: pet, pose: pose, diameter: 38,
                                         theme: controller.backgroundTheme, isPreview: true)
                            Text(tr(pet.label(for: pose)))
                                .font(.caption)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        Section(tr("自訂寵物")) {
            LabeledContent(tr("寵物資料夾")) {
                HStack {
                    Button(tr("開啟")) {
                        do {
                            try FileManager.default.createDirectory(at: NotchPetCatalog.userDirectory,
                                                                    withIntermediateDirectories: true)
                            NSWorkspace.shared.open(NotchPetCatalog.userDirectory)
                        } catch {
                            NSApp.presentError(error)
                        }
                    }
                    .accessibilityLabel(tr("開啟寵物資料夾"))
                    Button(tr("重新載入")) { controller.reloadPets() }
                        .accessibilityLabel(tr("重新載入寵物"))
                }
            }
            if !controller.petCatalog.rejectedFiles.isEmpty {
                LabeledContent(tr("未載入的檔案")) {
                    VStack(alignment: .trailing, spacing: 3) {
                        ForEach(controller.petCatalog.rejectedFiles, id: \.self) { file in
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(verbatim: file)
                                if let problem = controller.petCatalog.problems[file] {
                                    Text(problem.message(in: controller.settingsLanguage))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                        }
                    }
                }
            }
            if let reloaded = controller.petsReloadedAt {
                Text(controller.settingsLanguage.format("已於 %@ 重新載入，共 %@ 個角色",
                                                        reloaded.formatted(.dateTime.hour().minute().second()
                                                            .locale(controller.settingsLanguage.locale)),
                                                        "\(controller.petCatalog.pets.count)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var aiUsageSettings: some View {
        Section(tr("首頁卡片")) {
            // One Home card lists every chosen service, so adding services never adds cards.
            // The last service stays on so the card always has something to show.
            Toggle("Codex", isOn: $controller.homeShowsCodex)
                .disabled(controller.homeShowsCodex && !controller.homeShowsClaude)
            Toggle("Claude Code", isOn: $controller.homeShowsClaude)
                .disabled(controller.homeShowsClaude && !controller.homeShowsCodex)
            Text(tr("勾選的服務會列在同一張卡片，卡片越大顯示越多細節。"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Section(tr("Codex 用量")) {
            Picker(tr("自動更新間隔"), selection: $controller.codexRefreshMinutes) {
                ForEach(CodexUsage.refreshIntervals, id: \.self) { minutes in
                    Text(Duration.seconds(minutes * 60).formatted(.units(allowed: [.minutes], width: .wide)
                        .locale(controller.settingsLanguage.locale)))
                    .tag(minutes)
                }
            }
            Text(tr("只在 AI Usage 頁面或首頁卡片開啟時更新。"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var updateSettings: some View {
        Section(tr("更新")) {
            LabeledContent(tr("目前建置")) {
                HStack(spacing: 10) {
                    Text(controller.buildRevision.map { String($0.prefix(7)) } ?? tr("未知"))
                        .monospaced()
                        .foregroundStyle(.secondary)
                    Button {
                        Task { await controller.checkForUpdates() }
                    } label: {
                        Label(tr("檢查更新"), systemImage: "arrow.clockwise")
                    }
                    .disabled(controller.updateCheck.isChecking)
                }
            }
            switch controller.updateCheck {
            case .idle:
                EmptyView()
            case .checking:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                    Text(tr("正在檢查更新…"))
                }
                .foregroundStyle(.secondary)
            case .finished(let result):
                VStack(alignment: .leading, spacing: 5) {
                    Text(tr(result.comparison.title))
                        .font(.callout.weight(.semibold))
                    Text(verbatim: result.latest.title)
                        .textSelection(.enabled)
                    HStack {
                        if result.latest.sha != controller.buildRevision {
                            Text(String(result.latest.sha.prefix(7))).monospaced()
                        }
                        Text(result.latest.date, format: .dateTime.year().month().day())
                        Spacer()
                        Link(tr("查看最新提交"), destination: result.latest.webURL)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            case .failed:
                Text(tr("暫時無法檢查更新，請稍後再試。"))
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear {
            Task { await controller.checkForUpdates(onlyIfNeeded: true) }
        }
    }

    @ViewBuilder
    private var notchSettings: some View {
        Section(tr("外觀")) {
            Picker(tr("背景主題"), selection: $controller.backgroundTheme) {
                ForEach(NotchBackgroundTheme.allCases, id: \.self) { theme in
                    Text(tr(theme.title)).tag(theme)
                }
            }
            Picker(tr("收合時顯示"), selection: $controller.compactContent) {
                ForEach(CompactContent.allCases, id: \.self) { option in
                    Text(tr(option.title)).tag(option)
                }
            }
            if controller.compactContent == .automatic {
                Text(controller.settingsLanguage.format("播放音樂時顯示音樂，其餘時間顯示狀態摘要。目前：%@",
                                                        tr(controller.resolvedCompactContent.title)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }

        if controller.hasStatusPreview {
            Section(tr("狀態摘要尺寸")) {
                statusPreview(allowsReordering: false)
                if controller.resolvedCompactContent != .status {
                    Text(tr("切換到狀態摘要時會套用這組尺寸。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                statusSizeControls
                Button(tr("恢復自動尺寸"), action: controller.resetCompactStatusSize)
                    .disabled(controller.compactStatusSizeIsDefault)
            }
            .id(SettingsAnchor.statusSize)
        }

        if controller.compactContent != .status {
            Section(controller.compactContent == .none ? tr("收合尺寸") : tr("音樂收合尺寸")) {
                compactSizePreview
                LabeledContent(tr("寬度")) {
                    let width = controller.compactContent == .none ? controller.collapsedWidth :
                        controller.configuredMusicPreviewWidth
                    HStack {
                        Slider(value: $controller.widthAdjustment, in: NotchController.widthRange, step: 1)
                            .accessibilityLabel(tr("收合寬度"))
                            .accessibilityValue(points(width))
                        measurement(points(width))
                    }
                }
                LabeledContent(tr("厚度")) {
                    HStack {
                        Slider(value: $controller.thickness, in: NotchController.thicknessRange, step: 1)
                            .accessibilityLabel(tr("收合厚度"))
                            .accessibilityValue(points(controller.thickness))
                        measurement(points(controller.thickness))
                    }
                }
                Button(tr("恢復預設尺寸")) {
                    controller.widthAdjustment = 0
                    controller.thickness = 28
                }
                .disabled(controller.widthAdjustment == 0 && controller.thickness == 28)
            }
        }

        Section(tr("互動")) {
            Toggle(isOn: $controller.autoHide) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("自動隱藏"))
                    Text(tr("平常收在螢幕頂端，滑鼠移到上緣中央時滑出，移開後收回。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Picker(tr("展開方式"), selection: $controller.trigger) {
                ForEach(NotchTrigger.allCases, id: \.self) { option in
                    Text(tr(option.title)).tag(option)
                }
            }
            if controller.trigger == .hover {
                LabeledContent(tr("停留延遲")) {
                    HStack {
                        Slider(value: $controller.hoverDelay, in: NotchController.hoverDelayRange, step: 0.05)
                            .accessibilityLabel(tr("停留延遲"))
                            .accessibilityValue(hoverDelayReading)
                        measurement(hoverDelayReading)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var statusSettings: some View {
        Section(tr("收合預覽")) {
            statusPreview(allowsReordering: true)
            if controller.hasStatusPreview {
                Button(tr("調整摘要尺寸")) {
                    controller.shouldRevealStatusSizeInSettings = true
                    controller.settingsCategory = .notch
                }
            }
        }

        Section(tr("顯示項目")) {
            let selected = controller.compactStatusMetrics
            ForEach(CompactStatusMetric.allCases) { metric in
                Toggle(isOn: Binding(get: {
                    controller.compactStatusMetrics.contains(metric)
                }, set: {
                    controller.setCompactStatusMetric(metric, enabled: $0)
                })) {
                    Label(tr(metric.title), systemImage: metric.icon)
                }
                .disabled(selected == [metric])
            }
            if selected.count == 1 {
                Text(tr("至少保留一項指標。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private static let statusSample = SystemStatus.Snapshot(
        cpu: 0.28, memory: .init(used: 21_582_210_662, total: 34_359_738_368),
        battery: .init(fraction: 0.86, isCharging: false), thermal: .nominal,
        disk: .init(free: 193_430_000_000, total: 494_380_000_000),
        network: .init(download: 68_000, upload: 12_000)
    )

    private func statusPreview(allowsReordering: Bool) -> some View {
        let width = controller.compactStatusWidth
        let layout = controller.compactStatusLayout
        let showsSupplemental = layout.hasCamera && !layout.supplemental.isEmpty
        let height = controller.compactStatusBaseHeight + (showsSupplemental ? controller.compactStatusRevealHeight : 0)
        var preview = CompactStatusPreview(status: controller.systemStatus, layout: layout,
                                           cameraInset: controller.cameraInset, rowHeight: controller.compactStatusHeight,
                                           showsSupplemental: showsSupplemental, previewSample: Self.statusSample,
                                           language: controller.settingsLanguage)
        if allowsReordering {
            preview.swapMetrics = { controller.swapCompactStatusMetrics($0, $1) }
        }
        return VStack(alignment: .leading, spacing: 5) {
            GeometryReader { geometry in
                let scale = min(1, geometry.size.width / width)
                preview
                    .frame(width: width, height: height)
                    .background {
                        NotchBackground(theme: controller.backgroundTheme,
                                        outline: RoundedRectangle(cornerRadius: 10), isPreview: true)
                    }
                    .scaleEffect(scale)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .frame(height: height)
            Text(allowsReordering && layout.metrics.count > 1
                 ? tr("範例資料 · 拖曳指標可交換位置")
                 : tr("範例資料"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var statusSizeControls: some View {
        Group {
            LabeledContent(tr("摘要寬度")) {
                HStack {
                    Slider(value: $controller.compactStatusWidth, in: controller.compactStatusWidthRange, step: 1)
                        .accessibilityLabel(tr("摘要寬度"))
                        .accessibilityValue(points(controller.compactStatusWidth))
                    measurement(points(controller.compactStatusWidth))
                }
            }
            let layout = controller.compactStatusLayout
            if !layout.supplemental.isEmpty {
                let thicknessLabel = layout.hasCamera ? tr("補充列厚度") : tr("摘要厚度")
                LabeledContent(thicknessLabel) {
                    HStack {
                        Slider(value: $controller.compactStatusHeight, in: controller.compactStatusHeightRange, step: 1)
                            .accessibilityLabel(thicknessLabel)
                            .accessibilityValue(points(controller.compactStatusHeight))
                        measurement(points(controller.compactStatusHeight))
                    }
                }
            }
            Text(tr("空間較小時只顯示圖示，放大後依序加入數值、標籤與進度條。"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var musicSettings: some View {
        Section(tr("收合預覽")) {
            Picker(tr("歌詞位置"), selection: $controller.compactLyricsPlacement) {
                ForEach(CompactLyricsPlacement.allCases, id: \.self) { placement in
                    Text(tr(placement.title)).tag(placement)
                }
            }
            if controller.compactLyricsPlacement == .inNotch {
                Picker(tr("顯示內容"), selection: $controller.compactMusicPreview) {
                    ForEach(CompactMusicPreview.allCases, id: \.self) { option in
                        Text(tr(option.title)).tag(option)
                    }
                }
            } else {
                Text(tr("開啟同步歌詞後，即使瀏海顯示其他內容，也會在下方顯示歌詞。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Toggle(tr("在左側顯示唱片"), isOn: $controller.compactDiscEnabled)
        }

        Section(tr("歌詞")) {
            Toggle(isOn: $controller.lyricsEnabled) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("同步歌詞"))
                    Text(tr("開啟後，曲名與演出者會送至 LRCLIB 查詢。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if let message = controller.lyrics.lyricsMessage {
                LabeledContent {
                    if controller.lyrics.connection.canReconnect {
                        Button(tr("重新偵測"), action: controller.reconnectPlayback)
                    } else if controller.lyrics.status == .offline {
                        Button(tr("重試歌詞"), action: controller.lyrics.retryLyrics)
                    }
                } label: {
                    Text(tr(message))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Picker(tr("歌詞換行"), selection: $controller.lyricTransition) {
                ForEach(LyricTransition.allCases, id: \.self) { option in
                    Text(tr(option.title)).tag(option)
                }
            }
            .disabled(!controller.lyricsEnabled)
        }

        Section(tr("播放面板")) {
            LabeledContent(tr("主題")) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(controller.playbackTheme.accent)
                        .overlay { Circle().strokeBorder(.primary.opacity(0.2)) }
                        .frame(width: 14, height: 14)
                        .accessibilityHidden(true)

                    Picker(tr("播放面板主題"), selection: $controller.playbackTheme) {
                        ForEach(PlaybackTheme.allCases, id: \.self) { theme in
                            Text(tr(theme.title)).tag(theme)
                        }
                    }
                    .labelsHidden()
                }
            }
        }
    }

    private var notchFooter: some View {
        HStack {
            Spacer()
            Button(controller.isExpanded ? tr("收合面板") : tr("展開面板"), action: controller.toggle)
                .buttonStyle(.bordered)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var compactSizePreview: some View {
        let border = RoundedRectangle(cornerRadius: 10)
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8)
        let showsMusic = controller.compactContent != .none
        let width = showsMusic ? controller.configuredMusicPreviewWidth : controller.collapsedWidth
        let inset = controller.cameraInset
        let besideCamera = controller.cameraWidth > 0 &&
            width >= controller.cameraWidth + 2 * NotchController.minimumCompactMusicSideWidth
        let rowHeight = max(controller.thickness, showsMusic ? NotchController.compactTextHeight : 0)
        let height = showsMusic && besideCamera ? max(inset, rowHeight) : inset + rowHeight
        return GeometryReader { geometry in
            let scale = min(1, geometry.size.width / max(1, width))
            NotchBackground(theme: controller.backgroundTheme, outline: shape, isPreview: true)
                .overlay(alignment: showsMusic && besideCamera ? .leading : .bottom) {
                    if showsMusic {
                        Text(tr("範例曲目"))
                            .font(.caption)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .frame(height: NotchController.compactTextHeight)
                    }
                }
                .frame(width: width, height: height)
                .clipShape(shape)
                .scaleEffect(scale, anchor: .top)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
        .frame(height: height + 8)
        .background(.quaternary, in: border)
        .clipShape(border)
        .overlay { border.strokeBorder(.quaternary) }
        .accessibilityHidden(true)
    }

    /// Shows when the source last reached Boughmate, so a missing hook is visible here
    /// instead of looking like notifications from the other source.
    private func sourceToggleLabel(_ title: String, source: NotchNotice.Source) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(hookStatus(source, now: context.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func hookStatus(_ source: NotchNotice.Source, now: Date) -> String {
        guard let date = controller.lastAgentEventDates[source] else {
            return tr("尚未收到事件，請確認已設定 hook。")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = controller.settingsLanguage.locale
        formatter.dateTimeStyle = .named
        return controller.settingsLanguage.format("上次收到事件 %@", formatter.localizedString(for: min(date, now), relativeTo: now))
    }

    private func tr(_ text: String) -> String {
        controller.settingsLanguage.text(text)
    }

    private func points(_ value: CGFloat) -> String {
        controller.settingsLanguage.format("%@ 點", "\(Int(value))")
    }

    private var hoverDelayReading: String {
        let value = controller.hoverDelay.formatted(
            .number.precision(.fractionLength(2)).locale(controller.settingsLanguage.locale)
        )
        return controller.settingsLanguage.format("%@ 秒", value)
    }

    private func measurement(_ value: String) -> some View {
        Text(value)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .frame(minWidth: 56, alignment: .trailing)
    }
}
