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
            Picker("播放面板主題", selection: $controller.playbackTheme) {
                ForEach(PlaybackTheme.allCases, id: \.self) { theme in
                    Text(theme.title).tag(theme)
                }
            }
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
            Toggle("顯示唱片", isOn: $controller.compactDiscEnabled)
        }

        Section("收合尺寸") {
            preview
            LabeledContent("寬度") {
                HStack {
                    Slider(value: $controller.widthAdjustment, in: NotchController.widthRange, step: 1)
                        .accessibilityLabel("收合寬度")
                        .accessibilityValue("\(Int(controller.collapsedWidth)) 點")
                    measurement("\(Int(controller.collapsedWidth)) 點")
                }
            }
            LabeledContent("厚度") {
                HStack {
                    Slider(value: $controller.thickness, in: NotchController.thicknessRange, step: 1)
                        .accessibilityLabel("收合厚度")
                    measurement("\(Int(controller.thickness)) 點")
                }
            }
        }

        Section("互動") {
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

    private var musicSettings: some View {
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
            Button("恢復預設尺寸") {
                controller.widthAdjustment = 0
                controller.thickness = 28
            }
            .disabled(controller.widthAdjustment == 0 && controller.thickness == 28)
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
            shape.fill(.black)
                .overlay {
                    if controller.isExpanded {
                        shape.fill(controller.playbackTheme.panelFill)
                    }
                }
                .frame(width: controller.shapeSize.width * 0.5, height: controller.shapeSize.height * 0.5)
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
