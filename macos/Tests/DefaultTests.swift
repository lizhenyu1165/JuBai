import Foundation
import CryptoKit

extension Tests {
    @MainActor static func defaults(_ sandbox:URL) async throws {
        let root = sandbox.appendingPathComponent("V2")
        let home = root.appendingPathComponent("default")
        let local = Local(root:root.appendingPathComponent("state"))
        let endpoint = Endpoint(exe:URL(fileURLWithPath:"/usr/bin/true"),home:home)
        let engine = Engine(local:local,endpoints:(endpoint,endpoint))
        try local.prepare(home)
        let file = home.appendingPathComponent("auth.json")
        func synthetic(_ text:String)->Data {
            Data("{\"auth_mode\":\"chatgpt\",\"tokens\":{\"synthetic\":\"\(text)\"}}".utf8)
        }
        let a = synthetic("sim-A"), b = synthetic("sim-B"), other = synthetic("sim-C")
        try a.write(to:file)
        let workspace:Object = ["accountId":"w","kind":"personal","canAccessWithSession":true]
        let slot:Object = ["email":"one@example.com","sessionId":"one","selectedWorkspaceAccountId":"w","isActive":true,"workspaces":[workspace]]
        let listing:Object = ["sessions":[slot],"supportsChatgptAccountSwitching":false]
        let result = try Inspection.decode(account:["account":["email":"one@example.com","type":"chatgpt","planType":"pro"]],listing:listing,file:true)
        let dashboard = Dashboard(engine:engine)
        dashboard.pair = Pair(primary:result,bundled:result,sameRoot:true)
        check(!fm.fileExists(atPath:local.root.path) && dashboard.current != nil && dashboard.item?.plan == "Pro" && dashboard.options.labels.isEmpty,"无本工具配置首次启动，已有默认登录直接显示")
        check(dashboard.fileOK && dashboard.current?.saved == false && !fm.fileExists(atPath:engine.prefs.path),"仅识别不保存")
        check(try Inspection.decode(account:nil,listing:listing,file:true).current?.plan == "","官方套餐未返回时不猜测")
        let desktop = DesktopState.classify(installed:true,appPaths:[Endpoint.desktop.path])
        check(desktop == .open && desktop.status == "运行中","仅真实桌面应用的注册路径显示运行中")
        check(DesktopState.classify(installed:true,appPaths:[cli.path]) == .closed,"命令行进程不冒充桌面运行状态")
        check(DesktopState.classify(installed:false,appPaths:[]) == .unavailable,"桌面应用缺失时给出独立状态")
        dashboard.desktopState = .closed
        check(dashboard.cliStatus == "检测中" && dashboard.desktopState == .closed,"CLI 识别期间桌面状态不变")
        dashboard.initial = false
        check(dashboard.cliStatus == "已识别" && dashboard.desktopState.identityPrompt == "请在桌面版头像处确认","识别 CLI 账号不会标注桌面窗口已登录")
        check(dashboard.impact.contains("仅在共用登录时跟随"),"切换范围按实际共用登录说明")
        check(dashboard.detected?.id == result.current?.id && dashboard.visiblePlan == "Pro","首页显示核对过的本机登录与返回套餐")
        check(dashboard.needsSave && !dashboard.canSwitch,"首次切出前只提示本人保存，不自动保存")
        check(dashboard.notice.isEmpty && !dashboard.impact.contains("CLI"),"正常首页隐藏技术诊断")
        check(dashboard.switchedMessage.contains("头像菜单") && !dashboard.switchedMessage.contains("已同步"),"切换后提示核对桌面头像菜单")
        check(SavedLabel.visiblePlan("Unknown").isEmpty && SavedLabel.visiblePlan(" ").isEmpty,"隐藏未知与空套餐")
        dashboard.scanning = true
        check(dashboard.detected == nil && !dashboard.canSwitch,"刷新期间不展示旧账号或允许切换")
        dashboard.scanning = false
        dashboard.desktopState = .open
        dashboard.pair = Pair(primary:Inspection(),bundled:Inspection(),sameRoot:true)
        check(dashboard.cliStatus == "未确认登录" && dashboard.desktopState == .open && !dashboard.canChange,"桌面运行时 CLI 可独立显示未确认")
        dashboard.pair = Pair(primary:result,bundled:result,sameRoot:true)
        let metadata = dashboard.options.label(result.current!)
        var icon = metadata; icon.avatar = "🍊"; icon.title = "模拟用户"
        let edited = try JSONDecoder().decode(SavedLabel.self,from:JSONEncoder().encode(icon))
        check(edited.avatar == "🍊" && edited.displayName == "模拟用户" && edited.id == metadata.id,"本机头像及备注可读回，身份编号不变")
        let encoded = try JSONEncoder().encode(metadata)
        check(try JSONDecoder().decode(SavedLabel.self,from:encoded).avatar == nil,"旧版无头像记录兼容")
        let mock = Dashboard(mock:true,engine:engine)
        check(mock.canSwitch && mock.choices.count == 1 && !mock.choices.contains(where:{$0.id==mock.detected?.id}),"已保存账号可切换，列表不重复显示当前账号")
        mock.pair = Pair(primary:Inspection(),bundled:Inspection(),sameRoot:true)
        check(mock.detected == nil && !mock.canSwitch && mock.notice.contains("登录"),"无本机身份时提示登录并停用切换")
        mock.simulated()
        mock.errorReadingSettings = true
        check(!mock.canSwitch && mock.notice.contains("设置"),"设置读取异常时停用切换并提示检查")
        check(dashboard.item?.detailEmail == "one@example.com" && encoded.range(of:Data("one@example.com".utf8)) == nil,"完整邮箱仅在内存用于展开，不写入偏好")
        check(try JSONDecoder().decode(SavedLabel.self,from:encoded).savedAt == nil,"无时间字段的旧记录兼容")
        var timestamped = metadata; timestamped.savedAt = Date(timeIntervalSince1970:12345678)
        check(try JSONDecoder().decode(SavedLabel.self,from:JSONEncoder().encode(timestamped)).savedAt == timestamped.savedAt,"保存时间可读回")
        dashboard.terminalRunning = false
        check(dashboard.cliStatus == "已识别" && dashboard.terminalStatus != "运行中","命令行登录和运行状态相互独立")
        dashboard.terminalRunning = true; dashboard.desktopState = .closed
        check(dashboard.desktopState == .closed && dashboard.terminalStatus == "运行中","终端独立运行，桌面版关闭")
        dashboard.backups = [URL(fileURLWithPath:"/mock/Codex-1798171200-example.cs2")]
        check(dashboard.latestBackup?.timeIntervalSince1970 == 1798171200,"上次备份时间来自本机文件名")
        var changed = result; changed.current?.id = digest("other")
        dashboard.pair = Pair(primary:result,bundled:changed,sameRoot:true)
        check(dashboard.detected == nil && dashboard.visiblePlan.isEmpty && dashboard.notice.contains("不一致"),"身份冲突时隐藏争议账号及套餐，提醒核对")
        check(!dashboard.canChange && dashboard.pair?.conflict == true,"桌面随附 CLI 与终端身份不同则停止")
        dashboard.pair = Pair(primary:result,bundled:result,sameRoot:false)
        check(!dashboard.canChange,"默认目录不一致拒绝切换")
        var wrong = slot; wrong["email"] = "other@example.com"
        check((try? Inspection.decode(account:["account":["email":"one@example.com"]],listing:["sessions":[wrong]],file:true)) == nil,"两个身份接口矛盾时拒绝切换")
        var enterprise = slot;enterprise["workspaces"] = [["accountId":"w","kind":"workspace"]]
        check(try !Inspection.decode(account:nil,listing:["sessions":[enterprise]],file:true).fileSwitch,"已知组织工作区拒绝缓存切换")
        check(try !Inspection.decode(account:nil,listing:listing,file:false).fileSwitch,"官方钥匙串环境不进入文件流程")
        check(try !Inspection.decode(account:nil,listing:["sessions":[slot],"supportsChatgptAccountSwitching":true],file:true).fileSwitch,"官方多账号优先")
        check((try? Cache.validate(Data("{\"auth_mode\":\"api_key\"}".utf8))) == nil,"拒绝非 ChatGPT 文件")
        try local.prepare(local.root)
        try local.save(Settings(project:home.path,autoLaunch:true))
        let originalPrefs = try Data(contentsOf:local.prefs)
        try engine.save(Options())
        check(try Data(contentsOf:local.prefs) == originalPrefs && dashboard.project == home.path,"保留 1.0 项目和偏好")
        let session = home.appendingPathComponent("sessions/2026/01/mock.jsonl")
        try local.prepare(session.deletingLastPathComponent())
        let text = Data("fictional history - only".utf8)
        try text.write(to:session)
        for name in ["goals_1.sqlite","state_5.sqlite","state_5.sqlite-wal","thread_history_4.sqlite","history.jsonl","session_index.jsonl",".codex-global-state.json","ignored.log"] { try text.write(to:home.appendingPathComponent(name)) }
        let history = engine.history
        let catalog = try history.catalog()
        check(catalog.count == 8 && !catalog.contains(where:{$0.name == "auth.json" || $0.name.hasSuffix(".log")}),"备份仅选会话、索引和数据库及 WAL")
        let key = SymmetricKey(size:.bits256)
        let archive = try history.write(key:key,idle:{},progress:{_ in})
        check(try history.verify(archive,key:key,progress:{_ in}) == catalog.count,"增量备份逐块校验")
        var encrypted = try Data(contentsOf:archive)
        check(encrypted.range(of:text) == nil && encrypted.range(of:a) == nil,"备份无明文或登录文件")
        encrypted[encrypted.count-1] ^= 1
        try encrypted.write(to:archive)
        check((try? history.verify(archive,key:key,progress:{_ in})) == nil,"加密块损坏拦截")
        encrypted[encrypted.count-1] ^= 1
        try encrypted.write(to:archive)
        let link = home.appendingPathComponent("sessions/link.jsonl")
        try fm.createSymbolicLink(at:link,withDestinationURL:file)
        check((try? history.catalog()) == nil,"会话中的符号链接拒绝归档")
        try fm.removeItem(at:link)
        var mutated = false
        let bad = try? history.write(key:key,idle:{},progress:{_ in
            if !mutated { try? Data("new".utf8).write(to:session); mutated = true }
        })
        check(bad == nil && mutated,"历史在备份时更新则停止")
        try text.write(to:session)
        let large = Data(repeating:65,count:HistoryStore.block)
        try large.write(to:session)
        let initial = try history.write(key:key,idle:{},progress:{_ in})
        let same = try history.write(key:key,idle:{},progress:{_ in})
        check(initial == same,"未变时不创建重复快照")
        let before = try fm.contentsOfDirectory(at:history.chunks,includingPropertiesForKeys:nil)
        check(try before.count == 2 && (before.map { try FileTag($0).size }.reduce(0,+)) < 100000,"相同块只存一份，大块压缩后加密")
        for i in 1...4 {
            try (large + Data(repeating:66,count:i)).write(to:session)
            _ = try history.write(key:key,idle:{},progress:{_ in})
        }
        let kept = try fm.contentsOfDirectory(at:history.chunks,includingPropertiesForKeys:nil)
        check(kept.count == 5 && Set(before).isSubset(of:Set(kept)),"追加只写变化块，旧快照共享块可用")
        for snap in try history.list() { check(try history.verify(snap,key:key,progress:{_ in}) == 8,"轮换后完整校验") }
        let chunk = before[0]
        let intact = try Data(contentsOf:chunk)
        try Data([0]).write(to:chunk)
        check((try? history.verify(history.list()[0],key:key,progress:{_ in})) == nil,"拒绝被篡改的共享分块")
        try intact.write(to:chunk)
        check((try? HistoryStore.checkSpace(10)) == nil && HistoryStore.diskFull(NSError(domain:NSPOSIXErrorDomain,code:Int(ENOSPC))),"低空间预检和写满磁盘明确提示")
        check(try history.list().count == 3,"仅保留三份增量快照")
        // Preserve a genuine, single-file v2 fixture beside the shared store.
        let legacyURL = history.directory.appendingPathComponent("Codex-1798171200-"+UUID().uuidString+".cs2")
        let prefix = Data(UUID().uuidString.utf8)
        var legacyData = prefix
        let entries = [HistoryStore.Entry(name:"history.jsonl",size:Int64(text.count))]
        for (n,raw) in [try JSONEncoder().encode(entries),text].enumerated() {
            let frame = try AES.GCM.seal(raw,using:key,authenticating:prefix+Data(String(n).utf8)).combined!
            var length = UInt32(frame.count).bigEndian
            legacyData += withUnsafeBytes(of:&length) { Data($0) }
            legacyData += frame
        }
        try legacyData.write(to:legacyURL)
        check(try history.list().contains(legacyURL) && history.verify(legacyURL,key:key,progress:{_ in}) == 1,"旧版独立加密备份仍可校验")
        try text.write(to:session)
        let originalHistory = try history.catalog()
        func identity() throws ->String {
            let value = try Cache.read(file)
            return value == a ? "A" : value == b ? "B":"other"
        }
        try await Cache.transaction(path:file,original:a,target:b,expected:"A",goal:"B",idle:{},verify:{ try identity() })
        check(try identity() == "B","模拟文件原子 A → B")
        try await Cache.transaction(path:file,original:b,target:a,expected:"B",goal:"A",idle:{},verify:{ try identity() })
        check(try identity() == "A","模拟文件原子 B → A")
        check(try history.catalog() == originalHistory && Data(contentsOf:session) == text,"正反向切换不修改原库和会话")
        do {
            try await Cache.transaction(path:file,original:a,target:b,expected:"A",goal:"B",idle:{throw Issue("busy")},verify:{try identity()})
            check(false,"busy")
        } catch { check(try identity() == "A","客户端运行时拒绝提交") }
        let cancelled = Task {
            try await Task.sleep(nanoseconds:10_000_000)
            try await Cache.transaction(path:file,original:a,target:b,expected:"A",goal:"B",idle:{},verify:{try identity()})
        }
        cancelled.cancel(); _ = try? await cancelled.value
        check(try identity() == "A","取消时缓存不动")
        do {
            try await Cache.transaction(path:file,original:a,target:b,expected:"A",goal:"B",idle:{},verify:{try identity() == "B" ? "invalid":"A"})
            check(false,"rollback")
        } catch { check(try identity() == "A" && (error as? Issue)?.message.contains("已恢复") == true,"错误身份安全回退并复核") }
        do {
            try await Cache.transaction(path:file,original:a,target:b,expected:"A",goal:"B",idle:{},verify:{ try other.write(to:file); return "other" })
            check(false,"race")
        } catch { check(try Cache.read(file) == other,"第三方并发更新不被回退覆盖") }
        let script = try engine.terminalFile("",resume:true)
        let cmd = try String(contentsOf:script,encoding:.utf8)
        check(cmd.contains(quoted("CODEX_HOME="+home.path)) && cmd.contains("'resume' '--all'") && !cmd.contains("keyring"),"无需选择项目，原目录官方续聊脚本")
        check(try !fm.contentsOfDirectory(atPath:home.path).contains(where:{$0.hasPrefix(".switch-")}),"提交及回退后无交换文件")
    }
}
