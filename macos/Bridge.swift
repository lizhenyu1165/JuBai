import Foundation
import AppKit

typealias Object = [String:Any]
final class Bridge {
    let process = Process(), input = Pipe(), output = Pipe()
    var buffer = Data()
    var sequence = 0
    var events = [Object]()
    var notifiedPlan = ""
    var resolvedHome: String?
    var deadlineSeconds: TimeInterval = 35
    init(program: URL, arguments: [String], directory: URL, env: [String:String]) throws {
        process.executableURL = program; process.arguments = arguments
        process.currentDirectoryURL = directory; process.environment = env
        process.standardInput = input; process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
    let gone = Issue("Codex 没有响应。请检查 ChatGPT 安装、钥匙串和工作区权限，然后重试。")
    let format = Issue("官方接口返回格式不兼容，未继续操作。请检查 Codex 版本。")
    init(local: Local, id: UUID, mock: URL? = nil) throws {
        try local.setup(id)
        process.executableURL = mock ?? cli
        process.arguments = mock == nil ? flags + ["app-server","--stdio"] : ["--mock-server"]
        process.currentDirectoryURL = local.home(id)
        process.environment = local.env(id)
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
    func close() {
        try? input.fileHandleForWriting.close()
        if process.isRunning { process.terminate() }
    }
    func finish() {
        try? input.fileHandleForWriting.close()
        for _ in 0..<15 where process.isRunning { usleep(20_000) }
        if process.isRunning { process.terminate() }
        for _ in 0..<30 where process.isRunning { usleep(20_000) }
    }
    deinit { if process.isRunning { close() } }
    func send(_ obj: Object) throws {
        var data = try JSONSerialization.data(withJSONObject: obj)
        data.append(10)
        try input.fileHandleForWriting.write(contentsOf: data)
    }
    func receive(_ deadline: TimeInterval) async throws -> Object {
        var chunk = [UInt8](repeating:0,count:65536)
        var start = buffer.startIndex
        while true {
            try Task.checkCancellation()
            if let index = buffer[start...].firstIndex(of: 10) {
                let line = buffer[..<index]
                buffer.removeSubrange(...index)
                guard let obj = try JSONSerialization.jsonObject(with: line) as? Object else { throw format }
                return obj
            }
            start = buffer.endIndex
            guard ProcessInfo.processInfo.systemUptime < deadline else { throw Issue("操作超时。请检查网络或重新登录，原选择已保留。") }
            var fd = pollfd(fd:output.fileHandleForReading.fileDescriptor, events:Int16(POLLIN), revents:0)
            if poll(&fd,1,0) > 0 {
                let n = Darwin.read(fd.fd,&chunk,chunk.count)
                guard n > 0 else { throw gone }
                buffer.append(contentsOf:chunk.prefix(n))
                if buffer.count > 48*1024*1024 { throw Issue("单页历史过大，请在官方终端中查看。") }
            } else {
                try await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }
    func call(_ method: String, _ params: Object) async throws -> Object {
        try Task.checkCancellation()
        sequence += 1
        try send(["method":method,"params":params,"id":sequence])
        let deadline = ProcessInfo.processInfo.systemUptime + deadlineSeconds
        while true {
            let obj = try await receive(deadline)
            if obj["method"] as? String == "account/updated", let e = obj["params"] as? Object, let plan = e["planType"] as? String { notifiedPlan = plan }
            if obj["method"] as? String == "account/login/completed", let e = obj["params"] as? Object { events.append(e) }
            if obj["method"] != nil {
                if let id = obj["id"] { try send(["id":id,"error":["code":-32601,"message":"Unsupported request"]]) }
                continue
            }
            guard obj["id"] as? Int == sequence else { continue }
            guard let result = obj["result"] as? Object else {
                throw Issue("官方接口未完成请求（\(method)）。请检查钥匙串、登录状态与工作区限制后重试。")
            }
            return result
        }
    }
    func start() async throws {
        let response = try await call("initialize",["clientInfo":["name":"codex_switch_mac","title":"橘白","version":"2.4.0"],"capabilities":["experimentalApi":true]])
        resolvedHome = response["codexHome"] as? String
        try send(["method":"initialized"])
    }
    static func safeLogin(_ s: String) -> URL? {
        guard let u = URL(string:s), u.scheme == "https", u.user == nil, u.password == nil, u.port == nil,
              ["auth.openai.com","auth0.openai.com","chatgpt.com"].contains(u.host?.lowercased() ?? "") else { return nil }
        return u
    }
    func login(adding: Bool = false, open: @MainActor (URL) -> Bool) async throws {
        let outcome = try await adding ? call("accountSession/add",["switchToAddedAccount":false]) : call("account/login/start",["type":"chatgpt"])
        guard let id = outcome["loginId"] as? String, let link = outcome["authUrl"] as? String,
              let url = Self.safeLogin(link) else { throw Issue("无法确认官方登录地址，已停止。") }
        do {
            try Task.checkCancellation()
            guard await open(url) else { throw Issue("未能打开默认浏览器，请检查系统设置。") }
            let deadline = ProcessInfo.processInfo.systemUptime + 300
            while true {
                let event: Object
                if !events.isEmpty { event = events.removeFirst() }
                else {
                    let obj = try await receive(deadline)
                    guard obj["method"] as? String == "account/login/completed", let p = obj["params"] as? Object else { continue }
                    event = p
                }
                if event["loginId"] as? String != id { continue }
                guard event["success"] as? Bool == true else { throw Issue("浏览器登录未完成。请确认使用正确的账号及工作区后重试。") }
                return
            }
        } catch {
            sequence += 1
            try? send(["method":"account/login/cancel","params":["loginId":id],"id":sequence])
            throw error
        }
    }
    func identity() async throws -> Identity? {
        let result = try await call("account/read",["refreshToken":false])
        guard let account = result["account"] as? Object else { return nil }
        guard account["type"] as? String == "chatgpt", let email = account["email"] as? String, email.contains("@") else {
            throw Issue("无法核对 ChatGPT 登录邮箱，请使用官方浏览器登录。")
        }
        return Identity(email:email,plan:(account["planType"] as? String ?? "").capitalized)
    }
    static func text(_ item: Object) -> String? {
        switch item["type"] as? String {
        case "agentMessage":
            if let t = item["text"] as? String, !t.isEmpty { return "Codex\n" + t }
        case "userMessage":
            let t = (item["content"] as? [Object] ?? []).compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }.joined(separator:"\n")
            if !t.isEmpty { return "你\n" + t }
        default: break
        }
        return nil
    }
    func snapshot(_ id: UUID, progress: @MainActor (Int) -> Void) async throws -> Snapshot {
        var threads = [Transcript](), cursor: String?, seen = Set<String>(), size = 0
        repeat {
            var q: Object = ["currentAccountOnly":true,"archived":false,"sourceKinds":["cli"],"sortKey":"updated_at","limit":25]
            q["cursor"] = cursor
            let page = try await call("thread/list",q)
            guard let rows = page["data"] as? [Object] else { throw format }
            for row in rows {
                guard let tid = row["id"] as? String, UUID(uuidString:tid) != nil else { throw format }
                if !seen.insert(tid).inserted { continue }
                await progress(seen.count)
                var messages = [String](), next: String?, turns = Set<String>()
                repeat {
                    var req: Object = ["threadId":tid,"itemsView":"full","sortDirection":"asc","limit":8]
                    req["cursor"] = next
                    let part = try await call("thread/turns/list",req)
                    guard let data = part["data"] as? [Object] else { throw format }
                    for turn in data {
                        guard let items = turn["items"] as? [Object], (turn["itemsView"] as? String ?? "full") == "full" else { throw format }
                        for text in items.compactMap(Self.text) {
                            size += text.utf8.count
                            guard size <= 64*1024*1024 else { throw Issue("文字总量超过本版 64 MB 上限，未写入不完整备份。") }
                            messages.append(text)
                        }
                    }
                    next = part["nextCursor"] as? String
                    if let next, !turns.insert(next).inserted { throw format }
                } while next != nil
                if !messages.isEmpty {
                    let name = (row["name"] as? String) ?? (row["preview"] as? String) ?? ""
                    threads.append(Transcript(id:tid,title:name.isEmpty ? "本机会话" : String(name.prefix(64)),messages:messages))
                }
            }
            let last = cursor
            cursor = page["nextCursor"] as? String
            if let cursor, cursor == last { throw format }
        } while cursor != nil
        guard !threads.isEmpty else { throw Issue("这个账号还没有可备份的未归档 CLI 文字会话。") }
        return Snapshot(owner:id, threads:threads)
    }
}

// Session handles live only in memory. The server must explicitly support switching.
struct LoginSlot {
    let id: String, workspace: String
    let identity: Identity
    let active: Bool
    init?(_ item: Object) {
        guard let id = item["sessionId"] as? String, !id.isEmpty,
              let email = item["email"] as? String, email.contains("@"),
              let account = item["selectedWorkspaceAccountId"] as? String, !account.isEmpty,
              let spaces = item["workspaces"] as? [Object],
              spaces.contains(where: { $0["accountId"] as? String == account &&
                  $0["isDeactivated"] as? Bool != true && $0["canAccessWithSession"] as? Bool != false }) else { return nil }
        self.id = id; workspace = account
        identity = Identity(email:email,plan:"")
        active = item["isActive"] as? Bool == true
    }
}
extension Bridge {
    func slots() async throws -> [LoginSlot]? {
        let reply = try await call("accountSession/list",["refreshWorkspaceMetadata":false])
        guard reply["supportsChatgptAccountSwitching"] as? Bool == true else { return nil }
        guard let raw = reply["sessions"] as? [Object] else { throw format }
        return raw.compactMap(LoginSlot.init)
    }
    func activate(_ slot: LoginSlot) async throws -> Identity {
        let response = try await call("accountSession/switch",["sessionId":slot.id,"accountId":slot.workspace,"allowBrowserLogin":false])
        guard let raw = response["sessions"] as? [Object],
              raw.compactMap(LoginSlot.init).contains(where:{$0.id == slot.id && $0.active && $0.workspace == slot.workspace}),
              let who = try await identity(), who.fingerprint == slot.identity.fingerprint else {
            throw Issue("官方未确认目标账号或工作区。请重新登录后核对。")
        }
        return who
    }
}
