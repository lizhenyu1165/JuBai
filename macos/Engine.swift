import Foundation
import AppKit
import CryptoKit
import Security

enum Clients {
    static func running() -> Bool { busy() }
    // Only discount helpers under the exact original application that also
    // descend from its live PID. Never ignore an independent terminal or IDE.
    static func belongs(_ pid:pid_t,path:String,to app:DesktopInstance) -> Bool {
        guard path.hasPrefix(app.path.path+"/Contents/") else { return false }
        var child=pid
        for _ in 0..<24 {
            if child==app.pid { return true }
            guard child>1 else { return false }
            var mib:[Int32]=[CTL_KERN,KERN_PROC,KERN_PROC_PID,child]
            var info=kinfo_proc(), len=MemoryLayout<kinfo_proc>.size
            guard sysctl(&mib,4,&info,&len,nil,0)==0,len>0,
                  info.kp_eproc.e_ucred.cr_uid==getuid() else { return false }
            if info.kp_eproc.e_tdev != -1 && info.kp_eproc.e_tdev != 0 { return false }
            child=info.kp_eproc.e_ppid
        }
        return false
    }
    // Chromium crash reporters may outlive the UI and are not login clients.
    // Require the exact packaged helper location and its running code signature.
    static func reporterLocation(_ path:String)->Bool {
        path.range(of:#"^/Applications/(ChatGPT|Codex)\.app/Contents/Frameworks/(Codex|Electron|ChatGPT) Framework\.framework/Versions/[A-Za-z0-9.]+/Helpers/browser_crashpad_handler$"#,options:.regularExpression) != nil
    }
    static func reporter(_ pid:pid_t,path:String) -> Bool {
        guard reporterLocation(path) else { return false }
        var code:SecCode?, req:SecRequirement?
        let flags=SecCSFlags(rawValue:0)
        let attrs=[kSecGuestAttributePid as String:NSNumber(value:pid)] as CFDictionary
        let rule="anchor apple generic and identifier \"browser_crashpad_handler\""
        guard SecCodeCopyGuestWithAttributes(nil,attrs,flags,&code)==errSecSuccess,let code,
              SecRequirementCreateWithString(rule as CFString,flags,&req)==errSecSuccess,let req else { return false }
        return SecCodeCheckValidity(code,flags,req)==errSecSuccess && OfficialPublisher.running(code)
    }
    static func busy(desktop:DesktopInstance?=nil,ownRPC:pid_t?=nil) -> Bool {
        guard let ids=clients(ownRPC:ownRPC) else { return true }
        return ids.contains { pid,path in
            guard let desktop else { return true }
            return !belongs(pid,path:path,to:desktop)
        }
    }
    static func clients(ownRPC:pid_t?=nil) -> [pid_t:String]? {
        var result=[pid_t:String]()
        let cap = Int(proc_listallpids(nil,0)) + 256
        if cap <= 256 { return nil }
        var pids = [Int32](repeating:0,count:cap)
        let n = proc_listallpids(&pids,Int32(cap*MemoryLayout<Int32>.size))
        guard n > 0,n < cap else { return nil }
        var buf = [CChar](repeating:0,count:4096)
        for pid in pids.prefix(Int(n)) where pid != getpid() && pid > 0 {
            guard proc_pidpath(pid,&buf,4096) > 0 else { continue }
            let path = String(cString:buf)
            let name = (path as NSString).lastPathComponent.lowercased()
            if ["chatgpt","codex","codex-cli","codex-app-server"].contains(name) || path.contains("/ChatGPT.app/Contents/") || path.contains("/Codex.app/Contents/") {
                if pid==ownRPC { continue }
                if name=="browser_crashpad_handler",reporter(pid,path:path) { continue }
                result[pid]=path
            }
        }
        return result
    }
    // Only a Codex executable attached to a controlling terminal counts.
    // Do not read command lines, environment contents, or terminal output.
    static func terminalStatus(_ executable:URL) -> Bool? {
        let cap = Int(proc_listallpids(nil,0)) + 256
        guard cap > 256 else { return nil }
        var pids = [Int32](repeating:0,count:cap)
        let count = proc_listallpids(&pids,Int32(cap*MemoryLayout<Int32>.size))
        guard count > 0,count < cap else { return nil }
        var buf = [CChar](repeating:0,count:4096)
        for pid in pids.prefix(Int(count)) where pid > 0 {
            guard proc_pidpath(pid,&buf,4096) > 0 else { continue }
            let path = String(cString:buf)
            guard path == executable.path || path == cli.path else { continue }
            var mib:[Int32] = [CTL_KERN,KERN_PROC,KERN_PROC_PID,pid]
            var info = kinfo_proc(),len = MemoryLayout<kinfo_proc>.size
            guard sysctl(&mib,4,&info,&len,nil,0) == 0,len > 0,info.kp_eproc.e_ucred.cr_uid == getuid() else { continue }
            if info.kp_eproc.e_tdev != -1 && info.kp_eproc.e_tdev != 0 { return true }
        }
        return false
    }
    static func idle() throws {
        if running() { throw Issue("客户端仍在运行，请保存工作并退出 ChatGPT，关闭其他正在使用 Codex 的窗口和插件后重试。") }
    }
}
struct SavedLabel: Codable, Identifiable {
    let id:String
    var mask:String
    var title:String = ""
    var saved:Bool = false
    var plan:String = ""
    var savedAt:Date?
    var avatar:String?
    var displayName:String { title.isEmpty ? "我的账号" : title }
    static func visiblePlan(_ value:String) -> String {
        let s = value.trimmingCharacters(in:.whitespacesAndNewlines)
        return ["","unknown","none","null","n/a"].contains(s.lowercased()) ? "" : s
    }
    var name:String { title.isEmpty ? mask:title }
}
struct Options: Codable {
    var labels = [SavedLabel]()
    var reopen = true // Read/write 2.2 preferences unchanged. Never used for launch decisions.
    var grace = false
    var approved = false
    func label(_ account:AccountInfo) -> SavedLabel {
        var result = labels.first{$0.id == account.id} ?? SavedLabel(id:account.id,mask:account.mask)
        result.mask = account.mask
        if !account.plan.isEmpty { result.plan = account.plan }
        return result
    }
    mutating func put(_ label:SavedLabel) {
        labels.removeAll{$0.id == label.id}
        labels.append(label)
    }
}
struct Engine {
    let local: Local
    let main: Endpoint, bundled: Endpoint
    init(local:Local = .live,endpoints:(Endpoint,Endpoint) = Endpoint.discover()) {
        self.local = local; main = endpoints.0; bundled = endpoints.1
    }
    var prefs: URL { local.root.appendingPathComponent("preferences-v2.json") }
    var history: HistoryStore { HistoryStore(home:main.home,directory:local.root.appendingPathComponent("History-v2")) }
    func load() throws -> Options {
        guard fm.fileExists(atPath:prefs.path) else { return Options() }
        let file = try FileTag(prefs)
        guard file.size < 1024*1024 else { throw Issue("偏好设置过大，已停止读取。") }
        return try JSONDecoder().decode(Options.self,from:Data(contentsOf:prefs))
    }
    func save(_ options:Options) throws {
        try local.prepare(local.root)
        try JSONEncoder().encode(options).write(to:prefs,options:.atomic)
    }
    func pair() async -> Pair { await Official.pair(main,bundled) }
    func checked(_ expected:String, file:Bool = false) async throws -> Inspection {
        let pair = await pair()
        guard pair.ready,pair.primary.current?.id == expected else { throw Issue("登录或目录已变化，请刷新并核对当前账号。") }
        guard !file || (pair.primary.fileSwitch && pair.bundled.fileSwitch) else { throw Issue("当前状态不支持文件切换。请改用官方账号菜单。") }
        return pair.primary
    }
    func capture(_ expected:String) async throws {
        _ = try await checked(expected,file:true)
        var bytes = try Cache.read(main.auth); defer { bytes.resetBytes(in:0..<bytes.count) }
        _ = try await checked(expected,file:true)
        try Task.checkCancellation()
        guard Cache.matches(main.auth,bytes) else { throw Issue("登录正在更新，请稍后重试。") }
        try Vault.save(bytes,for:expected)
    }
    func add(_ current:String,native:Bool) async throws -> AccountInfo {
        let prior = try await checked(current,file:!native)
        if native {
            try Clients.idle()
            let rpc = try await Official(endpoint:main).live()
            defer { rpc.finish() }
            try await rpc.login(adding:true) { NSWorkspace.shared.open($0) }
            let list = try await rpc.call("accountSession/list",["refreshWorkspaceMetadata":false])
            let state = try Inspection.decode(account:nil,listing:list,file:false)
            let new = state.roster.filter { item in !prior.roster.contains(where:{$0.id == item.id}) }
            guard state.current?.id == current,new.count == 1, new[0].usable else { throw Issue("未能唯一识别新登录，请在官方账号菜单核对。") }
            return new[0]
        }
        // Only after the user's explicit 'add and save' action. A fresh official
        // browser login never needs the original login file in this directory.
        let tmp = local.root.appendingPathComponent("login-"+UUID().uuidString)
        try fm.createDirectory(at:tmp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? fm.removeItem(at:tmp) }
        let addHome = Endpoint(exe:main.exe,home:tmp)
        let args = ["-c","cli_auth_credentials_store=\"file\"","-c","analytics.enabled=false","app-server","--stdio"]
        let rpc = try Bridge(program:main.exe,arguments:args,directory:tmp,env:addHome.environment(tmp))
        do {
            try await rpc.start()
            guard rpc.resolvedHome == tmp.path else { throw Issue("登录环境不符合预期。") }
            try await rpc.login { NSWorkspace.shared.open($0) }
            rpc.finish()
        } catch { rpc.finish(); throw error }
        let found = try await Official(endpoint:addHome).read()
        guard found.fileSwitch,let item = found.current,item.id != current else { throw Issue("请在浏览器选择另一个本人可用的个人账号。") }
        var bytes = try Cache.read(addHome.auth); defer { bytes.resetBytes(in:0..<bytes.count) }
        _ = try await checked(current,file:true)
        try Task.checkCancellation()
        try Vault.save(bytes,for:item.id)
        return item
    }
    func backup(_ progress:@escaping (Double)->Void) async throws {
        try main.validate()
        guard (main.sqlite ?? main.home).path == main.home.path else { throw Issue("检测到独立 SQLite 目录，不能确认备份完整性。") }
        try Clients.idle()
        let key = try archiveKey(HistoryStore.keyID,create:try history.list().isEmpty)
        _ = try history.write(key:key,idle:Clients.idle,progress:progress)
    }
    func inspectBackup(_ url:URL,_ progress:@escaping (Double)->Void) async throws -> Int {
        guard try history.list().contains(url) else { throw Issue("备份列表已更改。") }
        return try history.verify(url,key:archiveKey(HistoryStore.keyID,create:false),progress:progress)
    }
    func change(from:String,to:String,canUpdateSaved:Bool,progress:@escaping(Double)->Void,commit:@MainActor () throws -> Void) async throws {
        try Clients.idle()
        let current = try await checked(from)
        guard from != to else { throw Issue("当前已经是此账号。") }
        if current.supports {
            guard current.roster.filter({$0.id == to && $0.usable}).count == 1 else { throw Issue("官方未列出可用的目标工作区。") }
        } else {
            guard current.fileSwitch, canUpdateSaved else { throw Issue("请先明确保存当前登录副本，再执行切换。") }
        }
        try await backup(progress)
        let state = try await checked(from,file:!current.supports)
        try Clients.idle()
        if current.supports {
            guard state.supports,let target = state.roster.first(where:{$0.id == to && $0.usable}),let old = state.current else { throw Issue("登录列表已变化。") }
            try Task.checkCancellation(); try await commit()
            let rpc = try await Official(endpoint:main).live()
            func apply(_ account:AccountInfo) async throws {
                guard rpc.process.isRunning,!Clients.busy(ownRPC:rpc.process.processIdentifier) else { throw Issue("检测到其他客户端，已停止切换。") }
                let response = try await rpc.call("accountSession/switch",["sessionId":account.slot,"accountId":account.workspace,"allowBrowserLogin":false])
                guard try Inspection.decode(account:nil,listing:response,file:false).current?.id == account.id else { throw Issue("官方未确认切换。") }
            }
            do { try await apply(target); rpc.finish(); _ = try await checked(to) }
            catch {
                rpc.finish()
                if (try? await checked(from)) != nil { throw Issue("官方未完成切换，原登录已确认。") }
                guard !Clients.running(),(try? await checked(to)) != nil else { throw Issue("登录状态不明，请在官方窗口核对。") }
                let revert = try await Official(endpoint:main).live()
                defer { revert.finish() }
                guard revert.process.isRunning,!Clients.busy(ownRPC:revert.process.processIdentifier) else { throw Issue("其他客户端已启动，无法安全回退。请核对登录。") }
                let outcome = try await revert.call("accountSession/switch",["sessionId":old.slot,"accountId":old.workspace,"allowBrowserLogin":false])
                guard try Inspection.decode(account:nil,listing:outcome,file:false).current?.id == from else { throw Issue("未确认回退，请检查官方账号。") }
                throw Issue("官方切换复核失败，已切回。")
            }
            return
        }
        var original = try Cache.read(main.auth); defer { original.resetBytes(in:0..<original.count) }
        var target = try Vault.read(to); defer { target.resetBytes(in:0..<target.count) }
        _ = try await checked(from,file:true)
        try Task.checkCancellation(); try Clients.idle()
        guard Cache.matches(main.auth,original) else { throw Issue("登录已改变，未提交。") }
        try Vault.save(original,for:from)
        try await commit()
        try await Cache.transaction(path:main.auth,original:original,target:target,expected:from,goal:to,idle:Clients.idle) {
            let result = await pair()
            guard result.ready,result.primary.fileSwitch,let key = result.primary.current?.id else { throw Issue("登录未确认。") }
            return key
        }
    }
    func terminalFile(_ project:String,resume:Bool) throws -> URL {
        try main.validate()
        try local.prepare(local.root)
        let docs = fm.homeDirectoryForCurrentUser.appendingPathComponent("Documents/Codex")
        let dir = project.isEmpty ? docs : URL(fileURLWithPath:project)
        let working = fm.isReadableFile(atPath:dir.path) ? dir : fm.homeDirectoryForCurrentUser
        let nonce = UUID().uuidString
        let command = local.root.appendingPathComponent("Codex-"+nonce+".command")
        let args = ["/usr/bin/env","-i"] + main.environment(main.home).map{$0.key+"="+$0.value} + ["TERM=xterm-256color",main.exe.path,"--no-daemon"] + (resume ? ["resume","--all"]:[])
        return try local.issueCommand(args:args,working:working,nonce:nonce,command:command)
    }
}
