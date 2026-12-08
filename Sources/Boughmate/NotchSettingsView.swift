import SwiftUI

struct NotchSettingsView: View {
    @ObservedObject var controller: NotchController

    var body: some View {
        let category = controller.settingsCategory ?? .general
        HStack(spacing: 0) {
            List(SettingsCategory.allCases, selection: $controller.settingsCategory) { item in
                Label(item.title, systemImage: item.icon)
                    .tag(item)
            }
            .listStyle(.sidebar)
            .frame(width: 162)
            .accessibilityLabel("設定分類")

            Divider()
            VStack(spacing: 0) {
                Form {
                    switch category {
                    case .general: generalSettings
                    case .notch: notchSettings
                    case .music: musicSettings
                    case .status: statusSettings
                    }
                }
                .formStyle(.grouped)
                .id(category)

                if category == .notch {
                    Divider()
                    notchFooter
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var generalSettings: some View {
        Section("一般") {
            Picker("顯示螢幕", selection: $controller.preferredDisplayID) {
                Text("自動").tag(nil as String?)
                ForEach(controller.displayOptions) { display in
                    Text(display.name).tag(Optional(display.id))
                }
                if let preferred = controller.preferredDisplayID,
                   !controller.displayOptions.contains(where: { $0.id == preferred }) {
                    Text("指定螢幕未連線").tag(Optional(preferred))
                }
            }
        }
        updateSettings
    }

    private var updateSettings: some View {
        Section("更新") {
            LabeledContent("目前建置") {
                HStack(spacing: 10) {
                    Text(controller.buildRevision.map { String($0.prefix(7)) } ?? "未知")
                        .monospaced()
                        .foregroundStyle(.secondary)
                    Button {
                        Task { await controller.checkForUpdates() }
                    } label: {
                        Label("檢查更新", systemImage: "arrow.clockwise")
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
                    Text("正在檢查更新…")
                }
                .foregroundStyle(.secondary)
            case .finished(let result):
                VStack(alignment: .leading, spacing: 5) {
                    Text(result.comparison.title)
                        .font(.callout.weight(.semibold))
                    Text(verbatim: result.latest.title)
                        .textSelection(.enabled)
                    HStack {
                        if result.latest.sha != controller.buildRevision {
                            Text(String(result.latest.sha.prefix(7))).monospaced()
                        }
                        Text(result.latest.date, format: .dateTime.year().month().day())
                        Spacer()
                        Link("查看最新提交", destination: result.latest.webURL)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            case .failed:
                Text("暫時無法檢查更新，請稍後再試。")
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear {
            Task { await controller.checkForUpdates(onlyIfNeeded: true) }
        }
    }

    @ViewBuilder
    private var notchSettings: some View {
        Section("收合內容") {
            Picker("顯示內容", selection: $controller.compactContent) {
                ForEach(CompactContent.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
        }

        if controller.hasStatusPreview {
            Section("狀態摘要尺寸") {
                statusPreview
                statusSizeControls
                Button("恢復自動尺寸", action: controller.resetCompactStatusSize)
                    .disabled(controller.compactStatusSizeIsDefault)
            }
        }

        if controller.compactContent != .status {
            Section(controller.compactContent == .none ? "收合尺寸" : "音樂收合尺寸") {
                if controller.compactContent != .automatic { preview }
                LabeledContent("寬度") {
                    let width = controller.compactContent == .none ? controller.collapsedWidth :
                        controller.configuredMusicPreviewWidth
                    HStack {
                        Slider(value: $controller.widthAdjustment, in: NotchController.widthRange, step: 1)
                            .accessibilityLabel("收合寬度")
                            .accessibilityValue("\(Int(width)) 點")
                        measurement("\(Int(width)) 點")
                    }
                }
                LabeledContent("厚度") {
                    HStack {
                        Slider(value: $controller.thickness, in: NotchController.thicknessRange, step: 1)
                            .accessibilityLabel("收合厚度")
                            .accessibilityValue("\(Int(controller.thickness)) 點")
                        measurement("\(Int(controller.thickness)) 點")
                    }
                }
                Button("恢復預設尺寸") {
                    controller.widthAdjustment = 0
                    controller.thickness = 28
                }
                .disabled(controller.widthAdjustment == 0 && controller.thickness == 28)
            }
        }

        Section("互動") {
            Toggle(isOn: $controller.autoHide) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("自動隱藏")
                    Text("平常收在螢幕頂端，滑鼠移到上緣中央時滑出，移開後收回。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Picker("展開方式", selection: $controller.trigger) {
                ForEach(NotchTrigger.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            if controller.trigger == .hover {
                LabeledContent("停留延遲") {
                    HStack {
                        Slider(value: $controller.hoverDelay, in: NotchController.hoverDelayRange, step: 0.05)
                            .accessibilityLabel("停留延遲")
                        measurement("\(controller.hoverDelay.formatted(.number.precision(.fractionLength(2)))) 秒")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var statusSettings: some View {
        Section("收合預覽") {
            statusPreview
        }

        Section("顯示項目") {
            ForEach(CompactStatusMetric.allCases) { metric in
                Toggle(isOn: Binding(get: {
                    controller.compactStatusMetrics.contains(metric)
                }, set: {
                    controller.setCompactStatusMetric(metric, enabled: $0)
                })) {
                    Label(metric.title, systemImage: metric.icon)
                }
                .disabled(controller.compactStatusMetrics == [metric])
            }
        }
    }

    private static let statusSample = SystemStatus.Snapshot(
        cpu: 0.28, memory: .init(used: 21_582_210_662, total: 34_359_738_368),
        battery: .init(fraction: 0.86, isCharging: false), thermal: .nominal,
        disk: .init(free: 193_430_000_000, total: 494_380_000_000),
        network: .init(download: 68_000, upload: 12_000)
    )

    private var statusPreview: some View {
        let width = controller.compactStatusWidth
        let layout = controller.compactStatusLayout
        let showsSupplemental = layout.hasCamera && !layout.supplemental.isEmpty
        let height = controller.compactStatusBaseHeight + (showsSupplemental ? controller.compactStatusRevealHeight : 0)
        let preview = CompactStatusPreview(status: controller.systemStatus, layout: layout,
                                           cameraInset: controller.cameraInset, rowHeight: controller.compactStatusHeight,
                                           showsSupplemental: showsSupplemental, previewSample: Self.statusSample,
                                           swapMetrics: { controller.swapCompactStatusMetrics($0, $1) })
        return VStack(alignment: .leading, spacing: 5) {
            GeometryReader { geometry in
                let scale = min(1, geometry.size.width / width)
                preview
                    .frame(width: width, height: height)
                    .background(.black, in: RoundedRectangle(cornerRadius: 10))
                    .scaleEffect(scale)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .frame(height: height)
            Text(layout.metrics.count > 1 ? "拖曳上方指標交換位置 · 示範數據" : "版面預覽使用示範數據")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var statusSizeControls: some View {
        Group {
            LabeledContent("摘要寬度") {
                HStack {
                    Slider(value: $controller.compactStatusWidth, in: controller.compactStatusWidthRange, step: 1)
                        .accessibilityLabel("摘要寬度")
                        .accessibilityValue("\(Int(controller.compactStatusWidth)) 點")
                    measurement("\(Int(controller.compactStatusWidth)) 點")
                }
            }
            let layout = controller.compactStatusLayout
            if !layout.supplemental.isEmpty {
                let thicknessLabel = layout.hasCamera ? "補充列厚度" : "摘要厚度"
                LabeledContent(thicknessLabel) {
                    HStack {
                        Slider(value: $controller.compactStatusHeight, in: controller.compactStatusHeightRange, step: 1)
                            .accessibilityLabel(thicknessLabel)
                            .accessibilityValue("\(Int(controller.compactStatusHeight)) 點")
                        measurement("\(Int(controller.compactStatusHeight)) 點")
                    }
                }
            }
            Text("空間較小時只顯示圖示，放大後依序加入數值、標籤與進度條。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var musicSettings: some View {
        Section("收合預覽") {
            Picker("歌詞位置", selection: $controller.compactLyricsPlacement) {
                ForEach(CompactLyricsPlacement.allCases, id: \.self) { placement in
                    Text(placement.title).tag(placement)
                }
            }
            if controller.compactLyricsPlacement == .inNotch {
                Picker("顯示內容", selection: $controller.compactMusicPreview) {
                    ForEach(CompactMusicPreview.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
            } else {
                Text("開啟同步歌詞後，即使瀏海顯示其他內容，也會在下方顯示歌詞。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Toggle("在收合面板左側顯示唱片", isOn: $controller.compactDiscEnabled)
        }

        Section("播放面板") {
            Picker("播放面板主題", selection: $controller.playbackTheme) {
                ForEach(PlaybackTheme.allCases, id: \.self) { theme in
                    Text(theme.title).tag(theme)
                }
            }
        }

        Section("音樂") {
            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: $controller.lyricsEnabled) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("同步歌詞")
                        Text("開啟後，曲名與演出者會送至 LRCLIB 查詢。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if let message = controller.lyrics.lyricsMessage {
                    HStack {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if controller.lyrics.connection.canReconnect {
                            Button("重新偵測", action: controller.reconnectPlayback)
                        } else if controller.lyrics.status == .offline {
                            Button("重試歌詞", action: controller.lyrics.retryLyrics)
                        }
                    }
                }
            }
            Picker("歌詞換行", selection: $controller.lyricTransition) {
                ForEach(LyricTransition.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
        }
    }

    private var notchFooter: some View {
        HStack {
            Spacer()
            Button(controller.isExpanded ? "試播收合" : "試播展開", action: controller.toggle)
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var preview: some View {
        let border = RoundedRectangle(cornerRadius: 10)
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8)
        return VStack(spacing: 0) {
            HStack(spacing: controller.compactDiscGap * 0.5) {
                if controller.compactDiscSpace > 0 {
                    Circle().fill(.black)
                        .frame(width: controller.compactDiscDiameter * 0.5,
                               height: controller.compactDiscDiameter * 0.5)
                }
                shape.fill(.black)
                    .overlay {
                        if controller.isExpanded && controller.selectedTab == .music {
                            shape.fill(controller.playbackTheme.panelFill)
                        }
                    }
                    .frame(width: (controller.shapeSize.width - controller.compactDiscSpace) * 0.5,
                           height: controller.shapeSize.height * 0.5)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 100, maxHeight: 100, alignment: .top)
        .background(.quaternary, in: border)
        .clipShape(border)
        .overlay { border.strokeBorder(.quaternary) }
        .accessibilityHidden(true)
    }

    private func measurement(_ value: String) -> some View {
        Text(value)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .frame(minWidth: 56, alignment: .trailing)
    }
}
