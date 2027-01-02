import SwiftUI
import UniformTypeIdentifiers

struct NotchSettingsView: View {
    @ObservedObject var controller: NotchController
    @ObservedObject private var setup: AppSetup
    private enum SettingsAnchor {
        case statusSize
    }

    init(controller: NotchController) {
        self.controller = controller
        setup = controller.setup
    }

    var body: some View {
        let category = controller.settingsCategory ?? .general
        HStack(spacing: 0) {
            WindowSidebar(controller: controller).frame(width: 176)

            Divider().ignoresSafeArea()
            VStack(spacing: 0) {
                pageHeader(category)
                switch category {
                case .overview: OverviewReport(controller: controller)
                case .usageReport: UsageReportView(controller: controller)
                case .agentReport: AgentReportView(controller: controller)
                default: settingsPage(category)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(PageEntrance(moves: controller.animatesWindow))
            .id(category)
            .ignoresSafeArea(edges: .top)
        }
        .environment(\.locale, controller.settingsLanguage.locale)
        .environment(\.allowsPanelMotion, controller.motion != .off)
        // Read once each time a report opens, never on a timer.
        .task(id: category) {
            guard [.overview, .usageReport].contains(category) else { return }
            controller.reloadClaudeUsage()
            async let quota: Void = category == .overview ? controller.refreshStaleCodexUsage() : ()
            if controller.usageHistoryEnabled { await controller.refreshUsageHistory() }
            await quota
        }
    }

    /// Every page's title, level with the window's buttons. What can be pressed stays below the title
    /// bar's own strip, which takes clicks to move the window.
    private func pageHeader(_ category: SettingsCategory) -> some View {
        HStack {
            Text(tr(category.title)).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Spacer()
            if category == .usageReport, controller.usageHistoryEnabled {
                RefreshButton { await controller.refreshUsageHistory() }
                    .help(tr("重新讀取用量"))
                    .accessibilityLabel(tr("重新讀取用量"))
            }
        }
        .frame(height: 28)
        .padding(.top, 28)
        .padding(.bottom, 6)
        .padding(.horizontal, 20)
        .frame(maxWidth: 860)
    }

    private func settingsPage(_ category: SettingsCategory) -> some View {
        VStack(spacing: 0) {
            ScrollViewReader { scroll in
                Form {
                    switch category {
                    case .general: generalSettings
                    case .notch: notchSettings
                    case .music: musicSettings
                    case .status: statusSettings
                    case .aiUsage: aiUsageSettings
                    case .calendar: CalendarSettings(controller: controller, calendar: controller.calendarModel)
                    case .pet: petSettings
                    case .notifications: notificationSettings
                    case .overview, .usageReport, .agentReport: EmptyView()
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
    }

    @ViewBuilder
    private var generalSettings: some View {
        if setup.showsOnboarding { onboarding }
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
                Text(controller.automaticDisplayTitle)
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
        // This section is always here, so it also notices a permission taken away.
        .onAppear(perform: setup.refreshAccessibilityTrust)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            setup.refreshAccessibilityTrust()
        }
        // Once the first-launch note is gone, this is the only way back to the permission.
        if !setup.showsOnboarding && !setup.isAccessibilityTrusted {
            Section { accessibilityRow }
        }
        loginItemSettings
        updateSettings
    }

    /// A first-launch note with the one step the sidebar cannot reach: the Accessibility permission,
    /// granted in System Settings. It stays until they press Done.
    private var onboarding: some View {
        Section {
            Text(tr("Boughmate 住在螢幕頂端的瀏海。點一下展開，右鍵或選單列圖示可回到設定。"))
                .fixedSize(horizontal: false, vertical: true)
            accessibilityRow
            HStack {
                Spacer()
                Button(tr("完成"), action: setup.finishOnboarding)
                    .keyboardShortcut(.defaultAction)
            }
        } header: {
            Text(tr("開始使用"))
        }
    }

    private var accessibilityRow: some View {
        LabeledContent {
            if setup.isAccessibilityTrusted {
                Label(tr("已允許"), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Button(tr("打開系統設定"), action: setup.openAccessibilitySettings)
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("輔助使用權限"))
                Text(tr("在其他 App 中也能按 Esc 收合面板。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var loginItemSettings: some View {
        Section(tr("啟動")) {
            let state = setup.loginItemState
            Toggle(isOn: Binding(
                get: { state == .on || state == .needsApproval },
                set: { setup.setLaunchAtLogin($0) }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("登入時開啟"))
                    if let note = loginItemNote(state) {
                        Text(tr(note))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityLabel(tr("登入時開啟"))
            .disabled(state == .unavailable)
            if state == .needsApproval {
                Button(tr("開啟登入項目設定"), action: LoginItem.openSystemSettings)
            }
        }
        .onAppear(perform: setup.refreshLoginItemState)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            setup.refreshLoginItemState()
        }
    }

    private func loginItemNote(_ state: LoginItem.State) -> String? {
        if setup.loginItemFailed { return "無法變更登入項目，請稍後再試。" }
        return switch state {
        case .unavailable: "從原始碼執行時無法使用，請改用打包好的 App。"
        case .needsApproval: "請在「系統設定 → 一般 → 登入項目」允許 Boughmate。"
        case .off, .on: nil
        }
    }

    @ViewBuilder private var notificationSettings: some View {
        Section(tr("橫幅")) {
            Toggle(tr("收到時自動展開"), isOn: $controller.automaticNoticeBanner)
                .accessibilityLabel(tr("收到時自動展開"))
            Toggle(isOn: $controller.quietInMeetings) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("會議中保持安靜"))
                    Text(tr("行事曆上有附會議連結的活動正在進行時，Agent 的通知不播提示音、不自動展開橫幅，只顯示在寵物或瀏海旁。需要先在「行事曆」設定開啟「會議開始前提醒」。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel(tr("會議中保持安靜"))
            LabeledContent(tr("大小")) {
                HStack {
                    Slider(value: $controller.noticeSize, in: NotchController.noticeSizeRange, step: 1)
                        .accessibilityLabel(tr("通知大小"))
                        .accessibilityValue(points(controller.noticeSize))
                    measurement(points(controller.noticeSize))
                }
            }
            // Choosing a style plays it once, so the picker needs no explanation.
            LabeledContent(tr("動畫")) {
                HStack {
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
                    .labelsHidden()
                    .fixedSize()
                    Button(tr("測試通知")) { controller.previewNotice() }
                        .disabled(controller.visiblePendingApproval != nil)
                        .help(tr("隨機預覽批准或完成通知"))
                }
            }
        }
        AlertSoundSection(sounds: controller.sounds, language: controller.settingsLanguage)
    }

    @ViewBuilder private var petSettings: some View {
        Section {
            Toggle(tr("顯示寵物"), isOn: $controller.petEnabled)
                .accessibilityLabel(tr("顯示寵物"))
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
                HStack(alignment: .top, spacing: 8) {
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
            PetInstallRow(controller: controller)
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
        // One row per agent: switching it on writes the hooks, so setup is a single step.
        Section(tr("連線與通知")) {
            AgentSourceRow(controller: controller, source: .codex, isOn: $controller.codexNoticesEnabled)
            AgentSourceRow(controller: controller, source: .claude, isOn: $controller.claudeNoticesEnabled)
            Toggle(isOn: $controller.approvesInNotch) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("在瀏海批准或拒絕"))
                    Text(tr("在瀏海回答批准、提問和計畫。會議中改在終端機詢問。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel(tr("在瀏海批准或拒絕"))
            TerminalTabsRow(controller: controller)
            captionedToggle(tr("顯示 Agent 的工作內容"),
                            tr("在「冒險」顯示檔名、程式名稱和搜尋文字。只留在這台 Mac，不會保存。"),
                            isOn: $controller.showsAgentActivity)
        }
        Section("Claude Code") {
            ClaudeStatusLineRow(language: controller.settingsLanguage)
        }
        Section(tr("Codex 用量")) {
            Picker(tr("自動更新間隔"), selection: $controller.codexRefreshMinutes) {
                ForEach(CodexUsage.refreshIntervals, id: \.self) { minutes in
                    Text(Duration.seconds(minutes * 60).formatted(.units(allowed: [.minutes], width: .wide)
                        .locale(controller.settingsLanguage.locale)))
                    .tag(minutes)
                }
            }
            Text(tr("只在面板或收合摘要顯示 Codex 額度時更新。"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Section(tr("用量紀錄")) {
            captionedToggle(tr("顯示每日用量"),
                            tr("打開 AI 額度頁時，從 Claude Code 和 Codex 的對話紀錄加總 token 數量。只保存每日總數，不保存對話內容。"),
                            isOn: $controller.usageHistoryEnabled)
        }
        Section(tr("首頁的 AI 額度卡片")) {
            // One Home card lists every chosen service, so adding services never adds cards.
            // The last service stays on so the card always has something to show.
            Toggle("Codex", isOn: $controller.homeShowsCodex)
                .accessibilityLabel("Codex")
                .disabled(controller.homeShowsCodex && !controller.homeShowsClaude)
            Toggle("Claude Code", isOn: $controller.homeShowsClaude)
                .accessibilityLabel("Claude Code")
                .disabled(controller.homeShowsClaude && !controller.homeShowsCodex)
            Picker(tr("空間不足時優先顯示"), selection: $controller.homeAIFocus) {
                ForEach(AIUsageFocus.allCases) { focus in
                    Text(tr(focus.title)).tag(focus)
                }
            }
            .disabled(!controller.homeShowsCodex || !controller.homeShowsClaude)
            Text(tr("這張卡片在展開面板的「首頁」，沒看到時按「編輯」加入。開啟的服務會列在同一張卡片，放大卡片可看到更多額度和重設時間。任何額度剩 20% 以下時，一律優先顯示。"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// A downloaded app names its version; a source build only has its commit.
    private var currentBuild: String {
        let revision = setup.buildRevision.map { String($0.prefix(7)) }
        guard UpdateChecker.Channel.current != .source,
              let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            return revision ?? tr("未知")
        }
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return [build.map { "\(version) (\($0))" } ?? version, revision].compactMap { $0 }.joined(separator: " · ")
    }

    private var updateSettings: some View {
        Section(tr("更新")) {
            LabeledContent(tr("目前版本")) {
                HStack(spacing: 10) {
                    Text(verbatim: currentBuild)
                        .monospaced()
                        .foregroundStyle(.secondary)
                    Button {
                        Task { await setup.checkForUpdates() }
                    } label: {
                        Label(tr("檢查更新"), systemImage: "arrow.clockwise")
                    }
                    .disabled(setup.updateCheck.isChecking)
                }
            }
            switch setup.updateCheck {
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
                    HStack {
                        Text(tr(result.comparison.title(for: result.channel)))
                            .font(.callout.weight(.semibold))
                        Spacer()
                        if result.comparison == .updateAvailable, let download = result.latest.downloadURL {
                            Link(tr("下載新版"), destination: download)
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                        }
                    }
                    Text(verbatim: result.latest.title)
                        .textSelection(.enabled)
                    HStack {
                        if result.comparison != .current {
                            Text(verbatim: result.latest.label).monospaced()
                        }
                        Text(result.latest.date, format: .dateTime.year().month().day())
                        Spacer()
                        Link(tr(result.channel == .source ? "查看最新提交" : "查看發行說明"), destination: result.latest.pageURL)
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
            Task { await setup.checkForUpdates(onlyIfNeeded: true) }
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
            captionedToggle(tr("用量光暈"),
                            tr("收合時，瀏海邊緣依 AI 額度用量發光：80% 起轉黃，90% 起轉紅。Agent 等你批准時會閃一下。"),
                            isOn: $controller.usageGlowEnabled)
            Picker(tr("收合時顯示"), selection: $controller.compactContent) {
                ForEach(CompactContent.allCases, id: \.self) { option in
                    Text(tr(option.title)).tag(option)
                }
            }
            if controller.compactContent == .automatic {
                Text(controller.settingsLanguage.format("依序顯示：Agent 工作時的冒險、播放中的音樂、狀態摘要。演出冒險時，唱片仍在左側。目前：%@",
                                                        tr(controller.resolvedCompactContent.title)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if controller.compactContent == .agents {
                Text(tr("Agent 工作時演出戰況，沒有人工作時顯示營地。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }

        if controller.compactContent == .agents {
            Section(tr("收合尺寸")) {
                battlePreview
                LabeledContent(tr("寬度")) {
                    HStack {
                        Slider(value: $controller.compactBattleWidth, in: controller.compactBattleWidthRange, step: 1)
                            .accessibilityLabel(tr("收合寬度"))
                            .accessibilityValue(points(controller.compactBattleWidth))
                        measurement(points(controller.compactBattleWidth))
                    }
                }
                // Beside a camera the row is as high as the camera.
                if controller.cameraWidth == 0 {
                    LabeledContent(tr("厚度")) {
                        HStack {
                            Slider(value: $controller.compactStatusHeight, in: controller.compactStatusHeightRange, step: 1)
                                .accessibilityLabel(tr("收合厚度"))
                                .accessibilityValue(points(controller.compactStatusHeight))
                            measurement(points(controller.compactStatusHeight))
                        }
                    }
                }
                Button(tr("恢復自動尺寸"), action: controller.resetCompactStatusSize)
                    .disabled(controller.compactStatusSizeIsDefault)
            }
        }

        if controller.hasStatusPreview {
            Section(tr("狀態摘要尺寸")) {
                statusPreview(allowsReordering: false)
                if !controller.showsStatusSummary {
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

        if controller.compactContent == .automatic || controller.compactContent == .music ||
            controller.compactContent == .none {
            Section(controller.compactContent == .none ? tr("收合尺寸") : tr("音樂收合尺寸")) {
                compactSizePreview
                LabeledContent(tr("寬度")) {
                    let width = controller.compactContent == .none ? controller.fullCollapsedWidth :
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
                        // Below its minimum the music bar would not change, so the slider starts there.
                        let isEmpty = controller.compactContent == .none
                        let thickness = isEmpty ? $controller.thickness : $controller.musicThickness
                        let minimum = isEmpty ? NotchController.thicknessRange.lowerBound :
                            controller.configuredMusicLayout.minimumThickness
                        Slider(value: thickness, in: minimum...NotchController.thicknessRange.upperBound, step: 1)
                            .accessibilityLabel(tr("收合厚度"))
                            .accessibilityValue(points(thickness.wrappedValue))
                        measurement(points(thickness.wrappedValue))
                    }
                }
                if controller.compactContent != .none, !controller.showsCompactMusicText {
                    Text(tr("這是顯示音樂時的尺寸，沒有曲目時瀏海的大小會不同。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if controller.compactContent == .none {
                    Button(tr("恢復預設尺寸")) {
                        controller.widthAdjustment = 0
                        controller.thickness = NotchController.defaultThickness
                    }
                    .disabled(controller.widthAdjustment == 0 && controller.thickness == NotchController.defaultThickness)
                } else {
                    Button(tr("恢復預設尺寸"), action: controller.resetMusicSize)
                        .disabled(controller.musicSizeIsDefault)
                }
            }
        }

        Section(tr("左側圖示")) {
            captionedToggle(tr("唱片"), tr("播放音樂時顯示，點一下打開音樂頁。"), isOn: $controller.compactDiscEnabled)
            // The quest chosen as the content already shows them.
            if controller.compactContent != .agents {
                captionedToggle(tr("工作中的 Agent"),
                                tr("Agent 工作時顯示。「收合時顯示」選自動時，整個瀏海演出戰況；選其他內容時，只在左側顯示專案的動物。點一下打開冒險。"),
                                isOn: $controller.compactAgentsEnabled)
            }
            captionedToggle(tr("保持喚醒"), tr("保持喚醒開著時顯示咖啡杯，點一下關閉。"),
                            isOn: $controller.compactKeepAwakeEnabled)
            captionedToggle(tr("檔案暫存"), tr("暫存區有檔案時顯示托盤，點一下打開，拖曳可一次拿走全部。"),
                            isOn: $controller.compactShelfEnabled)
            Picker(selection: $controller.compactDevServers) {
                ForEach(DevServerReminder.allCases, id: \.self) { Text(tr($0.title)).tag($0) }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("忘了關的伺服器"))
                    Text(tr("Claude Code 啟動的開發伺服器沒人用時顯示數量，點一下打開列表。要知道閒置多久，需要設定 hook。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }

        Section(tr("選單列圖示")) {
            captionedToggle(tr("避開選單列圖示"),
                            tr("收合時讓出右側的圖示：先把寵物移到左側，還是放不下再縮窄瀏海。"),
                            isOn: $controller.avoidsMenuBarIcons)
            if controller.collapsedWidth < controller.fullCollapsedWidth {
                Text(controller.settingsLanguage.format("右側的圖示較多，收合寬度暫時縮為 %@，你設定的是 %@。",
                                                        points(controller.collapsedWidth), points(controller.fullCollapsedWidth)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            MenuBarTuckSettings(tuck: controller.menuBarTuck, language: controller.settingsLanguage)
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
            .accessibilityLabel(tr("自動隱藏"))
            Toggle(isOn: $controller.hidesInFullScreen) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("全螢幕時隱藏"))
                    Text(tr("全螢幕 App 或影片蓋住這個螢幕時收到頂端。滑鼠移到上緣中央或收到通知時再出現。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel(tr("全螢幕時隱藏"))
            Picker(selection: $controller.panelShortcut) {
                ForEach(PanelShortcut.allCases, id: \.self) { shortcut in
                    Text(shortcut == .off ? tr(shortcut.title) : shortcut.title).tag(shortcut)
                }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("鍵盤快速鍵"))
                    Text(tr(controller.panelShortcutFailed ? "這組快速鍵無法使用，請換一組。"
                            : "在任何 App 按下即可開關面板。用快速鍵打開時，⌘1–⌘8 依序切換分頁，⌘9 切到最後一頁，Esc 可收合。"))
                        .font(.caption)
                        .foregroundStyle(controller.panelShortcutFailed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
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
                .accessibilityLabel(tr(metric.title))
                .disabled(selected == [metric])
            }
            Text(tr("「瀏海」設定的「收合時顯示」選狀態摘要，或選自動且沒有 Agent 工作、沒有播放音樂時，會顯示這些項目。"))
                .font(.caption)
                .foregroundStyle(.secondary)
            if controller.cameraWidth > 0, selected.count > 2, !controller.hoverShowsSupplementalStatus {
                Text(tr("展開方式選滑鼠停留時，收合的瀏海只顯示前兩項。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
        network: .init(download: 68_000, upload: 12_000), temperature: 58
    )

    private static let aiSample = CompactAIReadings(
        codex: [AIUsageWindow(usedPercent: 40, windowDurationMins: 10_080, resetsAt: nil)],
        claude: [AIUsageWindow(usedPercent: 66, windowDurationMins: 10_080, resetsAt: nil)]
    )

    private var battlePreview: some View {
        let width = controller.compactBattleWidth, height = controller.compactStatusBaseHeight
        return GeometryReader { geometry in
            CompactBattleView(controller: controller)
                .frame(width: width, height: height)
                .background {
                    NotchBackground(theme: controller.backgroundTheme, outline: RoundedRectangle(cornerRadius: 10), isPreview: true)
                }
                .scaleEffect(min(1, geometry.size.width / width))
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .frame(height: height)
    }

    private func statusPreview(allowsReordering: Bool) -> some View {
        // The Status page edits its own metrics; the notch page previews what the bar shows now.
        let layout = allowsReordering
            ? CompactStatusLayout(metrics: controller.compactStatusMetrics, cameraWidth: controller.cameraWidth)
            : controller.compactStatusLayout
        let width = controller.compactStatusWidth(for: layout)
        // The Status page keeps the row to arrange its metrics even when hovering opens the panel.
        let showsSupplemental = layout.hasCamera && !layout.supplemental.isEmpty &&
            (allowsReordering || controller.hoverShowsSupplementalStatus)
        let height = controller.compactStatusBaseHeight + (showsSupplemental ? controller.compactStatusRevealHeight : 0)
        var preview = CompactStatusPreview(status: controller.systemStatus, layout: layout,
                                           cameraInset: controller.cameraInset, rowHeight: controller.compactStatusHeight,
                                           showsSupplemental: showsSupplemental, previewSample: Self.statusSample,
                                           aiReadings: Self.aiSample, language: controller.settingsLanguage)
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
            if !layout.supplemental.isEmpty, !layout.hasCamera || controller.hoverShowsSupplementalStatus {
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
        Section(tr("收合時的曲名與歌詞")) {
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
                Text(tr("「瀏海」設定的「收合時顯示」選音樂，或選自動且正在播放時才會顯示。歌詞需要開啟下方的同步歌詞。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(tr("開啟同步歌詞後，即使瀏海顯示其他內容，也會在下方顯示歌詞。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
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
            .accessibilityLabel(tr("同步歌詞"))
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
        let width = showsMusic ? controller.configuredMusicPreviewWidth : controller.fullCollapsedWidth
        let inset = controller.cameraInset
        let music = controller.configuredMusicLayout
        let height = showsMusic ? music.height(controller.thickness) : inset + controller.thickness
        return GeometryReader { geometry in
            let scale = min(1, geometry.size.width / max(1, width))
            NotchBackground(theme: controller.backgroundTheme, outline: shape, isPreview: true)
                .overlay(alignment: showsMusic && music.besideCamera ? .leading : .bottom) {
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

    private func captionedToggle(_ title: String, _ caption: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel(title)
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

/// It observes the tuck itself, so a hint shows as soon as a click finds the line in the wrong place.
private struct MenuBarTuckSettings: View {
    @ObservedObject var tuck: MenuBarTuck
    let language: SettingsLanguage

    var body: some View {
        let title = language.text("收納選單列圖示")
        Toggle(isOn: Binding(get: { tuck.state != .off }, set: tuck.setOn)) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(language.text("在選單列加上一條線和一個箭頭。按住 ⌘ 把不常用的圖示拖到線的左邊，點箭頭就會收起來，再點一次會顯示一下。線右邊的圖示一直都在。選單列已經滿的時候，線和箭頭也要佔位置，macOS 可能因此多藏起一個圖示。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel(title)
        if tuck.isOutOfOrder {
            Text(language.text(MenuBarTuck.outOfOrderText))
                .font(.caption)
                .foregroundStyle(.red)
        }
    }
}

/// Calendar access and the meeting reminder. It observes the calendar itself, so granting access
/// in the prompt or in System Settings shows here at once.
private struct CalendarSettings: View {
    @ObservedObject var controller: NotchController
    @ObservedObject var calendar: CalendarModel

    private var language: SettingsLanguage { controller.settingsLanguage }

    var body: some View {
        let granted = calendar.access == .granted
        Section(language.text("行事曆")) {
            LabeledContent(language.text("存取權限")) {
                switch calendar.access {
                case .granted:
                    Label(language.text("已連接"), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                case .notDetermined:
                    HStack(spacing: 10) {
                        Text(language.text("尚未連接")).foregroundStyle(.secondary)
                        Button(language.text("連接行事曆"), action: calendar.requestAccess)
                            .disabled(calendar.isRequesting)
                    }
                case .denied:
                    HStack(spacing: 10) {
                        Text(language.text("沒有存取權限")).foregroundStyle(.secondary)
                        Button(language.text("打開系統設定"), action: calendar.openPrivacySettings)
                    }
                }
            }
            Text(language.text("面板顯示下一場有開始時間的活動、剩餘時間和會議連結，旁邊依日期列出之後的行程，整天活動也在其中。已婉拒和已取消的活動不顯示。行程只在這台 Mac 上讀取。"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if granted && !calendar.calendars.isEmpty {
            Section(language.text("顯示的行事曆")) {
                ForEach(CalendarSource.grouped(calendar.calendars)) { account in
                    if !account.title.isEmpty {
                        Text(account.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(account.calendars) { source in
                        Toggle(isOn: Binding(get: {
                            !calendar.hiddenCalendars.contains(source.id)
                        }, set: {
                            calendar.setCalendar(source.id, shown: $0)
                        })) {
                            Label {
                                Text(source.title)
                            } icon: {
                                Image(systemName: "circle.fill").foregroundStyle(source.color)
                            }
                        }
                        .accessibilityLabel(source.title)
                    }
                }
                Text(language.text("關閉的行事曆不會出現在面板和首頁，也不會提醒。這裡的選擇不影響「行事曆」App。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        Section(language.text("提醒")) {
            Toggle(isOn: $controller.meetingReminderEnabled) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(language.text("會議開始前提醒"))
                    Text(language.text(granted
                        ? "到了提醒時間，瀏海下方跳出橫幅並播放提示音；收合橫條左側顯示倒數，活動開始 5 分鐘後消失。整天活動不提醒。"
                        : "連接行事曆後才能提醒。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .disabled(!granted)
            .accessibilityLabel(language.text("會議開始前提醒"))
            Picker(language.text("提醒時間"), selection: $controller.meetingReminderLead) {
                ForEach(MeetingReminder.leadChoices, id: \.self) { minutes in
                    Text(minutes == 0 ? language.text("活動開始時") : language.format("%@ 分鐘前", "\(minutes)"))
                        .tag(minutes)
                }
            }
            .disabled(!granted || !controller.meetingReminderEnabled)
        }
        .onAppear(perform: calendar.activate)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            calendar.refresh()
        }
    }
}

/// A notification source: what state its hooks are in, a button when they need writing, and its switch.
private struct AgentSourceRow: View {
    @ObservedObject var controller: NotchController
    let source: NotchNotice.Source
    @Binding var isOn: Bool
    private typealias StateValue = State<HookSetup.InstallState>
    private typealias ErrorValue = State<HookSetup.InstallError?>
    @StateValue private var state = HookSetup.InstallState.notInstalled
    @ErrorValue private var failure: HookSetup.InstallError?

    // Spelled out: before Swift 6.4, a private property with a default value makes the
    // memberwise initializer private, and the Xcode 26 toolchain in CI rejects the call.
    init(controller: NotchController, source: NotchNotice.Source, isOn: Binding<Bool>) {
        _controller = ObservedObject(wrappedValue: controller)
        self.source = source
        _isOn = isOn
    }

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var file: URL { HookSetup.configURL(for: source) }

    var body: some View {
        LabeledContent {
            HStack(spacing: 10) {
                if state != .installed {
                    SetupMenu(language: language, title: state == .outdated ? "更新 hook" : "設定 hook",
                              snippet: HookSetup.hooks(for: source), install: install)
                }
                Toggle(isOn: Binding(get: { isOn }, set: { enabled in
                    isOn = enabled
                    if enabled && state != .installed { install() }
                })) { EmptyView() }
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityLabel(Text(verbatim: source.fullName))
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: source.fullName)
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(caption(now: context.date))
                        .font(.caption)
                        .foregroundStyle(failure == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func refresh() { state = HookSetup.hookState(for: source, file: file) }

    private func install() {
        do {
            try HookSetup.installHooks(for: source, file: file)
            controller.noteHooksWritten(for: source)
            failure = nil
        } catch {
            failure = error as? HookSetup.InstallError ?? .writeFailed
        }
        refresh()
    }

    private func caption(now: Date) -> String {
        if let failure { return language.text(failure.message) }
        return controller.hookCaption(for: source, state: state, now: now)
    }
}

/// Telling a terminal's tabs apart, and what macOS says about it for the terminals that are open.
private struct TerminalTabsRow: View {
    @ObservedObject var controller: NotchController

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { controller.knowsTerminalTabs }, set: controller.setKnowsTerminalTabs)) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(language.text("認得終端機分頁"))
                    Text(language.text("點通知或動物時跳到 Agent 的分頁，並顯示分頁標題；正在看時不提醒。支援 Ghostty、終端機和 iTerm2，需要 macOS 授權。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel(language.text("認得終端機分頁"))
            if controller.knowsTerminalTabs { permission }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private var language: SettingsLanguage { controller.settingsLanguage }

    @ViewBuilder
    private var permission: some View {
        let refused = names(.refused), notAsked = names(.notAsked)
        if !refused.isEmpty {
            row(language.format("macOS 不允許 Boughmate 控制 %@。請在系統設定的「隱私權與安全性 → 自動化」允許。", refused), "打開系統設定") {
                guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") else { return }
                NSWorkspace.shared.open(url)
            }
        }
        if !notAsked.isEmpty {
            row(language.format("還沒允許 Boughmate 控制 %@。", notAsked), "詢問權限") {
                Task { await controller.refreshTerminalPermissions(prompting: true) }
            }
        }
    }

    private func row(_ text: String, _ title: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Text(text)
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(language.text(title), action: action)
        }
    }

    private func names(_ permission: TerminalTab.Permission) -> String {
        // One that has quit since has no name to show, and nothing to allow.
        TerminalTab.App.allCases.filter { controller.terminalPermissions[$0] == permission }
            .compactMap { AgentApp.running($0.rawValue)?.localizedName }
            .formatted(.list(type: .and).locale(language.locale))
    }

    private func refresh() { Task { await controller.refreshTerminalPermissions() } }
}

/// Claude Code's status line, which reports its usage limits to AI Usage.
private struct ClaudeStatusLineRow: View {
    let language: SettingsLanguage
    private typealias StateValue = State<HookSetup.InstallState>
    private typealias ErrorValue = State<HookSetup.InstallError?>
    private typealias ChainedValue = State<String?>
    @StateValue private var state = HookSetup.InstallState.notInstalled
    @ErrorValue private var failure: HookSetup.InstallError?
    /// The person's own status line, which Boughmate runs after recording the limits.
    @ChainedValue private var chained: String?

    // Spelled out: before Swift 6.4, a private property with a default value makes the
    // memberwise initializer private, and the Xcode 26 toolchain in CI rejects the call.
    init(language: SettingsLanguage) {
        self.language = language
    }
    private var file: URL { HookSetup.configURL(for: .claude) }

    var body: some View {
        LabeledContent {
            if state == .installed {
                HStack(spacing: 8) {
                    if chained != nil {
                        Button(language.text("還原原本的狀態列"), action: restore)
                            .help(language.text("拿掉 Boughmate，只留下你原本的狀態列"))
                    }
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .accessibilityLabel(language.text("已設定"))
                }
            } else {
                SetupMenu(language: language, title: state == .outdated ? "更新狀態列" : "設定狀態列",
                          snippet: HookSetup.claudeStatusLine(), install: install)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(language.text("用量回報"))
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(failure == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private var caption: String {
        if let failure { return language.text(failure.message) }
        return switch state {
        case .installed: chained == nil ? language.text("已設定，Claude Code 每次回覆後更新額度")
            : language.text("已設定，你原本的狀態列照常顯示")
        case .outdated: language.text("狀態列指向其他位置的 Boughmate")
        case .notInstalled: language.text("Claude Code 透過狀態列回報額度")
        }
    }

    private func refresh() {
        state = HookSetup.statusLineState(file: file)
        chained = HookSetup.chainedStatusLine(file: file)
    }

    private func restore() {
        do {
            try HookSetup.restoreStatusLine(file: file)
            failure = nil
        } catch {
            failure = error as? HookSetup.InstallError ?? .writeFailed
        }
        refresh()
    }

    private func install() {
        do {
            try HookSetup.installStatusLine(file: file)
            failure = nil
        } catch {
            failure = error as? HookSetup.InstallError ?? .writeFailed
        }
        refresh()
    }
}

/// Writes the setting with one click; its menu copies the snippet for people who prefer to edit the file.
private struct SetupMenu: View {
    let language: SettingsLanguage
    let title: String
    let snippet: String
    let install: () -> Void

    var body: some View {
        Menu(language.text(title)) {
            Button(language.text("複製設定")) { HookSetup.copy(snippet) }
        } primaryAction: {
            install()
        }
        .fixedSize()
        .help(language.text("寫入設定檔，原檔另存為 .boughmate-backup"))
    }
}

extension HookSetup.InstallError {
    var message: String {
        switch self {
        case .unreadable: "設定檔不是有效的 JSON，請從選單複製設定手動加入"
        case .statusLineTaken: "狀態列的設定無法辨識，請從選單複製設定手動加入"
        case .translocated: "請先把 Boughmate 移到「應用程式」資料夾，再從那裡打開"
        case .writeFailed: "無法寫入設定檔"
        }
    }
}

/// Choosing a sound plays it, so each row is its own preview.
private struct AlertSoundSection: View {
    @ObservedObject var sounds: AlertSoundPlayer
    let language: SettingsLanguage

    var body: some View {
        Section(language.text("提示音")) {
            Toggle(language.text("播放提示音"), isOn: $sounds.isEnabled)
                .accessibilityLabel(language.text("播放提示音"))
            ForEach(AlertEvent.allCases, id: \.self) { event in
                Picker(language.text(event.title), selection: Binding(
                    get: { sounds.sound(for: event) },
                    set: { sound in
                        sounds.set(sound, for: event)
                        sounds.preview(sound)
                    }
                )) {
                    ForEach(AlertSound.allCases, id: \.self) { sound in
                        Text(language.text(sound.title)).tag(sound)
                    }
                }
                .disabled(!sounds.isEnabled)
            }
        }
    }
}

/// Adds a pet file in one step: pick it, or drop it on the row. The pet is copied into the pets
/// folder and shown at once, so nobody has to open the folder and press Reload.
private struct PetInstallRow: View {
    @ObservedObject var controller: NotchController
    // The bare `State` macro cannot be loaded by this build; the alias keeps the property wrapper.
    private typealias TextValue = State<String?>
    private typealias FlagValue = State<Bool>
    @TextValue private var result: String?
    @FlagValue private var failed = false
    @FlagValue private var isTargeted = false

    private var language: SettingsLanguage { controller.settingsLanguage }

    var body: some View {
        LabeledContent {
            Button(language.text("加入寵物⋯"), action: choose)
                .accessibilityLabel(language.text("加入寵物"))
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(language.text("加入寵物"))
                Text(result ?? language.text("選擇寵物的 JSON 檔，或直接拖到這一列。"))
                    .font(.caption)
                    .foregroundStyle(failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
        }
        .padding(4)
        .background(isTargeted ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .dropDestination(for: URL.self) { files, _ in
            guard let file = files.first(where: { $0.pathExtension.lowercased() == "json" }) else { return false }
            install(file)
            return true
        } isTargeted: { isTargeted = $0 }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.prompt = language.text("加入")
        guard panel.runModal() == .OK, let file = panel.url else { return }
        install(file)
    }

    private func install(_ file: URL) {
        do {
            let pet = try controller.installPet(from: file)
            failed = false
            result = language.format("已加入並換成「%@」", language.text(pet.name))
        } catch let problem as NotchPetProblem {
            failed = true
            result = language.format("無法加入：%@", problem == .duplicateID
                ? language.text("和內建角色的 id 相同") : problem.message(in: language))
        } catch {
            failed = true
            result = language.format("無法加入：%@", error.localizedDescription)
        }
    }
}
