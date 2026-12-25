import SwiftUI
import CryptoKit

enum Page: String, CaseIterable {
    case accounts = "账号", backup = "会话备份", settings = "偏好设置"
    var icon: String { switch self { case .accounts: return "person.2.fill"; case .backup: return "archivebox.fill"; case .settings: return "gearshape.fill" } }
}
enum Action: Equatable { case login, select, launch, resume, backup, verify }
@MainActor final class Model: ObservableObject {
    @Published var settings = Settings()
    @Published var page = Page.accounts
    @Published var demo = false
    @Published var running = false
    @Published var issue = false
    @Published var status = ""
    @Published var phase = ""
    @Published var progress = 0.0
    @Published var editor: Profile?
    @Published var viewer: Snapshot?
    @Published var files = [URL]()
    @Published var committing = false
    @Published var blocked = false
    @Published var verified: UUID?
    private var operation: Task<Void,Never>?
    private var retry: (() -> Void)?
    private var sample = [UUID:[Snapshot]]()
    let local: Local
    var busy: Bool { !phase.isEmpty }
    var canRetry: Bool { retry != nil && issue }
    var installed: Bool { demo || fm.isExecutableFile(atPath:cli.path) }
    init(demo: Bool = false, local: Local = .live) {
        self.local = local
        reset(demo)
    }
    func reset(_ demo: Bool) {
        self.demo = demo; blocked = false; verified = nil; sample = [:]; files = []; running = false
        report("")
        if demo {
            let a = Profile(name:"小禾",note:"日常开发 · 个人项目",fingerprint:"demo1",hint:"h•••@example.com",plan:"Pro")
            let b = Profile(name:"阿屿",note:"设计与原型",fingerprint:"demo2",hint:"y•••@example.com",plan:"Pro")
            settings = Settings(profiles:[a,b],active:a.id,project:"/mock/Studio",autoLaunch:true)
            settings.profiles[0].space = settings.common; settings.profiles[1].space = settings.common
            verified = a.id
            sample[a.id] = [Snapshot(owner:a.id,threads:[Transcript(id:"sample",title:"整理项目目录",messages:["你\n请帮我整理项目说明。","Codex\n已按安装、运行和测试三个部分整理完成。"])])]
        } else {
            do { settings = try local.load() }
            catch { settings = Settings(); blocked = true; report("设置无法读取。已停止写入，请检查文件后重新打开。",error:true) }
        }
        refresh()
    }
    func refresh() {
        if !demo && !busy && fm.fileExists(atPath:local.lock.path) {
            running = (try? Lease(local.lock)) == nil
        }
    }
    func reloadFiles() {
        files = []
        guard let p = settings.current else { return }
        if demo { files = (sample[p.id] ?? []).map { URL(fileURLWithPath:"/demo/\(Int($0.date.timeIntervalSince1970))-\($0.id)\($0.sender == nil ? "" : "-handoff").csb") } }
        else { do { files = try local.backups(p.id) } catch { report("无法读取备份目录。",error:true) } }
    }
    func persist(_ next: Settings) throws {
        guard !blocked else { throw Issue("设置文件不可用，写入已停止。") }
        if !demo { try local.save(next) }
        settings = next
    }
    func report(_ text: String, error: Bool = false, again: (() -> Void)? = nil) {
        issue = error; retry = again; status = text
    }
    func retryNow() { retry?() }
    func edit(_ original: Profile, preferShared: Bool? = nil) {
        var p = original
        var next = settings
        let fresh = !next.profiles.contains(where:{$0.id == p.id})
        if fresh { p.space = next.common; if let preferShared { next.insistShared = preferShared } }
        next.put(p)
        do {
            try persist(next); editor = nil; report("已保存账号备注。")
            if fresh { run(.login,p) }
        } catch { report("未能保存别名，请检查目录权限。",error:true); editor = nil }
    }
    func choose() {
        if demo { report("演示模式使用示例项目，不会访问文件。"); return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.allowsMultipleSelection = false
        panel.prompt = "选择项目"
        if panel.runModal() == .OK, let url = panel.url {
            var next = settings
            next.project = url.resolvingSymlinksInPath().path
            do {
                _ = try local.project(next)
                try persist(next); report("后续启动将使用所选项目。")
            } catch { report("项目不可用，请选择可读的本机文件夹。",error:true) }
        }
    }
    func auto(_ value: Bool) {
        var next = settings; next.autoLaunch = value
        do { try persist(next); report("偏好设置已保存。") }
        catch { report("设置未能写入，请检查权限。",error:true) }
    }
    func cancel() { if !committing { operation?.cancel() } }
    func policy(_ enabled: Bool) {
        var next = settings; next.insistShared = enabled
        do { try persist(next); report("仅对后续添加或共用环境登录生效，已有历史不会迁移。") }
        catch { report("无法保存设置。",error:true) }
    }
    func deliver(_ draft: Snapshot, to target: UUID, text: String) throws {
        guard let current = settings.current, current.id == draft.owner,
              settings.profiles.contains(where:{$0.id == target && $0.linked}) else { throw Issue("账号状态已变化，请重新选择。") }
        let copy = try draft.handoff(to:target,from:current.name,text:text)
        if demo { sample[target,default:[]].insert(copy,at:0) }
        else {
            let key = try archiveKey(target,create:try local.backups(target).isEmpty)
            _ = try local.store(copy,key:key)
        }
        viewer = nil
        report("已保存在接收人的「会话备份」里。交接文字不会自动发送。")
    }
    func stage(_ t: String,_ v: Double) { phase = t; progress = v }
    func run(_ action: Action, _ p: Profile) {
        guard !busy && !blocked else { return }
        report("")
        stage(action == .select ? "切换前预检 · \(p.name)" : "检查本机环境",0.12)
        operation = Task {
            defer { phase = ""; committing = false; operation = nil; refresh() }
            do {
                try await perform(action,p)
            } catch is CancellationError {
                if action == .login || (!demo && settings.insistShared && action == .select) {
                    verified = nil
                    report("已停止操作。若浏览器已完成授权，请核对登录，必要时重新登录原账号。")
                } else { report("操作已取消，原选择保留。") }
            } catch {
                verified = nil
                report((error as? Issue)?.message ?? "操作未完成。请检查本机权限、CLI 和钥匙串后重试。",error:true,again:{ [weak self] in if let self, let latest = self.settings.profiles.first(where: { $0.id == p.id }) { self.run(action,latest) } })
            }
        }
    }
    func perform(_ action: Action,_ p: Profile) async throws {
        guard installed else { throw Issue("未找到 ChatGPT 随附的 Codex CLI，请检查应用安装位置。") }
        let launch = action == .launch || action == .resume || (action == .select && settings.autoLaunch)
        var lease: Lease?
        defer { withExtendedLifetime(lease) {} }
        if !demo {
            try local.prepare(local.root)
            lease = try Lease(local.lock)
            try local.invalidate()
            if launch {
                _ = try local.project(settings)
                guard fm.fileExists(atPath:terminal.path) else { throw Issue("找不到 macOS 终端。") }
            }
        }
        try await Task.sleep(nanoseconds: action == .select ? 850_000_000 : 200_000_000)
        stage("核对账号与登录状态",0.38)
        var checked = p
        var server: Bridge?
        var oldSlot: LoginSlot?
        var newSlot: LoginSlot?
        var selectAfterLogin = false
        var browserChanged = false
        let otherInSpace = settings.profiles.contains { $0.id != p.id && $0.linked && $0.environment == p.environment }
        defer { server?.close(); committing = false }
        if demo {
            try await Task.sleep(nanoseconds:500_000_000)
            if !p.linked { checked.fingerprint = p.id.uuidString; checked.hint = "d•••@example.com"; checked.plan = "Pro" }
            if action == .backup {
                guard let source = sample[p.id]?.first(where:{$0.sender == nil}) else { throw Issue("这个模拟账号还没有文字会话。") }
                stage("模拟加密备份",0.72)
                try await Task.sleep(nanoseconds:500_000_000)
                sample[p.id,default:[]].insert(Snapshot(owner:p.id,threads:source.threads),at:0)
                reloadFiles(); report("已创建演示备份，仅保存在内存。"); return
            }
        } else {
            var rpc = try Bridge(local:local,id:p.environment)
            server = rpc
            try await rpc.start()
            var slots: [LoginSlot]?
            if otherInSpace && [.login,.select,.verify].contains(action) {
                slots = try? await rpc.slots()
                try Task.checkCancellation()
            }
            if action == .login && otherInSpace && slots == nil && !p.linked && !settings.insistShared {
                // Keep one-click selection when the installed server lacks native saved logins.
                checked.space = nil
                var revised = settings; revised.put(checked); try persist(revised)
                rpc.close()
                rpc = try Bridge(local:local,id:checked.id)
                server = rpc
                try await rpc.start()
            }
            var found: Identity?
            if action == .login {
                if let before = slots {
                    guard let active = before.first(where:{ $0.active }) else { throw Issue("无法识别共用环境的当前工作区，请先核对原登录。") }
                    stage("请在浏览器添加「\(p.name)」",0.48)
                    try await rpc.login(adding:true) { NSWorkspace.shared.open($0) }
                    guard let after = try await rpc.slots(), after.contains(where:{$0.id == active.id && $0.active}) else {
                        throw Issue("登录状态已改变，请先核对原账号。")
                    }
                    let candidates = after.filter { slot in
                        p.linked ? slot.identity.fingerprint == p.fingerprint :
                            !settings.profiles.contains(where:{$0.fingerprint == slot.identity.fingerprint})
                    }
                    guard candidates.count == 1 else { throw Issue("无法唯一确认新账号。请确认浏览器选择了正确的另一账号。") }
                    found = candidates[0].identity
                } else {
                    stage("请在浏览器中登录「\(p.name)」",0.48)
                    try await rpc.login { NSWorkspace.shared.open($0) }
                    selectAfterLogin = otherInSpace && checked.space != nil
                    browserChanged = selectAfterLogin
                }
            } else if action == .select && otherInSpace {
                if let list = slots {
                    let matches = list.filter { $0.identity.fingerprint == p.fingerprint }
                    guard matches.count == 1, let active = list.first(where:{$0.active}) else {
                        throw Issue("未找到可用的已存登录或工作区，请通过账号菜单重新登录。")
                    }
                    if !matches[0].active {
                        newSlot = matches[0]; oldSlot = active; found = matches[0].identity
                    }
                } else if settings.insistShared {
                    browserChanged = true
                    stage("共用目录需要浏览器重新授权「\(p.name)」",0.48)
                    try await rpc.login { NSWorkspace.shared.open($0) }
                } else {
                    throw Issue("共用环境的多账号接口不可用。可在偏好设置中允许共用目录重新登录。")
                }
            } else if action == .verify && !p.linked, let list = slots {
                let unbound = list.filter { slot in !settings.profiles.contains(where:{$0.fingerprint == slot.identity.fingerprint}) }
                if unbound.count == 1 { found = unbound[0].identity }
            }
            if found == nil { found = try await rpc.identity() }
            guard let identity = found else { throw Issue("未找到此别名的登录。请点账号右侧菜单，使用浏览器登录。") }
            checked = try identity.check(checked,in:settings)
            if action == .backup {
                let snap = try await rpc.snapshot(p.id) { n in self.stage("正在读取第 \(n) 个会话",0.52) }
                try Task.checkCancellation()
                stage("加密并保存文字备份",0.9)
                let key = try archiveKey(p.id,create:try local.backups(p.id).isEmpty)
                _ = try local.store(snap,key:key)
                reloadFiles(); report("已加密备份 \(snap.threads.count) 个会话。"); return
            }
        }
        if !browserChanged {
        stage(action == .select ? "预检通过，即将切换到「\(p.name)」" : "确认本地状态",0.8)
        try await Task.sleep(nanoseconds:action == .select ? 1_100_000_000 : 180_000_000)
        try Task.checkCancellation()
        }
        committing = true
        stage("正在确认最终状态",0.93)
        let prior = settings
        do {
            if let newSlot, let server { checked = try await server.activate(newSlot).check(checked,in:settings) }
            var next = settings
            next.put(checked)
            if action == .select || next.active == nil || selectAfterLogin { try next.select(checked) }
            if launch && next.active != p.id { throw Issue("账号选择已更改，请重新启动。") }
            try persist(next)
            verified = p.id
            if action == .select { files = [] }
            if launch && !demo {
                let command = try local.makeCommand(next,resume:action == .resume || (action == .select && otherInSpace))
                lease = nil
                try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                    NSWorkspace.shared.open([command],withApplicationAt:terminal,configuration:.init()) { app, error in
                        if app != nil && error == nil { c.resume() } else { c.resume(throwing:Issue("启动失败。")) }
                    }
                }
            }
        } catch {
            if !demo { try? local.invalidate() }
            if browserChanged {
                throw Issue("浏览器授权已完成，请核对当前账号。若终端未打开，可重新启动。")
            }
            let restored = (try? persist(prior)) != nil
            if let oldSlot, let server {
                guard (try? await server.activate(oldSlot)) != nil, restored else {
                    throw Issue("无法确认回退结果。请先核对原账号，必要时重新登录。")
                }
                throw Issue("切换未完成，已恢复原账号。请检查登录和终端权限。")
            }
            throw error
        }
        if launch { report(demo ? "模拟完成，未启动真实终端。" : "已请求终端打开「\(p.name)」，请在终端确认启动结果。") }
        else if action == .select { report("已切换到「\(p.name)」。可从账号页切回上一个账号。") }
        else if checked.space == nil && action == .login { report("官方未开放多账号切换，已建立独立环境。可用文字交接继续工作。") }
        else { report("已核对「\(p.name)」的本地登录。") }
    }
    func show(_ url: URL) {
        guard let id = settings.active else { return }
        if demo { viewer = sample[id]?.first(where:{url.lastPathComponent.contains($0.id.uuidString)}); return }
        do { viewer = try local.read(url,id:id,key:archiveKey(id,create:false)) }
        catch { report("解密失败。请检查钥匙串或选择其他备份，原文件已保留。",error:true) }
    }
}
