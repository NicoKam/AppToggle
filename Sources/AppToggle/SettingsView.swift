import AppKit
import AppToggleCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var engine: RuleEngine
    @ObservedObject var login: LoginSettings
    @ObservedObject var access: WindowAccessSettings
    var select: (UUID?) -> Void
    var record: (UUID) -> Void
    var cancel: () -> Void
    var clear: (UUID) -> Void

    @State private var highlighted: UUID?
    @State private var detailedRule: UUID?
    @State private var helpHovered = false
    private static let helpItems = [
        "设置修改会自动保存。",
        "打开设置快捷键默认未设置，仅打开 AppToggle 的设置窗口，无需辅助功能权限。",
        "快捷键需包含 Command、Control 或 Option，Shift 可选。",
        "按 Esc 取消录制，原快捷键不变。",
        "关闭设置窗口后，快捷键继续运行。",
        "退出 AppToggle 后，快捷键停止运行。",
        "从 Raycast 迁移时，先停用相同的快捷键；AppToggle 不会修改 Raycast 配置。",
        "快捷键旁的绿勾表示已注册；若按键没反应，检查其他应用的同键绑定。"
    ]
    private static let helpText = helpItems.joined(separator: "\n")

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            settingsShortcutRow
            Divider()
            HStack {
                Text("应用快捷键").font(.title3.weight(.semibold))
                Spacer()
                if engine.recording != nil {
                    Button("取消", action: cancel).accessibilityIdentifier("cancel-recording")
                }
                Button { select(nil) } label: { Label("添加应用", systemImage: "plus") }
                    .accessibilityIdentifier("add-app")
            }
            .frame(height: 24)
            if let storageIssue = engine.storageIssue {
                Label(storageIssue, systemImage: "externaldrive.badge.exclamationmark")
                    .font(.caption).foregroundStyle(.orange)
            }
            rulesList
            Divider()
            HStack(spacing: 8) {
                loginRow
                Spacer(minLength: 8)
                windowAccessRow
                Image(systemName: "questionmark.circle").foregroundStyle(.secondary)
                    .accessibilityHint(Self.helpText)
                    .accessibilityLabel("AppToggle 使用帮助")
                    .onHover { helpHovered = $0 }
                    .onDisappear { helpHovered = false }
                    .overlay(alignment: .bottomTrailing) {
                        if helpHovered {
                            helpBubble.offset(x: 8, y: -20).allowsHitTesting(false)
                        }
                    }
            }
        }
        .controlSize(.small)
        .padding(12)
        .frame(minWidth: 520, minHeight: 280)
        .overlay(alignment: .top) {
            if let notice = engine.notice {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: notice.kind == .bindingFailure ? "exclamationmark.triangle.fill" : "info.circle")
                    Text(notice.message).font(.caption).lineLimit(3)
                }
                .padding(8).frame(maxWidth: 360, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                .shadow(radius: 3).padding(.top, 44)
                .help(notice.message).allowsHitTesting(false)
                .accessibilityIdentifier("rule-notice")
            }
        }
    }

    private var helpBubble: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Self.helpItems, id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("•").frame(width: 8, alignment: .leading)
                    Text(item).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
            .font(.callout).foregroundStyle(.primary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12).padding(.bottom, 7)
            .frame(width: 400, alignment: .leading)
            .background(.regularMaterial, in: HelpBubbleShape())
            .shadow(color: .black.opacity(0.15), radius: 3, x: 0, y: 2)
            .accessibilityHidden(true)
    }
    private var windowAccessRow: some View {
        HStack(spacing: 6) {
            if access.status == .trusted {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    .accessibilityLabel("辅助功能已授权")
                    .accessibilityIdentifier("window-access-granted")
                    .help("辅助功能已授权。仅读取窗口角色、最小化和全屏状态并恢复窗口，不读取内容。")
            } else {
                Button("授权…") {
                    cancel()
                    DispatchQueue.main.async { access.request() }
                }
                .accessibilityIdentifier("request-window-access")
                .help("前往系统辅助功能设置。若此前已允许但仍未生效，请查看当前状态，不要反复删除记录。可关闭设置稍后处理，本次不会循环打开或弹系统授权请求。")
            }
            if let issue = access.issue {
                Text("无法打开设置").font(.caption).foregroundStyle(.orange).help(issue)
                    .accessibilityIdentifier("window-access-error")
            }
        }
    }



    private var settingsShortcutRow: some View {
        let id = engine.settingsShortcutID
        let activity = engine.settingsShortcutActivity
        let recording = engine.recording == id
        let details = engine.details(for: id)
        let state = engine.settingsShortcut == nil ? "未设置" : activityLabel(activity)
        return HStack(spacing: 6) {
            Image(systemName: "gearshape").frame(width: 24).foregroundStyle(.secondary)
            Text("打开设置快捷键").frame(maxWidth: .infinity, alignment: .leading)
            shortcutControl(engine.settingsShortcut, id: id, name: "打开设置", identifier: "settings")
            Button { detailedRule = id } label: {
                statusIcon(activity, recording: recording, hasIssue: !details.isEmpty)
            }
            .buttonStyle(.plain).frame(width: 24, height: 24)
            .accessibilityLabel("打开设置快捷键：\(recording ? "正在录制" : state)")
            .accessibilityIdentifier("status-settings")
            .help(details.isEmpty ? "\(state)；仅打开 AppToggle 设置，无需辅助功能权限。" : details.joined(separator: "\n"))
            .popover(isPresented: Binding(get: { detailedRule == id }, set: { if !$0 { detailedRule = nil } })) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("打开 AppToggle 设置").font(.headline)
                    Text(state).font(.caption).foregroundStyle(.secondary)
                    Text("默认不占用按键，无需辅助功能权限。").font(.caption)
                    ForEach(details.indices, id: \.self) { index in
                        Text(details[index]).font(.caption).foregroundStyle(.orange)
                    }
                    if activity == .registrationFailed, engine.settingsShortcut != nil {
                        Button("重试注册") { engine.retrySettingsShortcut() }
                    }
                }
                .padding(12).frame(width: 320, alignment: .leading)
            }
        }
        .padding(6)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings-shortcut-row")
    }

    private func shortcutControl(_ chord: KeyChord?, id: UUID, name: String, identifier: String) -> some View {
        let recording = engine.recording == id
        return HStack(spacing: 0) {
            Button { record(id) } label: {
                Text(recording ? "按下快捷键" : chord.map { String(describing: $0.shortcut) } ?? "录制快捷键")
                    .lineLimit(1).frame(width: 92, height: 18)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(name) 快捷键")
            .accessibilityIdentifier("record-\(identifier)")
            .help("按键组合：Command、Control 或 Option；可加 Shift。")
            Group {
                if chord != nil {
                    Button { clear(id) } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel("清除 \(name) 快捷键")
                        .accessibilityIdentifier("clear-\(identifier)")
                        .help("清除快捷键")
                } else { Color.clear.accessibilityHidden(true) }
            }
            .frame(width: 16, height: 18)
        }
        .padding(.horizontal, 6).frame(width: 120, height: 24)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
        .overlay {
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(recording ? Color.accentColor : Color.secondary.opacity(0.35), lineWidth: recording ? 2 : 1)
                .allowsHitTesting(false)
        }
    }

    private var rulesList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if engine.rules.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "keyboard").font(.system(size: 24)).foregroundStyle(.secondary)
                        Text("添加应用并录制快捷键").foregroundStyle(.secondary)
                    }
                    .padding(18).frame(maxWidth: .infinity)
                    .accessibilityIdentifier("empty-rules")
                } else {
                    LazyVStack(spacing: 6) {
                        ForEach(engine.rules) { rule in
                            ruleRow(rule).id(rule.id)
                        }
                    }
                    .padding(2)
                }
            }
            .onChange(of: engine.notice?.id) { _ in
                highlighted = engine.notice?.focus
                if let highlighted { proxy.scrollTo(highlighted, anchor: .center) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func ruleRow(_ rule: AppRule) -> some View {
        let activity = engine.activity(for: rule)
        let missing = engine.needsReplacement(rule.id)
        let details = engine.details(for: rule.id)
        let recording = engine.recording == rule.id
        let statusText = recording ? "正在录制，旧绑定保留" : activityLabel(activity)
        return HStack(spacing: 6) {
            Toggle("启用 \(rule.name)", isOn: Binding(get: { rule.enabled }, set: { engine.setEnabled($0, id: rule.id) }))
                .toggleStyle(.checkbox).labelsHidden()
                .frame(width: 20, height: 24)
                .accessibilityIdentifier("enabled-\(rule.bundleID)")
            Group {
                if missing { Image(systemName: "app.dashed").resizable().scaledToFit().foregroundStyle(.secondary).padding(3) }
                else { Image(nsImage: NSWorkspace.shared.icon(forFile: rule.path)).resizable().scaledToFit() }
            }
            .frame(width: 24, height: 24).accessibilityHidden(true)
            Button { detailedRule = rule.id } label: {
                Text(rule.name).lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .frame(height: 24)
            .help("\(rule.name)\n\(rule.bundleID)\n\(rule.path)\n点击查看详情")
            .accessibilityIdentifier("details-\(rule.bundleID)")
            .popover(isPresented: Binding(get: { detailedRule == rule.id }, set: { if !$0 { detailedRule = nil } })) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(rule.name).font(.headline)
                    Text(rule.bundleID).font(.caption)
                    Text(rule.path).font(.caption).textSelection(.enabled)
                    Text(activityLabel(activity)).font(.caption).foregroundStyle(.secondary)
                    ForEach(details.indices, id: \.self) { index in
                        Text(details[index]).font(.caption).foregroundStyle(.orange)
                    }
                    if activity == .registrationFailed, rule.chord != nil {
                        Button("重试注册") { engine.setEnabled(true, id: rule.id) }
                            .accessibilityIdentifier("detail-retry-\(rule.bundleID)")
                    }
                    Button("重新选择应用…") { detailedRule = nil; select(rule.id) }
                        .accessibilityIdentifier("detail-repair-\(rule.bundleID)")
                }
                .padding(12).frame(width: 320, alignment: .leading)
                .accessibilityIdentifier("rule-details")
            }
            shortcutControl(rule.chord, id: rule.id, name: rule.name, identifier: rule.bundleID)
            Button { detailedRule = rule.id } label: {
                statusIcon(activity, recording: recording, hasIssue: missing || !details.isEmpty)
            }
            .buttonStyle(.plain).frame(width: 24, height: 24)
            .accessibilityLabel("\(rule.name)：\(statusText)")
            .accessibilityIdentifier("status-\(rule.bundleID)")
            .help(details.isEmpty ? statusText : "\(statusText)\n\(details.joined(separator: "\n"))")
            Button(role: .destructive) { engine.delete(rule.id) } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .frame(width: 22, height: 24)
                .help("删除 \(rule.name) 的规则").accessibilityLabel("删除 \(rule.name)")
                .accessibilityIdentifier("delete-\(rule.bundleID)")
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            if highlighted == rule.id { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 1) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rule-\(rule.bundleID)")
    }

    private func statusIcon(_ activity: RuleActivity, recording: Bool, hasIssue: Bool) -> some View {
        Group {
            if hasIssue {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } else {
                switch activity {
                case .registered, .received:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .registrationFailed:
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                case .disabled:
                    Image(systemName: "pause.circle").foregroundStyle(.secondary)
                case .needsShortcut:
                    Image(systemName: recording ? "record.circle" : "circle.dashed").foregroundStyle(.secondary)
                case .inProgress:
                    ProgressView().controlSize(.mini)
                }
            }
        }
        .font(.system(size: 13)).frame(width: 20, height: 20)
    }

    private func activityLabel(_ activity: RuleActivity) -> String {
        switch activity {
        case .disabled: "已停用"
        case .needsShortcut: "未设置快捷键"
        case .registrationFailed: "快捷键注册失败"
        case .registered: "快捷键已注册，尚未收到按键"
        case .received: "已收到快捷键"
        case .inProgress: "正在切换…"
        }
    }

    private var loginRow: some View {
        HStack(spacing: 6) {
            Toggle("登录时启动", isOn: Binding(get: { login.status == .enabled }, set: { login.setEnabled($0) }))
                .toggleStyle(.checkbox)
                .disabled(login.status == .unknown || login.status == .awaitingApproval)
                .accessibilityIdentifier("login-enable")
                .help(loginLabel)
                .contextMenu { Button("打开登录项设置") { SMAppService.openSystemSettingsLoginItems() } }
            if login.issue != nil || login.status == .awaitingApproval || login.status == .unavailable || login.status == .unknown {
                Text(login.issue == nil ? loginLabel : "请求失败").font(.caption).foregroundStyle(.orange)
                    .help(login.issue ?? loginLabel).accessibilityIdentifier("login-state")
                Button("系统设置…") { SMAppService.openSystemSettingsLoginItems() }
                if login.status == .awaitingApproval { Button("撤销") { login.setEnabled(false) } }
            }
        }
    }

    private var loginLabel: String {
        switch login.status {
        case .disabled: "未注册登录启动"
        case .enabled: "登录启动已启用"
        case .awaitingApproval: "待批准"
        case .unavailable: "未找到登录项"
        case .unknown: "状态未知"
        }
    }
}

private struct HelpBubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let bottom = rect.maxY - 7
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 8, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - 8, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + 8), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: bottom - 8))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - 8, y: bottom), control: CGPoint(x: rect.maxX, y: bottom))
        path.addLine(to: CGPoint(x: rect.maxX - 15, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - 22, y: bottom))
        path.addLine(to: CGPoint(x: rect.minX + 8, y: bottom))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: bottom - 8), control: CGPoint(x: rect.minX, y: bottom))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + 8))
        path.addQuadCurve(to: CGPoint(x: rect.minX + 8, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
