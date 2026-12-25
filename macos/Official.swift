import Foundation
import CryptoKit
import Security

func digest(_ string: String) -> String {
    SHA256.hash(data:Data(string.utf8)).map { String(format:"%02x",$0) }.joined()
}
// Pin the official client's publisher in addition to the Apple trust chain
// and bundle identifier. This is not a signing setting for the switcher.
enum OfficialPublisher {
    static func matches(_ code:SecStaticCode) -> Bool {
        var attributes:CFDictionary?
        let flags=SecCSFlags(rawValue:kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(code,flags,&attributes)==errSecSuccess,
              let info=attributes as? [String:Any],
              let publisher=info[kSecCodeInfoTeamIdentifier as String] as? String else { return false }
        return digest(publisher)=="03e563d95efdfba36355dc971ceb4bb26e44170501219f5221043cb3a72613a5"
    }
    static func running(_ code:SecCode) -> Bool {
        var signed:SecStaticCode?
        guard SecCodeCopyStaticCode(code,SecCSFlags(rawValue:0),&signed)==errSecSuccess,let signed else { return false }
        return matches(signed)
    }
}
struct Endpoint: Equatable {
    var exe: URL
    var home: URL
    var sqlite: URL?
    var auth: URL { home.appendingPathComponent("auth.json") }
    static var standard: URL { fm.homeDirectoryForCurrentUser.appendingPathComponent(".codex") }
    static func path(_ raw: String?, fallback: URL) -> URL {
        guard let raw, !raw.isEmpty else { return fallback }
        return URL(fileURLWithPath:(raw as NSString).expandingTildeInPath).standardizedFileURL
    }
    static let desktops = ["ChatGPT","Codex"].map { URL(fileURLWithPath:"/Applications/" + $0 + ".app",isDirectory:true) }
    static var desktop:URL {
        desktops.first { Bundle(url:$0)?.bundleIdentifier=="com.openai.codex" } ?? desktops[0]
    }
    static func discover() -> (Endpoint,Endpoint) {
        let env = ProcessInfo.processInfo.environment
        let root = path(env["CODEX_HOME"],fallback:standard)
        let sqlite = env["CODEX_SQLITE_HOME"].flatMap { $0.isEmpty ? nil : path($0,fallback:root) }
        let bundled = Endpoint(exe:cli,home:standard,sqlite:nil)
        var command = cli
        let dirs = (env["PATH"] ?? "").split(separator:":").map(String.init) + ["/opt/homebrew/bin","/usr/local/bin",fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin").path]
        for d in dirs where d.hasPrefix("/") {
            let file = URL(fileURLWithPath:d).appendingPathComponent("codex").resolvingSymlinksInPath()
            if fm.isExecutableFile(atPath:file.path), file == cli || signedCLI(file) { command = file; break }
        }
        return (Endpoint(exe:command,home:root,sqlite:sqlite),bundled)
    }
    static func signedCLI(_ url: URL) -> Bool {
        var code: SecStaticCode?, req: SecRequirement?
        let flags = SecCSFlags(rawValue:0)
        let rule = "anchor apple generic and identifier \"codex\""
        guard SecStaticCodeCreateWithPath(url as CFURL,flags,&code) == errSecSuccess,
              SecRequirementCreateWithString(rule as CFString,flags,&req) == errSecSuccess, let code, let req else { return false }
        return SecStaticCodeCheckValidity(code,flags,req) == errSecSuccess && OfficialPublisher.matches(code)
    }
    func environment(_ effective: URL) -> [String:String] {
        var env = ["PATH":"/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin","LANG":"en_US.UTF-8","HOME":fm.homeDirectoryForCurrentUser.path,"CODEX_HOME":effective.path,"USER":NSUserName(),"LOGNAME":NSUserName(),"SHELL":"/bin/zsh","TMPDIR":NSTemporaryDirectory()]
        if let sqlite, home == effective { env["CODEX_SQLITE_HOME"] = sqlite.path }
        return env
    }
    func validate() throws {
        guard fm.isExecutableFile(atPath:exe.path) else { throw Issue("未找到可用的官方 Codex 可执行文件。") }
        guard home.path.hasPrefix("/"), home.path == home.resolvingSymlinksInPath().path, home.path != "/",
              try home.resourceValues(forKeys:[.isDirectoryKey,.volumeIsLocalKey]).isDirectory == true,
              try home.resourceValues(forKeys:[.volumeIsLocalKey]).volumeIsLocal == true else { throw Issue("默认目录不可用或存在符号链接，请检查 CODEX_HOME。") }
    }
    // Parse only storage directives. Unknown or layered overrides disable file replacement.
    var plainCache: Bool {
        guard fm.fileExists(atPath:auth.path), auth.path == auth.resolvingSymlinksInPath().path else { return false }
        let config = home.appendingPathComponent("config.toml")
        if !fm.fileExists(atPath:config.path) { return config.path == config.resolvingSymlinksInPath().path }
        guard config.path == config.resolvingSymlinksInPath().path, let contents = try? String(contentsOf:config,encoding:.utf8) else { return false }
        let keys = contents.components(separatedBy:.newlines).map { $0.components(separatedBy:"#")[0].trimmingCharacters(in:.whitespaces) }.filter { $0.contains("cli_auth_credentials_store") }
        let separateSQL = contents.components(separatedBy:.newlines).contains { line in
            line.components(separatedBy:"#")[0].contains("sqlite_home")
        }
        if separateSQL { return false }
        return keys.isEmpty || (keys.count == 1 && keys[0].replacingOccurrences(of:" ",with:"").replacingOccurrences(of:"'",with:"\"") == "cli_auth_credentials_store=\"file\"")
    }
}
struct AccountInfo: Identifiable, Equatable {
    var id: String
    var mask: String
    var plan: String
    var personal: Bool
    var usable: Bool
    var slot: String = ""
    var workspace: String = ""
    // In-memory only, available on explicit expansion. Never encoded with preferences.
    var detailEmail: String?
    static func parse(_ row: Object, _ plan: String = "") -> AccountInfo? {
        guard let mail = row["email"] as? String,mail.contains("@"),
              let ws = row["selectedWorkspaceAccountId"] as? String,!ws.isEmpty else { return nil }
        let identity = Identity(email:mail,plan:plan)
        let user = row["userId"] as? String ?? ""
        let item = (row["workspaces"] as? [Object])?.first(where: { $0["accountId"] as? String == ws })
        let allowed = item != nil && item?["isDeactivated"] as? Bool != true && item?["canAccessWithSession"] as? Bool != false
        // Missing kind is common offline. An explicit personal-account confirmation
        // is required for all file operations. Known organizational plans fail closed.
        let kind = item?["kind"] as? String
        let personal = (kind == "personal" || kind == nil) && ["","unknown","pro","plus","free","go","prolite","promax"].contains(plan.lowercased())
        return AccountInfo(id:digest((user.isEmpty ? mail.lowercased() : user)+"|"+ws),mask:identity.hint,plan:plan,personal:personal,usable:allowed,slot:row["sessionId"] as? String ?? "",workspace:ws,detailEmail:mail)
    }
}
struct Inspection {
    var current: AccountInfo?
    var roster = [AccountInfo]()
    var supports = false
    var count = 0
    var file = false
    var reference = false
    var diagnostic = ""
    var fileSwitch: Bool { !supports && count == 1 && current?.personal == true && current?.usable == true && file }
    static func decode(account: Object?, listing: Object?, notification: String = "", file: Bool) throws -> Inspection {
        let rows = listing?["sessions"] as? [Object] ?? []
        let profile = account?["account"] as? Object
        let plan = ((profile?["planType"] as? String) ?? notification).capitalized
        var result = Inspection()
        result.supports = listing?["supportsChatgptAccountSwitching"] as? Bool == true
        result.file = file; result.count = rows.count
        let active = rows.filter { $0["isActive"] as? Bool == true }
        if active.count > 1 { throw Issue("官方返回多个活动登录，已暂停切换。") }
        if let kind = profile?["type"] as? String, kind != "chatgpt" { throw Issue("当前为其他认证方式，仅支持 ChatGPT 个人登录。") }
        if let main = active.first, let mail = profile?["email"] as? String,
           let second = main["email"] as? String, mail.lowercased() != second.lowercased() { throw Issue("官方两个身份接口返回不同账号，请在客户端核对。") }
        for row in rows {
            let on = row["isActive"] as? Bool == true
            if let item = AccountInfo.parse(row,on ? plan:"") {
                result.roster.append(item)
                if on { result.current = item }
            }
        }
        if result.current == nil, let mail = (profile?["email"] as? String) ?? (active.first?["email"] as? String), mail.contains("@") {
            result.current = AccountInfo(id:digest(mail.lowercased()),mask:Identity(email:mail,plan:plan).hint,plan:plan,personal:false,usable:false,detailEmail:mail)
        }
        if result.current == nil { result.diagnostic = account == nil && listing == nil ? "官方接口未响应" : "未识别到 ChatGPT 登录" }
        else if result.current?.usable == false { result.diagnostic = "工作区未确认，禁止切换" }
        else if !result.supports && !result.fileSwitch { result.diagnostic = "当前存储方式或工作区仅支持官方手动切换" }
        return result
    }
}
struct Pair {
    let primary, bundled: Inspection
    let sameRoot: Bool
    var conflict: Bool { !sameRoot || primary.current?.id != bundled.current?.id }
    var ready: Bool { !conflict && primary.current?.usable == true && bundled.current?.usable == true }
    var status: String {
        if !sameRoot { return "终端与桌面默认目录不同，已暂停共同切换。" }
        if conflict { return "随附 CLI 与终端的登录不一致，已暂停切换。" }
        if primary.current == nil { return "尚未确认登录，请打开桌面应用检查。" }
        return "两个 CLI 入口一致，桌面窗口身份需在应用内核对。"
    }
}
struct Official {
    var endpoint: Endpoint
    static func inspect(_ e: Endpoint) async -> Inspection {
        do { return try await Official(endpoint:e).read() }
        catch { return Inspection(diagnostic:(error as? Issue)?.message ?? "无法只读检查默认目录") }
    }
    static func pair(_ a: Endpoint,_ b: Endpoint) async -> Pair {
        let p = await inspect(a)
        let q = a == b ? p : await inspect(b)
        return Pair(primary:p,bundled:q,sameRoot:a.home.path == b.home.path && (a.sqlite ?? a.home).path == (b.sqlite ?? b.home).path)
    }
    func read() async throws -> Inspection {
        try endpoint.validate()
        do { return try await isolated(reference:false) }
        catch {
            try Task.checkCancellation()
            guard endpoint.plainCache else { throw error }
            return try await isolated(reference:true)
        }
    }
    func isolated(reference: Bool) async throws -> Inspection {
        guard let resolved = realpath(fm.temporaryDirectory.path,nil) else { throw Issue("系统临时目录不可用。") }
        defer { free(resolved) }
        let tmp = URL(fileURLWithPath:String(cString:resolved)).appendingPathComponent("sw-" + UUID().uuidString.lowercased())
        try fm.createDirectory(at:tmp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? fm.removeItem(at:tmp) }
        let home = endpoint.home
        let effective = reference ? tmp.appendingPathComponent("view") : home
        if reference {
            try fm.createDirectory(at:effective,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
            for name in ["config.toml","auth.json"] {
                let src = home.appendingPathComponent(name)
                if fm.fileExists(atPath:src.path) {
                    guard src.path == src.resolvingSymlinksInPath().path else { throw Issue("检测到重定向文件，已停止。") }
                    try fm.createSymbolicLink(at:effective.appendingPathComponent(name),withDestinationURL:src)
                }
            }
        }
        guard ![tmp.path,home.path].contains(where: { $0.contains("\"") || $0.contains("\\") || $0.contains("\n") }) else { throw Issue("目录路径暂不支持。") }
        let policy = """
        (version 1)(allow default)(deny network*)(deny file-write*)
        (allow file-write* (subpath "\(tmp.path)") (literal "/dev/null"))
        (deny file-read* (subpath "\(home.path)/sessions") (subpath "\(home.path)/archived_sessions"))
        """
        var env = ["HOME":fm.homeDirectoryForCurrentUser.path,"CODEX_HOME":effective.path,"PATH":"/usr/bin:/bin"]
        env["CODEX_SQLITE_HOME"] = tmp.path; env["TMPDIR"] = tmp.path
        let args = ["-p",policy,endpoint.exe.path,"-c","analytics.enabled=false","-c","log_dir=\""+tmp.path+"\"","app-server","--stdio","--log-dir",tmp.path]
        let rpc = try Bridge(program:URL(fileURLWithPath:"/usr/bin/sandbox-exec"),arguments:args,directory:tmp,env:env)
        defer { rpc.finish() }
        rpc.deadlineSeconds = 7
        try await rpc.start()
        guard rpc.resolvedHome == effective.path else { throw Issue("官方报告的数据目录与预期不同，已停止。") }
        let slots = try? await rpc.call("accountSession/list",["refreshWorkspaceMetadata":false])
        let account = try? await rpc.call("account/read",["refreshToken":false])
        try Task.checkCancellation()
        var report = try Inspection.decode(account:account,listing:slots,notification:rpc.notifiedPlan,file:endpoint.plainCache)
        report.reference = reference
        return report
    }
    func live() async throws -> Bridge {
        try endpoint.validate()
        let rpc = try Bridge(program:endpoint.exe,arguments:["-c","analytics.enabled=false","app-server","--stdio"],directory:endpoint.home,env:endpoint.environment(endpoint.home))
        try await rpc.start()
        guard rpc.resolvedHome == endpoint.home.path else { rpc.close(); throw Issue("操作目录与预期不一致。") }
        return rpc
    }
}
