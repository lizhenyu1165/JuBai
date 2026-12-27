import Foundation
import CryptoKit
import Compression

// Each snapshot is independent. Only immutable, compressed objects are shared.
extension HistoryStore {
    struct Record: Codable, Equatable {
        let name: String
        let tag: FileTag
        let ids: [String]
    }
    struct Snapshot: Codable, Equatable {
        let files: [Record]
        let objects: [String:FileTag]
    }
    var chunks: URL { directory.appendingPathComponent("Blocks-v3") }
    static var lowSpace: Issue { Issue("备份磁盘空间不足，未切换。请腾出空间后重试，保留会话和原备份。") }
    static var damaged: Issue { Issue("增量备份缺失或损坏，未切换。请保留整个备份目录并检查备份。") }
    static func checkSpace(_ free:Int64) throws {
        if free < 256*1024*1024 { throw lowSpace }
    }
    func preflight() throws {
        let volume = fm.fileExists(atPath:directory.path) ? directory : directory.deletingLastPathComponent()
        let info = try fm.attributesOfFileSystem(forPath:volume.path)
        guard let free = info[.systemFreeSize] as? NSNumber else { throw Issue("无法确认备份磁盘剩余空间。") }
        try Self.checkSpace(free.int64Value)
    }
    static func diskFull(_ error:Error) -> Bool {
        var cause: NSError? = error as NSError
        for _ in 0..<5 {
            guard let e = cause else { break }
            if (e.domain == NSPOSIXErrorDomain && e.code == Int(ENOSPC)) ||
               (e.domain == NSCocoaErrorDomain && e.code == NSFileWriteOutOfSpaceError) { return true }
            cause = e.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return false
    }
    private func digest(_ data:Data,key:SymmetricKey) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for:data,using:key)
        return mac.map { String(format:"%02x",$0) }.joined()
    }
    private func object(_ id:String) -> URL { chunks.appendingPathComponent(id+".block") }
    private func readFile(_ url:URL,limit:Int) throws -> Data {
        let tag = try FileTag(url)
        guard tag.size > 0 && tag.size <= limit else { throw Self.damaged }
        let f = try tag.reader(url)
        defer { try? f.close() }
        guard let bytes = try f.read(upToCount:limit+1), bytes.count == tag.size else { throw Self.damaged }
        return bytes
    }
    private func publish(_ bytes:Data,to url:URL,check:(URL)throws->Void) throws {
        let temp = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString+".part")
        let handle = try privateFile(temp)
        defer { try? handle.close(); try? fm.removeItem(at:temp) }
        try handle.write(contentsOf:bytes)
        try handle.synchronize()
        try handle.close()
        try check(temp)
        try fm.moveItem(at:temp,to:url)
    }
    // Separate authenticated contexts prevent exchanging manifests and objects.
    private func seal(_ data:Data,_ label:String,_ key:SymmetricKey) throws -> Data {
        guard let box = try AES.GCM.seal(data,using:key,authenticating:Data(label.utf8)).combined else { throw Self.damaged }
        return box
    }
    private func open(_ data:Data,_ label:String,_ key:SymmetricKey) throws -> Data {
        do { return try AES.GCM.open(AES.GCM.SealedBox(combined:data),using:key,authenticating:Data(label.utf8)) }
        catch { throw Self.damaged }
    }
    private func encoded(_ raw:Data) -> Data {
        var packed = Data(count:raw.count)
        let n = packed.withUnsafeMutableBytes { (out:UnsafeMutableRawBufferPointer) in
            raw.withUnsafeBytes { (src:UnsafeRawBufferPointer) in
                compression_encode_buffer(out.baseAddress!.assumingMemoryBound(to:UInt8.self),out.count,
                    src.baseAddress!.assumingMemoryBound(to:UInt8.self),src.count,nil,COMPRESSION_LZFSE)
            }
        }
        if n == 0 || n >= raw.count { return Data([0]) + raw }
        return Data([1]) + packed.prefix(n)
    }
    func decodeBlock(_ url:URL,id:String,key:SymmetricKey) throws -> Data {
        let bytes = try open(readFile(url,limit:Self.block+29),"cs3-block-"+id,key)
        guard let kind = bytes.first, bytes.count > 1 else { throw Self.damaged }
        var raw:Data
        if kind == 0 { raw = Data(bytes.dropFirst()) }
        else {
            guard kind == 1 else { throw Self.damaged }
            raw = Data(count:Self.block+1)
            let n = raw.withUnsafeMutableBytes { (out:UnsafeMutableRawBufferPointer) in
                bytes.withUnsafeBytes { (src:UnsafeRawBufferPointer) in
                    compression_decode_buffer(out.baseAddress!.assumingMemoryBound(to:UInt8.self),out.count,
                        src.baseAddress!.advanced(by:1).assumingMemoryBound(to:UInt8.self),src.count-1,nil,COMPRESSION_LZFSE)
                }
            }
            guard n > 0 && n <= Self.block else { throw Self.damaged }
            raw.count = n
        }
        guard digest(raw,key:key) == id else { throw Self.damaged }
        return raw
    }
    private func snapshot(_ url:URL,key:SymmetricKey,name:String?=nil) throws -> Snapshot {
        let data = try open(readFile(url,limit:64*1024*1024),"cs3-index-"+(name ?? url.lastPathComponent),key)
        let snap = try JSONDecoder().decode(Snapshot.self,from:data)
        guard !snap.files.isEmpty, Set(snap.files.map(\.name)).count == snap.files.count,
              snap.files.allSatisfy({ Self.allowed($0.name) && $0.tag.size >= 0 &&
                  $0.ids.count == Int($0.tag.size)/Self.block + ($0.tag.size % Int64(Self.block) == 0 ? 0 : 1) }),
              Set(snap.files.flatMap(\.ids)) == Set(snap.objects.keys),
              snap.objects.keys.allSatisfy({ $0.range(of:"^[a-f0-9]{64}$",options:.regularExpression) != nil })
        else { throw Self.damaged }
        return snap
    }
    private func snapshots() throws -> [URL] {
        try list().filter { $0.pathExtension == "cs3" }
    }
    func verifySnapshot(_ url:URL,key:SymmetricKey,progress:(Double)->Void) throws -> Int {
        let snap = try snapshot(url,key:key)
        var seen = [String:Int]()
        for (i,file) in snap.files.enumerated() {
            var left = Int(file.tag.size)
            for id in file.ids {
                try Task.checkCancellation()
                if seen[id] == nil {
                    seen[id] = try autoreleasepool { try decodeBlock(object(id),id:id,key:key).count }
                }
                guard seen[id] == min(Self.block,left) else { throw Self.damaged }
                left -= min(Self.block,left)
            }
            progress(Double(i+1)/Double(snap.files.count))
        }
        return snap.files.count
    }

    // The caller owns the existing cross-process lease throughout publication and pruning.
    func write(key:SymmetricKey,idle:() throws -> Void,progress:(Double)->Void) throws -> URL {
        do { return try incremental(key:key,idle:idle,progress:progress) }
        catch { if Self.diskFull(error) { throw Self.lowSpace }; throw error }
    }
    private func incremental(key:SymmetricKey,idle:() throws -> Void,progress:(Double)->Void) throws -> URL {
        try idle(); try Task.checkCancellation()
        let files = try catalog()
        guard !files.isEmpty else { throw Issue("没有可备份的会话或索引，未切换。") }
        let local = Local(root:directory)
        try local.prepare(directory)
        try preflight()
        try local.prepare(chunks)
        let prior = try snapshots()
        let previous = try prior.first.map { try snapshot($0,key:key) }
        let index = Dictionary(uniqueKeysWithValues:(previous?.files ?? []).map { ($0.name,$0) })
        var records = [Record](), objects = [String:FileTag]()
        var created = [URL](), committed = false
        defer { if !committed { for url in created { try? fm.removeItem(at:url) } } }
        let total = max(1,files.reduce(Int64(0)) { $0+$1.tag.size })
        var done:Int64 = 0, last = -1
        func advance(_ count:Int64) {
            done += count
            let tick = Int(Double(done)*100/Double(total))
            if tick != last { last = tick; progress(Double(tick)/101) }
        }
        func reuse(_ id:String) throws -> Bool {
            if objects[id] != nil { return true }
            guard let expected = previous?.objects[id] else { return false }
            guard (try? FileTag(object(id))) == expected else { throw Self.damaged }
            objects[id] = expected
            return true
        }
        for file in files {
            try Task.checkCancellation()
            if let old = index[file.name], old.tag == file.tag {
                for id in old.ids { guard try reuse(id) else { throw Self.damaged } }
                records.append(old)
                advance(file.tag.size)
                continue
            }
            let input = try file.tag.reader(file.url)
            defer { try? input.close() }
            var ids = [String](), remaining = Int(file.tag.size)
            while remaining > 0 {
                try Task.checkCancellation()
                let size = min(remaining,Self.block)
                try autoreleasepool {
                    guard let raw = try input.read(upToCount:size),raw.count == size else { throw Issue("会话正在更新，未切换。") }
                    let id = digest(raw,key:key)
                    ids.append(id)
                    if try reuse(id) { return }
                    let url = object(id)
                    if fm.fileExists(atPath:url.path) {
                        guard try decodeBlock(url,id:id,key:key) == raw else { throw Self.damaged }
                    } else {
                        if created.count % 16 == 0 { try preflight() }
                        let packed = try seal(encoded(raw),"cs3-block-"+id,key)
                        try publish(packed,to:url) { tmp in
                            guard try decodeBlock(tmp,id:id,key:key) == raw else { throw Self.damaged }
                        }
                        created.append(url)
                    }
                    objects[id] = try FileTag(url)
                }
                remaining -= size
                advance(Int64(size))
            }
            records.append(Record(name:file.name,tag:file.tag,ids:ids))
        }
        let state = Snapshot(files:records,objects:objects)
        func stable() throws {
            try Task.checkCancellation(); try idle()
            for (id,stamp) in objects {
                guard (try? FileTag(object(id))) == stamp else { throw Self.damaged }
            }
            guard try catalog() == files else { throw Issue("历史文件在备份期间发生变化。请退出客户端后重试。") }
            try Task.checkCancellation()
        }
        if let latest = prior.first, previous == state {
            try stable(); progress(1); return latest
        }
        try preflight()
        let name = "Codex-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString).cs3"
        let url = directory.appendingPathComponent(name)
        let data = try seal(JSONEncoder().encode(state),"cs3-index-"+name,key)
        try publish(data,to:url) { tmp in
            guard try snapshot(tmp,key:key,name:name) == state else { throw Self.damaged }
            try stable()
        }
        committed = true
        // Do not collect any objects unless all remaining manifests are readable.
        try? prune(prior,key:key,current:state)
        progress(1)
        return url
    }
    private func prune(_ prior:[URL],key:SymmetricKey,current:Snapshot) throws {
        var keep = Set(current.objects.keys)
        for old in prior.prefix(2) { keep.formUnion(try snapshot(old,key:key).objects.keys) }
        for old in prior.dropFirst(2) { _ = try FileTag(old); try fm.removeItem(at:old) }
        for url in try fm.contentsOfDirectory(at:chunks,includingPropertiesForKeys:nil) {
            let name = url.lastPathComponent
            guard name.range(of:#"^[a-f0-9]{64}\.block$"#,options:.regularExpression) != nil,
                  !keep.contains(String(name.prefix(64))), (try? FileTag(url)) != nil else { continue }
            try fm.removeItem(at:url)
        }
    }
}
