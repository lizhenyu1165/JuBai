import Foundation
import CryptoKit

func mockServer() {
    func reply(_ o: Object) {
        var b = try! JSONSerialization.data(withJSONObject:o)
        b.append(10); FileHandle.standardOutput.write(b)
    }
    let t = "12345678-1234-4567-9876-123456789abc"
    var active = "A"
    func accounts() -> Object {
        let all: [Object] = ["A","B"].map { user in
            let workspace: Object = ["accountId":"workspace" + user,"canAccessWithSession":true]
            return ["sessionId":user,"email": user == "A" ? "first@example.com" : "second@example.com",
                    "selectedWorkspaceAccountId":"workspace" + user,"workspaces":[workspace],"isActive":active == user]
        }
        return ["sessions":all,"supportsChatgptAccountSwitching":true,"activeSessionId":active]
    }
    while let line = readLine() {
        guard let o = try? JSONSerialization.jsonObject(with:Data(line.utf8)) as? Object, let n = o["id"] else { continue }
        let p = o["params"] as? Object ?? [:]
        var r: Object = [:]
        switch o["method"] as? String {
        case "initialize": r = ["userAgent":"Mock"]
        case "accountSession/list": r = accounts()
        case "accountSession/switch":
            guard let user = p["sessionId"] as? String, p["accountId"] as? String == "workspace" + user, p["allowBrowserLogin"] as? Bool == false else { exit(8) }
            active = user; r = accounts()
        case "account/login/start","accountSession/add":
            r = ["loginId":"mock","authUrl":"https://auth.openai.com/mock"]
            reply(["method":"account/login/completed","params":["loginId":"mock","success":true]])
        case "account/read": r = ["account":["type":"chatgpt","email":active == "A" ? "first@example.com" : "second@example.com","planType":"pro"]]
        case "thread/list":
            guard p["currentAccountOnly"] as? Bool == true else { exit(3) }
            r = ["data":[["id":t,"name":"测试会话"]]]
        case "thread/turns/list":
            if p["cursor"] == nil {
                let items: [Object] = [["type":"userMessage","content":[["type":"text","text":"你好"],["type":"image","url":"omit"]]],["type":"commandExecution","text":"omit"]]
                r = ["data":[["items":items]],"nextCursor":"second"]
            } else { r = ["data":[["items":[["type":"agentMessage","text":"已完成"]]]]] }
        default: reply(["id":n,"error":["message":"mock"]]); continue
        }
        reply(["id":n,"result":r])
    }
}
@main struct Tests {
    static var total = 0
    static func check(_ condition:Bool,_ label:String) {
        if !condition { fatalError("FAIL " + label) }
        total += 1; print("PASS",label)
    }
    @MainActor static func main() async throws {
        if CommandLine.arguments.contains("--mock-server") { mockServer(); return }
        signal(SIGPIPE,SIG_IGN)
        let sandbox = URL(fileURLWithPath:CommandLine.arguments[1]).resolvingSymlinksInPath().appendingPathComponent("测试 ' \(UUID().uuidString)")
        let local = Local(root:sandbox.appendingPathComponent("store"))
        let exe = URL(fileURLWithPath:CommandLine.arguments[0]).standardizedFileURL
        let rpc = try Bridge(local:local,id:UUID(),mock:exe)
        defer { rpc.close() }
        try await rpc.start()
        try await rpc.login { $0.host == "auth.openai.com" }
        check(Bridge.safeLogin("https://auth.openai.com.other.test/example") == nil && Bridge.safeLogin("http://auth.openai.com") == nil,"官方登录地址白名单、乱序回调")
        let who = try await rpc.identity()!
        check(who.hint == "f•••@example.com" && who.plan == "Pro","身份掩码与计划")
        var settings = Settings()
        check(settings.insistShared,"默认优先保留同一会话目录")
        let a = try who.check(Profile(name:"甲"),in:settings)
        settings.put(a);try settings.select(a)
        check((try? who.check(Profile(name:"乙"),in:settings)) == nil,"重复账号拒绝")
        let other = Identity(email:"second@example.com",plan:"Pro")
        check((try? other.check(a,in:settings)) == nil,"身份变化拒绝")
        let b = try other.check(Profile(name:"乙"),in:settings)
        settings.put(b); try settings.select(b)
        check(settings.previous == a.id && settings.current == b,"切换及回退记录")
        check((try? settings.select(Profile(name:"未登录"))) == nil && settings.current == b,"未登录时保留选择")
        try local.save(settings)
        check(try local.load() == settings,"原子设置写入与重读")
        check(local.home(a.id) != local.home(b.id) && local.env(a.id)["OPENAI_API_KEY"] == nil,"隔离目录与环境变量")
        check((try? local.project(settings)) == nil,"无项目时拦截")
        do {
            let lock = try Lease(local.lock)
            check((try? Lease(local.lock)) == nil,"运行锁互斥")
            withExtendedLifetime(lock) {}
        }
        check((try? Lease(local.lock)) != nil,"运行锁释放")
        let snap = try await rpc.snapshot(a.id) { _ in }
        check(snap.threads.first?.messages == ["你\n你好","Codex\n已完成"],"分页历史，排除工具与图片")
        try await rpc.login(adding:true) { $0.host == "auth.openai.com" }
        let slots = try await rpc.slots()!
        check(slots.count == 2 && slots[0].active,"官方多账号添加与列表模拟")
        let next = try await rpc.activate(slots[1])
        check(next.fingerprint == other.fingerprint,"按本人账号与已选工作区切换")
        let again = try await rpc.snapshot(b.id) { _ in }
        check(again.threads[0].id == snap.threads[0].id,"模拟共用环境同一会话 ID 可见")
        let prior = try await rpc.activate(slots[0])
        check(prior.fingerprint == who.fingerprint,"官方切回及复核模拟")
        let bad: Object = ["sessionId":"B","email":"b@example.com","selectedWorkspaceAccountId":"w","workspaces":[["accountId":"w","canAccessWithSession":false]]]
        check(LoginSlot(bad) == nil,"未授权工作区拦截")
        let hand = try snap.handoff(to:b.id,from:a.name,text:"只交接这句话")
        check(hand.owner == b.id && hand.threads[0].messages == ["只交接这句话"] && hand.threads[0].id != snap.threads[0].id,"仅交接确认文字，独立标识")
        check((try? hand.handoff(to:a.id,from:b.name,text:"不允许")) == nil,"拒绝再次转交")
        let fresh = SymmetricKey(size:.bits256)
        let received = try local.store(hand,key:fresh)
        check(try local.read(received,id:b.id,key:fresh).sender == a.name && received.lastPathComponent.contains("handoff"),"接收人本地解密交接")
        let key = SymmetricKey(size:.bits256)
        let url = try local.store(snap,key:key)
        check(try local.read(url,id:a.id,key:key).threads.first?.messages == snap.threads.first?.messages,"模拟密钥加密与解密")
        check((try? local.read(url,id:b.id,key:key)) == nil,"拒绝其他账号备份")
        var data = try Data(contentsOf:url)
        check(data.range(of:Data("你好".utf8)) == nil,"密文中无明文")
        data[data.count-1] ^= 1
        try data.write(to:url)
        check((try? local.read(url,id:a.id,key:key)) == nil,"损坏备份拒绝")
        let model = Model(demo:true,local:local)
        let before = model.settings
        model.reloadFiles(); model.show(model.files[0])
        try model.deliver(model.viewer!,to:before.profiles[1].id,text:"只交接已确认的文字")
        let target = before.profiles[1]
        model.run(.select,target)
        try await Task.sleep(nanoseconds:950_000_000)
        model.cancel()
        while model.busy { try await Task.sleep(nanoseconds:40_000_000) }
        check(model.settings == before && model.status.contains("取消"),"取消预检")
        try await model.perform(.select,target)
        check(model.settings.active == target.id && !model.running,"模拟一键切换")
        model.reloadFiles(); model.show(model.files[0])
        check(model.viewer?.threads.first?.messages == ["只交接已确认的文字"],"模拟 A 交接、B 切换并查看")
        try await model.perform(.select,before.profiles[0])
        check(model.settings.active == before.active,"模拟切回")
        check(try local.load() == settings,"演示未写入实际设置")
        let workspace = sandbox.appendingPathComponent("空 格 ' $HOME ; 中文")
        try local.prepare(workspace)
        settings.project = workspace.path
        var shared = settings
        shared.profiles[0].space = shared.common; shared.profiles[1].space = shared.common
        let left = try local.makeCommand(shared,resume:true)
        let rawLeft = try String(contentsOf:left,encoding:.utf8)
        try shared.select(shared.profiles[0])
        let right = try local.makeCommand(shared,resume:true)
        let rawRight = try String(contentsOf:right,encoding:.utf8)
        let folder = local.home(shared.common).path.replacingOccurrences(of:"'",with:"'\\''")
        check(rawLeft.contains(folder) && rawRight.contains(folder),"A/B 续聊启动脚本共用同一个 CODEX_HOME")
        let command = try local.makeCommand(settings,resume:true)
        var script = try String(contentsOf:command,encoding:.utf8)
        check(script.contains("--no-daemon") && script.contains("keyring") && script.contains("'resume' '--all'"),"仅钥匙串及续聊参数")
        let fake = sandbox.appendingPathComponent("mock-cli")
        let ready = sandbox.appendingPathComponent("mock-ready")
        let release = sandbox.appendingPathComponent("mock-release")
        let shell = """
        #!/bin/zsh -f
        [[ "$CODEX_HOME" = \(quoted(local.home(b.id).path)) ]] || exit 10
        # macOS can expose the same temporary directory under two absolute paths.
        # Compare the real working directory, not the shell's spelling of PWD.
        [[ . -ef \(quoted(workspace.path)) ]] || exit 11
        : > \(quoted(ready.path))
        for i in {1..150}; do
            [[ -f \(quoted(release.path)) ]] && exit 0
            /bin/sleep 0.05
        done
        exit 12
        """
        try Data(shell.utf8).write(to:fake,options:.withoutOverwriting)
        try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:fake.path)
        script = script.replacingOccurrences(of:quoted(cli.path),with:quoted(fake.path))
        guard !script.contains(cli.path) && script.contains(quoted(fake.path)) else { exit(4) }
        try Data(script.utf8).write(to:command)
        let shellTask = Process()
        shellTask.executableURL = URL(fileURLWithPath:"/bin/zsh")
        shellTask.arguments = ["-f",command.path]
        try shellTask.run()
        for _ in 0..<200 {
            if fm.fileExists(atPath:ready.path) || !shellTask.isRunning { break }
            try await Task.sleep(nanoseconds:40_000_000)
        }
        let entered = fm.fileExists(atPath:ready.path)
        let locked = entered && (try? Lease(local.lock)) == nil
        try Data().write(to:release)
        shellTask.waitUntilExit()
        FileHandle.standardError.write(Data("mock exit \(shellTask.terminationStatus), ready \(entered), locked \(locked)\n".utf8))
        check(shellTask.terminationStatus == 0 && locked,"模拟终端启动、运行互斥、路径转义")
        check(!fm.fileExists(atPath:command.path) && !fm.fileExists(atPath:local.ticket.path),"一次性启动文件自动清理")
        try await defaults(sandbox)
        try await desktopLifecycle()
        print("TOTAL",total)
    }
}
