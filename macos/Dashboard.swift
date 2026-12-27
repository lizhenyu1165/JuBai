import SwiftUI

enum DesktopState:Equatable {
    case unavailable, closed, open
    var status:String {
        switch self { case .unavailable:return "未安装"; case .closed:return "未启动"; case .open:return "运行中" }
    }
    var identityPrompt:String { "请在桌面版头像处确认" }
    static func classify(installed:Bool,appPaths:[String]) -> Self {
        if appPaths.contains(where:{ path in Endpoint.desktops.contains(where:{$0.path==path}) }) { return .open }
        return installed ? .closed : .unavailable
    }
    @MainActor static func read() -> Self {
        // Inspect only the official desktop application's process registration.
        // The CLI and background helpers are deliberately not identity sources.
        let apps = MacDesktop.apps
        return classify(installed:fm.fileExists(atPath:Endpoint.desktop.path),appPaths:apps.compactMap {
            $0.isTerminated ? nil : $0.bundleURL?.standardizedFileURL.path
        })
    }
}
enum Job {
    case save, forget(String), add, swap(String,DesktopCycle), backup, check(URL)
    var changes: Bool { if case .swap = self { return true }; return false }
}
@MainActor final class Dashboard: ObservableObject {
    let engine:Engine
    @Published var options = Options()
    @Published var pair: Pair?
    @Published var busy = false
    @Published var scanning = false
    @Published var committing = false
    @Published var terminalRunning:Bool?
    @Published var expanded:String?
    var terminalStatus:String {
        switch terminalRunning { case true?:return "运行中"; case false?:return "未检测到运行"; default:return "运行状态未知" }
    }
    func identity(_ id:String)->AccountInfo? {
        item?.id == id ? item : pair?.primary.roster.first(where:{$0.id == id})
    }
    var latestBackup:Date? {
        guard let url = backups.first,let field = url.lastPathComponent.split(separator:"-").dropFirst().first,let seconds = TimeInterval(field) else { return nil }
        return Date(timeIntervalSince1970:seconds)
    }
    @Published var desktopState = DesktopState.closed
    var cliStatus:String {
        if scanning || initial { return "检测中" }
        return item == nil ? "未确认登录" : "已识别"
    }
    var detected:SavedLabel? {
        guard pair?.conflict == false, !initial, !scanning else { return nil }
        return current
    }
    var visiblePlan:String { detected == nil ? "" : SavedLabel.visiblePlan(item?.plan ?? "") }
    var needsSave:Bool { canChange && !isNative && detected?.saved == false }
    var canSwitch:Bool { canChange && detected != nil && !needsSave }
    var impact:String {
        if initial || scanning { return "正在检查本机登录…" }
        if errorReadingSettings { return "无法读取设置，已暂停切换。请检查权限后刷新。" }
        if pair?.conflict == true { return "本机登录信息不一致，已暂停切换。请在设置中查看诊断。" }
        if item == nil { return "请打开 Codex 检查登录，然后回到这里刷新。" }
        if !canChange { return "此账号暂时无法在橘白切换，请在 Codex 头像菜单中选择账号。" }
        return "这里显示本机登录，桌面版仅在共用登录时跟随。"
    }
    var notice:String {
        if initial || scanning { return "" }
        if desktopState == .unavailable { return "未找到 ChatGPT 应用，请检查安装位置。" }
        if !canChange { return impact }
        return ""
    }
    var switchedMessage:String { "本机账号已切换。请在 Codex 头像菜单确认账号后，再继续对话。" }
    @Published var page = Page.accounts
    @Published var status = ""
    @Published var issue = false
    @Published var progress:Double = 0
    @Published var phase = ""
    @Published var backups = [URL]()
    @Published var editor:SavedLabel?
    @Published var legacy = false
    @Published var legacyDemo = false
    @Published var pending:Job?
    @Published var initial = true
    var task:Task<Void,Never>?
    var errorReadingSettings = false
    let mock:Bool
    var item: AccountInfo? { pair?.primary.current }
    var current:SavedLabel? { item.map(options.label) }
    var isNative: Bool { pair?.primary.supports == true }
    var fileOK: Bool { pair?.ready == true && pair?.primary.fileSwitch == true && pair?.bundled.fileSwitch == true }
    var canChange: Bool { !errorReadingSettings && pair?.ready == true && (isNative || fileOK) }
    var choices:[SavedLabel] {
        if isNative {
            return (pair?.primary.roster ?? []).filter { $0.usable && $0.id != item?.id }.map(options.label)
        }
        return options.labels.filter { $0.saved && $0.id != item?.id }
    }
    var project:String { (try? engine.local.load())?.project ?? "" }
    init(mock:Bool = false,engine:Engine = Engine()) {
        self.mock = mock; self.engine = engine
        if mock { simulated() } else { poll() }
    }
    func simulated() {
        desktopState = .open; terminalRunning = false; expanded = nil
        let a = AccountInfo(id:digest("mock1"),mask:"h•••@example.com",plan:"Pro",personal:true,usable:true,detailEmail:"he@example.com")
        let b = AccountInfo(id:digest("mock2"),mask:"y•••@example.com",plan:"Pro",personal:true,usable:true)
        let report = Inspection(current:a,roster:[a],count:1,file:true)
        pair = Pair(primary:report,bundled:report,sameRoot:true)
        options.labels = [SavedLabel(id:a.id,mask:a.mask,title:"小禾",saved:true,plan:"Pro",savedAt:Date(timeIntervalSince1970:1798171120)),SavedLabel(id:b.id,mask:b.mask,title:"阿屿",saved:true,plan:"Pro",savedAt:Date(timeIntervalSince1970:1798161120))]
        initial = false
        backups = [URL(fileURLWithPath:"/mock/Codex-1798171200-example.cs2")]
    }
    func saveOptions(_ revised:Options) throws {
        guard !errorReadingSettings else { throw Issue("偏好文件异常，暂时禁止更改。") }
        if !mock { try engine.save(revised) }
        options = revised
    }
    func update(_ key:WritableKeyPath<Options,Bool>,_ value:Bool) {
        var copy = options; copy[keyPath:key] = value
        do { try saveOptions(copy); say("偏好设置已保存。") } catch { fail(error) }
    }
    func rename(_ label:SavedLabel) {
        var copy = options; copy.put(label)
        do { try saveOptions(copy); say("已更新账号资料。") } catch { fail(error) }
        editor = nil
    }
    func say(_ message:String,_ error:Bool = false) { issue = error; status = message }
    func fail(_ error:Error) {
        if error is CancellationError { say("已取消。已完成的官方浏览器授权请在客户端核对。") }
        else { say((error as? Issue)?.message ?? "未能完成。请检查本机权限、磁盘空间及钥匙串，再刷新核对。",true) }
    }
    func poll() {
        guard !mock && !legacy else { return }
        let state = DesktopState.read()
        if desktopState != state { desktopState = state }
        let running = Clients.terminalStatus(engine.main.exe)
        if terminalRunning != running { terminalRunning = running }
    }
    func refresh(clear:Bool = true) {
        guard !mock,!legacy,!scanning,!busy,editor == nil,pending == nil else { return }
        expanded = nil; poll(); scanning = true
        if clear { say("") }
        task = Task {
            await reload()
            scanning = false; initial = false; task = nil; poll()
        }
    }
    func reload() async {
        do { options = try engine.load(); errorReadingSettings = false }
        catch { errorReadingSettings = true; say("偏好设置无法读取，原文件已保留，切换已暂停。",true) }
        pair = await engine.pair()
        do { backups = try engine.history.list() } catch { fail(error) }
    }
    func beginSwitch(_ id:String) {
        guard !busy,!scanning,!mock,pending==nil,canSwitch else { return }
        do {
            // Snapshot before the alert, not after the user responds to it.
            let cycle=try DesktopCycle(MacDesktop())
            present(.swap(id,cycle))
        } catch { fail(error) }
    }
    func present(_ job:Job) {
        if job.changes && options.approved { execute(job) } else { pending = job }
    }
    func confirm() {
        guard let job = pending else { return }
        pending = nil
        execute(job)
    }
    func cancel() { if !committing { task?.cancel() } }
    func waitIdle() async throws {
        let end = ProcessInfo.processInfo.systemUptime + 300
        while Clients.running() {
            guard ProcessInfo.processInfo.systemUptime < end else { throw Issue("等待超时，未切换。请先退出客户端。") }
            phase = "请保存工作并退出 ChatGPT，关闭其他使用 Codex 的窗口和插件。无需退出登录。"
            try await Task.sleep(nanoseconds:750_000_000)
        }
        try await Task.sleep(nanoseconds:750_000_000)
        try Clients.idle()
    }
    func execute(_ job:Job) {
        guard !busy && !scanning && !mock else { return }
        expanded = nil; busy = true; say(""); phase = "正在预检"; progress = 0.04
        task = Task {
            do { try await perform(job) } catch { fail(error) }
            committing = true; phase = "刷新登录状态"; progress = 0.98
            await Task { await self.reload() }.value
            busy = false; committing = false; phase = ""; task = nil; poll()
        }
    }
    func perform(_ job:Job) async throws {
        let wait:Bool
        switch job { case .backup: wait = true; case .swap: wait = false; case .add: wait = isNative; default:wait = false }
        if wait { try await waitIdle() }
        try Task.checkCancellation()
        try engine.local.prepare(engine.local.root)
        let lease = try Lease(engine.local.root.appendingPathComponent("v2.lock"))
        defer { withExtendedLifetime(lease) {} }
        var runLock:Lease?
        if wait || job.changes { runLock = try Lease(engine.local.lock); try engine.local.invalidate() }
        defer { withExtendedLifetime(runLock) {} }
        let update: (Double)->Void = { [weak self] value in
            Task { @MainActor in
                guard let self,self.busy,!self.committing else { return }
                self.progress = 0.12 + 0.78*value
                self.phase = "正在处理增量备份  \(Int(value*100))%"
            }
        }
        var next = options
        switch job {
        case .save:
            guard var p = current,fileOK else { throw Issue("当前登录无法保存为个人文件副本。") }
            phase = "正在核对当前登录"
            try await engine.capture(p.id)
            p.saved = true; p.savedAt = Date(); next.put(p); try saveOptions(next)
            say("已将本人明确保存的副本存入本机钥匙串。")
        case .forget(let id):
            try Vault.forget(id)
            if let i = next.labels.firstIndex(where:{$0.id == id}) { next.labels[i].saved = false; next.labels[i].savedAt = nil }
            try saveOptions(next); say("已移除本工具的副本。当前登录和历史不变。")
        case .add:
            guard let p = current,canChange else { throw Issue("请先核对当前个人账号及目录。") }
            phase = "请在官方浏览器中登录另一账号"; progress = 0.45
            let added = try await engine.add(p.id,native:isNative)
            var label = next.label(added); label.saved = !isNative; label.savedAt = isNative ? nil : Date()
            next.put(label); try saveOptions(next); say("已添加账号。请核对备注后再切换。")
        case .backup:
            phase = "正在整理会话文件"
            try await engine.backup(update)
            say("加密增量备份已就绪，新增分块已校验。")
        case .check(let url):
            let count = try await engine.inspectBackup(url,update)
            say("校验通过，共 \(count) 个文件。")
        case .swap(let id,let cycle):
            guard let active = current,canSwitch,choices.contains(where:{$0.id == id}) else { throw Issue("登录状态已变化，请刷新。") }
            let verify: @MainActor (String) async -> Bool = { expected in
                (try? await self.engine.checked(expected)) != nil
            }
            do {
                if options.grace {
                    for n in (1...3).reversed() { phase = "\(n) 秒后开始切换，可按 Esc 取消"; try await Task.sleep(nanoseconds:1_000_000_000) }
                }
                phase = "正在核对本机登录"
                _ = try await engine.checked(active.id,file:!isNative)
                try engine.history.preflight()
                try await cycle.prepare { self.phase = $0 }
                phase = "核对源账号及历史目录"
                try await engine.change(from:active.id,to:id,canUpdateSaved:active.saved,progress:update) {
                    try Task.checkCancellation()
                    self.committing = true; self.phase = "正在切换并核对账号"; self.progress = 0.94
                }
            } catch {
                committing = true
                phase = "正在核对原账号和应用状态"
                let recovery = await cycle.finish(expected:active.id,success:false,verify:verify)
                let cancelled = error is CancellationError
                let reason = cancelled ? "已取消切换。" : (error as? Issue)?.message ?? "切换未完成，请检查登录和备份。"
                say(reason + recovery,!cancelled || recovery.contains("未自动") || recovery.contains("未能"))
                return
            }
            if !isNative, let i = next.labels.firstIndex(where:{$0.id == active.id}) { next.labels[i].savedAt = Date() }
            next.approved = true
            var warning = ""
            do { try saveOptions(next) } catch { warning = "未能保存设置。" }
            if cycle.wasOpen { phase = "核对账号并恢复原桌面应用" }
            let result = await cycle.finish(expected:id,success:true,verify:verify)
            let message = cycle.wasOpen ? switchedMessage : "本机账号已切换。下次打开 Codex 时，请在头像菜单确认账号。"
            say(message + warning + result,!warning.isEmpty || !result.isEmpty)
        }
    }
    func desktop() {
        guard !mock,!busy else { return }
        let control=MacDesktop()
        Task {
            do {
                if let running=try control.current() {
                    guard MacDesktop.trusted(running.path,pid:running.pid),
                          let app=MacDesktop.apps.first(where:{$0.processIdentifier==running.pid}) else { throw Issue("请核对桌面应用。") }
                    _ = app.activate()
                } else { try await control.openOnce(Endpoint.desktop) }
                say("请在 Codex 头像菜单确认当前账号。")
            } catch { say("无法打开 Codex，请检查桌面应用是否安装在应用程序目录中。",true) }
        }
    }
    func launch(_ resume:Bool) {
        guard !mock else { return }
        do {
            try engine.local.prepare(engine.local.root)
            let gate = try Lease(engine.local.lock)
            let file = try engine.terminalFile(project,resume:resume)
            withExtendedLifetime(gate) {}
            NSWorkspace.shared.open([file],withApplicationAt:terminal,configuration:.init()) { _,error in
                Task { @MainActor in if error != nil { self.say("终端打开失败，请检查系统权限。",true) } }
            }
            say(resume ? "在官方列表中选择有权继续的会话，并核对工作目录。" : "已请求终端启动默认环境的 Codex。")
        } catch { fail(error) }
    }
}
