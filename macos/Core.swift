import Foundation
import CryptoKit
import Security

struct Issue: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
let fm = FileManager.default
let cli:URL = {
    let base=Endpoint.desktop.appendingPathComponent("Contents/Resources")
    let choices=["codex-cli/CodexCLI.app/Contents/MacOS/codex","codex"].map { base.appendingPathComponent($0) }
    return choices.first { fm.isExecutableFile(atPath:$0.path) && Endpoint.signedCLI($0) } ?? choices[0]
}()
let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
let flags = ["-c","cli_auth_credentials_store=\"keyring\"","-c","mcp_oauth_credentials_store=\"keyring\"","-c","forced_login_method=\"chatgpt\"","-c","analytics.enabled=false"]

struct Profile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var note = ""
    var fingerprint = ""
    var hint = ""
    var plan = ""
    var space: UUID?
    var environment: UUID { space ?? id }
    var linked: Bool { !fingerprint.isEmpty }
}
struct Settings: Codable, Equatable {
    var profiles = [Profile]()
    var active: UUID?
    var previous: UUID?
    var project = ""
    var autoLaunch = false
    var common = UUID()
    var insistShared = true
    var current: Profile? { profiles.first { $0.id == active } }
    mutating func put(_ p: Profile) {
        if let i = profiles.firstIndex(where: { $0.id == p.id }) { profiles[i] = p }
        else { profiles.append(p) }
    }
    mutating func select(_ p: Profile) throws {
        guard p.linked, profiles.contains(where: {$0.id == p.id && $0.fingerprint == p.fingerprint}) else {
            throw Issue("请先通过浏览器登录并核对账号。")
        }
        put(p)
        if active != p.id { previous = active; active = p.id }
    }
}
struct Identity {
    let email, plan: String
    var fingerprint: String { Data(SHA256.hash(data: Data(email.lowercased().utf8))).base64EncodedString() }
    var hint: String {
        let parts = email.split(separator: "@")
        return parts.count == 2 ? String(parts[0].prefix(1)) + "•••@" + parts[1] : "已登录"
    }
    func check(_ p: Profile, in s: Settings) throws -> Profile {
        guard !p.linked || fingerprint == p.fingerprint else {
            throw Issue("此环境登录的账号与原记录不同。请重新登录原账号，避免混用历史。")
        }
        guard !s.profiles.contains(where: {$0.id != p.id && $0.fingerprint == fingerprint}) else {
            throw Issue("这个账号已有别名。请在浏览器中选择另一位使用者的账号。")
        }
        var v = p
        v.fingerprint = fingerprint; v.hint = hint; v.plan = plan
        return v
    }
}
struct Transcript: Codable, Identifiable {
    var id: String
    var title: String
    var messages: [String]
}
struct Snapshot: Codable, Identifiable {
    var id = UUID()
    let owner: UUID
    var date = Date()
    let threads: [Transcript]
    var sender: String?
    func handoff(to target: UUID, from name: String, text: String) throws -> Snapshot {
        let content = text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard target != owner, sender == nil, !content.isEmpty, content.utf8.count <= 2*1024*1024 else {
            throw Issue("请选另一位使用者，并将交接文字限制在 2 MB 内。")
        }
        return Snapshot(owner:target,threads:[Transcript(id:UUID().uuidString,title:"工作交接",messages:[content])],sender:name)
    }
}
final class Lease {
    let fd: Int32
    init(_ url: URL) throws {
        let handle = open(url.path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard handle >= 0 else { throw Issue("无法访问本机运行锁，请检查目录权限。") }
        guard flock(handle, LOCK_EX | LOCK_NB) == 0 else {
            close(handle)
            throw Issue("受管 Codex 正在运行。请先在对应终端输入 /exit，完成后重试。")
        }
        fd = handle
    }
    deinit { close(fd) }
}
struct Local {
    var root: URL
    static var live: Local {
        Local(root: fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("com.local.CodexSwitchMac"))
    }
    var prefs: URL { root.appendingPathComponent("settings.json") }
    var lock: URL { root.appendingPathComponent("running.lock") }
    var ticket: URL { root.appendingPathComponent("ticket") }
    func folder(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString) }
    func home(_ id: UUID) -> URL { folder(id).appendingPathComponent("CodexHome") }
    func archives(_ id: UUID) -> URL { folder(id).appendingPathComponent("Backups") }
    func prepare(_ url: URL) throws {
        if !fm.fileExists(atPath: url.path) {
            try fm.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        guard url.standardizedFileURL.path == url.resolvingSymlinksInPath().path,
              try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw Issue("本地目录不安全或不可用。请移除替身或符号链接后重试。")
        }
    }
    func load() throws -> Settings {
        guard fm.fileExists(atPath: prefs.path) else { return Settings() }
        guard prefs.resolvingSymlinksInPath().path == prefs.path else { throw Issue("设置文件异常。") }
        let s = try JSONDecoder().decode(Settings.self, from: Data(contentsOf: prefs))
        guard Set(s.profiles.map(\.id)).count == s.profiles.count, s.active == nil || s.current?.linked == true else { throw Issue("设置校验失败，原文件已保留。") }
        return s
    }
    func save(_ s: Settings) throws {
        try prepare(root)
        try JSONEncoder().encode(s).write(to: prefs, options: .atomic)
    }
    func setup(_ id: UUID) throws {
        try prepare(root); try prepare(folder(id)); try prepare(home(id))
        let config = home(id).appendingPathComponent("config.toml")
        if !fm.fileExists(atPath: config.path) {
            let body = "cli_auth_credentials_store = \"keyring\"\nmcp_oauth_credentials_store = \"keyring\"\nforced_login_method = \"chatgpt\"\n[analytics]\nenabled = false\n"
            try Data(body.utf8).write(to: config, options: .withoutOverwriting)
        }
    }
    func project(_ s: Settings) throws -> URL {
        guard !s.project.isEmpty else { throw Issue("请在偏好设置中选择本机项目目录。") }
        let u = URL(fileURLWithPath: s.project)
        guard u.path == u.resolvingSymlinksInPath().path,
              try u.resourceValues(forKeys: [.isDirectoryKey,.volumeIsLocalKey]).isDirectory == true,
              try u.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal == true,
              fm.isReadableFile(atPath: u.path), !u.path.hasPrefix(root.path) else { throw Issue("项目路径无效，请重新选择本机目录。") }
        return u
    }
    func env(_ id: UUID) -> [String:String] {
        ["CODEX_HOME":home(id).path, "HOME":fm.homeDirectoryForCurrentUser.path, "PATH":"/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin", "USER":NSUserName(),"LOGNAME":NSUserName(),"SHELL":"/bin/zsh","LANG":"en_US.UTF-8","TMPDIR":NSTemporaryDirectory()]
    }
    func makeCommand(_ s: Settings, resume: Bool) throws -> URL {
        guard let p = s.current else { throw Issue("请先选择账号。") }
        let working = try project(s)
        let nonce = UUID().uuidString
        let command = root.appendingPathComponent("Codex-\(nonce).command")
        let args = ["/usr/bin/env","-i"] + env(p.environment).map { $0.key + "=" + $0.value } + ["TERM=xterm-256color",cli.path,"--no-daemon"] + flags + (resume ? ["resume","--all"] : [])
        return try issueCommand(args:args,working:working,nonce:nonce,command:command)
    }
    func issueCommand(args:[String],working:URL,nonce:String,command:URL) throws -> URL {
        let script = """
        #!/bin/zsh -f
        set -eu
        umask 077
        exec 9>\(quoted(lock.path))
        /usr/bin/lockf -t 0 9 || { echo '已有受管 Codex 在运行'; exit 1; }
        [[ "$(<\(quoted(ticket.path)))" == '\(nonce)' ]] || { echo '启动请求已失效'; exit 1; }
        /bin/rm -f -- \(quoted(command.path)) \(quoted(ticket.path))
        cd -- \(quoted(working.path))
        \(args.map(quoted).joined(separator: " "))
        """
        try Data(script.utf8).write(to: command, options: .withoutOverwriting)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: command.path)
        try Data(nonce.utf8).write(to: ticket, options: .atomic)
        return command
    }
    func invalidate() throws {
        if fm.fileExists(atPath: ticket.path) { try Data().write(to: ticket, options: .atomic) }
    }
    func backups(_ id: UUID) throws -> [URL] {
        try prepare(archives(id))
        return try fm.contentsOfDirectory(at: archives(id), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "csb" && $0.path == $0.resolvingSymlinksInPath().path }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
    func store(_ snap: Snapshot, key: SymmetricKey) throws -> URL {
        let data = try JSONEncoder().encode(snap)
        guard let sealed = try AES.GCM.seal(data, using: key).combined else { throw Issue("无法加密备份。") }
        try prepare(archives(snap.owner))
        let dest = archives(snap.owner).appendingPathComponent("\(Int(snap.date.timeIntervalSince1970))-\(snap.id.uuidString)\(snap.sender == nil ? "" : "-handoff").csb")
        try Task.checkCancellation()
        try sealed.write(to: dest, options: .withoutOverwriting)
        return dest
    }
    func read(_ url: URL, id: UUID, key: SymmetricKey) throws -> Snapshot {
        guard url.deletingLastPathComponent().path == archives(id).path,
              url.path == url.resolvingSymlinksInPath().path else { throw Issue("备份路径无效。") }
        let box = try AES.GCM.SealedBox(combined: Data(contentsOf: url))
        let snap = try JSONDecoder().decode(Snapshot.self, from: AES.GCM.open(box, using: key))
        guard snap.owner == id else { throw Issue("备份与当前别名不匹配。") }
        return snap
    }
}
func quoted(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
func archiveKey(_ id: UUID, create: Bool) throws -> SymmetricKey {
    let query: [String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.local.CodexSwitchMac.backup.v1",kSecAttrAccount as String:id.uuidString,kSecAttrSynchronizable as String:false]
    var item: CFTypeRef?
    var lookup = query
    lookup[kSecReturnData as String] = true
    let status = SecItemCopyMatching(lookup as CFDictionary,&item)
    if status == errSecSuccess, let data = item as? Data, data.count == 32 { return SymmetricKey(data:data) }
    if status == errSecItemNotFound && create {
        let key = SymmetricKey(size: .bits256)
        var add = query
        add[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        if SecItemAdd(add as CFDictionary,nil) == errSecSuccess { return key }
    }
    throw Issue("备份密钥不可用。请检查本机钥匙串权限，已有备份将保留。")
}
