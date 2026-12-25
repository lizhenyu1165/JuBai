import Foundation
import Security
import CryptoKit

struct FileTag: Equatable {
    let inode: UInt64, size: Int64, sec: Int, ns: Int
    init(_ s: stat) throws {
        guard s.st_uid == getuid(), (s.st_mode & S_IFMT) == S_IFREG, s.st_nlink == 1 else { throw Issue("存在链接、目录或非本人文件，已停止。") }
        inode = s.st_ino; size = s.st_size; sec = s.st_mtimespec.tv_sec; ns = s.st_mtimespec.tv_nsec
    }
    init(_ path: URL) throws {
        var s = stat()
        guard path.resolvingSymlinksInPath().path == path.path, lstat(path.path,&s) == 0 else { throw Issue("文件已移动或路径不安全。") }
        try self.init(s)
    }
    func reader(_ path: URL) throws -> FileHandle {
        let fd = open(path.path,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK)
        guard fd >= 0 else { throw Issue("无法只读打开本机文件。") }
        let f = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        var s = stat()
        guard fstat(fd,&s) == 0, try FileTag(s) == self else { throw Issue("文件刚刚更新，已停止。") }
        return f
    }
}
func privateFile(_ url: URL) throws -> FileHandle {
    let fd = open(url.path,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC,0o600)
    guard fd >= 0 else { throw Issue("无法创建私有临时文件，请检查磁盘与目录权限。") }
    return FileHandle(fileDescriptor:fd,closeOnDealloc:true)
}
enum Vault {
    private static func query(_ id:String) throws -> [String:Any] {
        guard id.count == 64, id.allSatisfy({$0.isHexDigit}) else { throw Issue("登录编号异常。") }
        return [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.local.CodexSwitchMac.user-saved.v2",kSecAttrAccount as String:id,kSecAttrSynchronizable as String:false]
    }
    static func save(_ data: Data, for id:String) throws {
        try Cache.validate(data)
        let q = try query(id)
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        var status = SecItemAdd(add as CFDictionary,nil)
        if status == errSecDuplicateItem { status = SecItemUpdate(q as CFDictionary,[kSecValueData as String:data] as CFDictionary) }
        guard status == errSecSuccess else { throw Issue("钥匙串未允许保存。原登录保持不变。") }
    }
    static func read(_ id:String) throws -> Data {
        var q = try query(id); q[kSecReturnData as String] = true
        var value: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&value) == errSecSuccess,let data = value as? Data else { throw Issue("未取得本工具保存的副本，请重新保存或添加。") }
        try Cache.validate(data)
        return data
    }
    static func forget(_ id:String) throws {
        let status = SecItemDelete(try query(id) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Issue("钥匙串未允许移除副本。") }
    }
}
enum Cache {
    static let maxSize = 1_048_576
    static func validate(_ data:Data) throws {
        guard data.count <= maxSize, let object = try? JSONSerialization.jsonObject(with:data) as? Object,
              object["auth_mode"] as? String == "chatgpt", (object["OPENAI_API_KEY"] as? String ?? "").isEmpty,
              let fields = object["tokens"] as? Object,!fields.isEmpty,
              object["accounts"] == nil,object["sessions"] == nil else { throw Issue("仅支持本人单一 ChatGPT 文件缓存。请使用官方账号菜单。") }
    }
    static func read(_ url:URL) throws -> Data {
        let tag = try FileTag(url)
        guard tag.size > 0, tag.size <= maxSize else { throw Issue("登录缓存大小异常。") }
        let handle = try tag.reader(url); defer { try? handle.close() }
        guard let data = try handle.read(upToCount:maxSize+1),data.count == tag.size,try FileTag(url) == tag else { throw Issue("读取时登录发生了变化。") }
        try validate(data)
        return data
    }
    static func matches(_ url:URL,_ expected:Data) -> Bool {
        guard var now = try? read(url) else { return false }
        defer { now.resetBytes(in:0..<now.count) }
        return now == expected
    }
    static func replace(_ path:URL, from original:Data, to target:Data, idle:() throws -> Void) throws {
        try validate(target)
        let tmp = path.deletingLastPathComponent().appendingPathComponent(".switch-"+UUID().uuidString)
        let f = try privateFile(tmp)
        defer { try? f.close(); try? fm.removeItem(at:tmp) }
        try f.write(contentsOf:target); try f.synchronize(); try f.close()
        try idle()
        guard matches(path,original) else { throw Issue("本地登录在提交前更新，已停止。") }
        guard renamex_np(tmp.path,path.path,UInt32(RENAME_SWAP)) == 0 else { throw Issue("当前卷无法原子交换文件，原登录未改。") }
        if !matches(tmp,original) {
            if matches(path,target), renamex_np(tmp.path,path.path,UInt32(RENAME_SWAP)) == 0 { throw Issue("提交时检测到并发更新，已还原。") }
            throw Issue("检测到并发操作，请在官方应用核对登录。")
        }
    }
    static func transaction(path:URL,original:Data,target:Data,expected:String,goal:String,
                            idle:() throws -> Void,verify:() async throws -> String) async throws {
        try Task.checkCancellation()
        try replace(path,from:original,to:target,idle:idle)
        do {
            guard try await verify() == goal, matches(path,target) else { throw Issue("核对失败。") }
        } catch {
            do {
                try idle()
                try replace(path,from:target,to:original,idle:idle)
                guard try await verify() == expected else { throw Issue("原账号状态未确认。") }
            } catch {
                throw Issue("状态已变化或无法确认安全回退。请在官方客户端核对账号，勿重复提交。")
            }
            throw Issue("目标登录核对失败，已恢复并核对原账号。请重新添加目标。")
        }
    }
}
struct HistoryFile: Equatable {
    let name:String
    let url:URL
    let tag:FileTag
}
struct HistoryStore {
    let home: URL
    let directory: URL
    static let keyID = UUID(uuidString:"B449D1FD-58B2-46AB-AC9D-00E8C9412747")!
    static func allowed(_ s:String) -> Bool {
        if s.contains("..") || s.hasPrefix("/") || s.contains("\\") || s.contains("\n") { return false }
        if s.hasPrefix("sessions/") || s.hasPrefix("archived_sessions/") {
            return s.hasSuffix(".jsonl") || s.hasSuffix(".zst")
        }
        if ["session_index.jsonl","history.jsonl",".codex-global-state.json"].contains(s) { return true }
        return s.range(of:#"^(?:\.codex-global-state|(?:state|thread_history|turn_metadata|goals)_[0-9]+)\.sqlite(?:-wal)?$"#,options:.regularExpression) != nil
    }
    func catalog() throws -> [HistoryFile] {
        var out = [HistoryFile]()
        func scan(_ dir:URL,_ prefix:String) throws {
            for u in try fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey]) {
                let name = prefix + u.lastPathComponent
                if prefix.isEmpty && name != "sessions" && name != "archived_sessions" && !Self.allowed(name) { continue }
                let values = try u.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
                if values.isSymbolicLink == true { throw Issue("会话目录含符号链接，已停止备份。") }
                if values.isDirectory == true {
                    if !prefix.isEmpty || name == "sessions" || name == "archived_sessions" { try scan(u,name+"/") }
                } else if Self.allowed(name) { out.append(HistoryFile(name:name,url:u,tag:try FileTag(u))) }
            }
        }
        try scan(home,"")
        return out.sorted { $0.name < $1.name }
    }
    func list() throws -> [URL] {
        guard fm.fileExists(atPath:directory.path) else { return [] }
        guard directory.path == directory.resolvingSymlinksInPath().path else { throw Issue("备份目录异常。") }
        return try fm.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil).filter {
            $0.lastPathComponent.range(of:#"^Codex-[0-9]{10,}-[0-9A-F-]{36}\.cs2$"#,options:.regularExpression) != nil && (try? FileTag($0)) != nil
        }.sorted{$0.lastPathComponent > $1.lastPathComponent}
    }
    struct Entry: Codable { let name: String; let size:Int64 }
    // Each frame authenticates its archive identifier and sequence number.
    static let block = 1024*1024
    func write(key:SymmetricKey,idle:() throws -> Void,progress:(Double)->Void) throws -> URL {
        try idle(); try Task.checkCancellation()
        let files = try catalog()
        guard !files.isEmpty else { throw Issue("当前目录没有可备份的会话或索引，已停止切换。") }
        let total = files.reduce(Int64(0)){$0+$1.tag.size}
        try Local(root:directory).prepare(directory)
        let name = "Codex-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString)"
        let final = directory.appendingPathComponent(name+".cs2")
        let partial = directory.appendingPathComponent(name+".part")
        let output = try privateFile(partial)
        defer { try? output.close(); try? fm.removeItem(at:partial) }
        let nonce = Data(UUID().uuidString.utf8)
        try output.write(contentsOf:nonce)
        var index = 0, done:Int64 = 0
        func frame(_ data: Data) throws {
            guard data.count <= 32*1024*1024, let box = try AES.GCM.seal(data,using:key,authenticating:nonce+Data(String(index).utf8)).combined else { throw Issue("备份分块过大。") }
            var n = UInt32(box.count).bigEndian
            try output.write(contentsOf:withUnsafeBytes(of:&n) { Data($0) })
            try output.write(contentsOf:box); index += 1
        }
        try frame(JSONEncoder().encode(files.map{ Entry(name:$0.name,size:$0.tag.size) }))
        var percent = -1
        for file in files {
            try Task.checkCancellation()
            let input = try file.tag.reader(file.url); defer { try? input.close() }
            var left = file.tag.size
            while left > 0 {
                try Task.checkCancellation()
                let amount = min(Int(left),Self.block)
                guard let data = try input.read(upToCount:amount),data.count == amount else { throw Issue("备份期间会话已改变。") }
                try frame(data); done += Int64(amount); left -= Int64(amount)
                let next = Int(Double(done)*100/Double(max(1,total)))
                if next != percent { percent = next; progress(Double(next)/125) }
            }
        }
        try output.synchronize(); try output.close()
        try idle()
        _ = try verify(partial,key:key) { progress(0.8 + $0*0.2) }
        try Task.checkCancellation(); try idle()
        guard try catalog() == files else { throw Issue("历史文件在备份期间发生变化。请退出客户端后重试。") }
        try fm.moveItem(at:partial,to:final)
        let previous = try list().filter{$0 != final}
        for old in previous.dropFirst(2) { try? fm.removeItem(at:old) }
        return final
    }
    func verify(_ path:URL,key:SymmetricKey,progress:(Double)->Void) throws -> Int {
        guard path.deletingLastPathComponent().path == directory.path else { throw Issue("备份位置异常。") }
        let info = try FileTag(path), input = try info.reader(path); defer { try? input.close() }
        let bad = Issue("备份校验未通过。请保留原件，检查其他备份。")
        guard let nonce = try input.read(upToCount:36),nonce.count == 36 else { throw bad }
        var idx = 0, percent = -1
        func frame() throws -> Data {
            try Task.checkCancellation()
            guard let raw = try input.read(upToCount:4),raw.count == 4 else { throw bad }
            let n = Int(raw.reduce(UInt32(0)){ ($0 << 8) | UInt32($1) })
            guard n >= 28, n <= 32*1024*1024+28,let data = try input.read(upToCount:n),data.count == n else { throw bad }
            defer { idx += 1 }
            return try AES.GCM.open(AES.GCM.SealedBox(combined:data),using:key,authenticating:nonce+Data(String(idx).utf8))
        }
        let entries = try JSONDecoder().decode([Entry].self,from:frame())
        guard !entries.isEmpty,Set(entries.map(\.name)).count == entries.count else { throw bad }
        for file in entries {
            guard Self.allowed(file.name),file.size >= 0 else { throw bad }
            var left = file.size
            while left > 0 {
                let data = try frame()
                guard data.count == min(Self.block,Int(left)) else { throw bad }
                left -= Int64(data.count)
                let p = Int(try Double(input.offset())*100/Double(info.size))
                if p != percent { progress(Double(p)/100); percent = p }
            }
        }
        guard try input.offset() == UInt64(info.size), try FileTag(path) == info else { throw bad }
        return entries.count
    }
}
