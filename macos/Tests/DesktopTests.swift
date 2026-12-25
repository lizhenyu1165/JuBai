import Foundation

@MainActor private final class SimDesktop:DesktopControl {
    let app:DesktopInstance
    var running:DesktopInstance?
    var external=false
    func outsideClient() -> Bool { external }
    var refusal=false,locked=false,openError=false,ambiguous=false
    var ticks=0,quitCount=0,opened=[URL]()
    var onTick:((SimDesktop)->Void)?
    var account="A"
    var committed=false
    var checks=[String]()
    init(_ name:String?="ChatGPT") {
        app=DesktopInstance(path:URL(fileURLWithPath:"/mock/"+(name ?? "Codex")+".app"),pid:100,started:Date(timeIntervalSince1970:5))
        if name != nil { running=app }
    }
    func current() throws -> DesktopInstance? {
        if ambiguous { throw Issue("模拟多个应用") }
        return running
    }
    func occupied(except:DesktopInstance?) -> Bool { locked }
    func requestQuit(_ instance:DesktopInstance) throws {
        precondition(instance==running)
        quitCount+=1
        if refusal { throw Issue("模拟拒绝退出") }
        if onTick==nil { running=nil }
    }
    func tick() async throws { ticks+=1; onTick?(self); try Task.checkCancellation() }
    func openOnce(_ path:URL) async throws {
        opened.append(path)
        if openError { throw Issue("模拟打开失败") }
        running=app
    }
    func verify(_ expected:String) async -> Bool {
        checks.append(expected)
        return !Task.isCancelled && expected==account
    }
    func swap(_ cycle:DesktopCycle,from:String="A",to:String="B") async throws -> String {
        try await cycle.prepare { _ in }
        guard account==from,running==nil,!locked else { throw Issue("模拟登录或应用状态异常") }
        account=to; committed=true
        return await cycle.finish(expected:to,success:true,verify:verify)
    }
}

extension Tests {
    @MainActor static func desktopLifecycle() async throws {
        for name in ["ChatGPT","Codex"] {
            let c=SimDesktop(name),cycle=try DesktopCycle(c)
            let result=try await c.swap(cycle)
            check(c.quitCount==1 && c.committed && c.account=="B" && c.opened==[c.app.path] && c.checks==["B"] && result.isEmpty,"模拟 " + name + " 正常退出、核对新登录、恢复同一路径")
            _=await cycle.finish(expected:"B",success:true,verify:c.verify)
            check(c.opened.count==1,"模拟 " + name + " 重复完成只启动一次")
            let back=try DesktopCycle(c)
            _=try await c.swap(back,from:"B",to:"A")
            check(c.account=="A" && c.opened.count==2 && c.quitCount==2,"模拟 " + name + " 从 B 切回 A 恢复运行")
        }
        let packaged="/Applications/ChatGPT.app/Contents/Frameworks/Codex Framework.framework/Versions/159.0.1/Helpers/browser_crashpad_handler"
        check(Clients.reporterLocation(packaged) && !Clients.reporterLocation("/mock/browser_crashpad_handler") && !Clients.reporterLocation(packaged+"-other"),"崩溃报告助手仅匹配指定安装路径及名称")
        let transient=SimDesktop()
        transient.onTick={ c in c.running=nil; c.locked = c.ticks==1; c.external=true }
        check((try? await transient.swap(DesktopCycle(transient)))==nil && !transient.committed,"退出时短暂出现的新客户端也中止切换")
        let closed=SimDesktop(nil)
        let inactive=try DesktopCycle(closed)
        _=try await closed.swap(inactive)
        check(!inactive.wasOpen && closed.account=="B" && closed.opened.isEmpty && closed.quitCount==0,"原本关闭只切换，不退出不启动")
        let late=SimDesktop(nil),snapshot=try DesktopCycle(late)
        late.running=late.app
        check((try? await late.swap(snapshot))==nil && late.quitCount==0 && !late.committed,"确认期间新开应用不擅自退出")
        let replaced=SimDesktop(),first=try DesktopCycle(replaced)
        replaced.running=DesktopInstance(path:replaced.app.path,pid:111,started:Date())
        check((try? await replaced.swap(first))==nil && replaced.quitCount==0 && !replaced.committed,"同路径换进程后停止")
        let refusal=SimDesktop()
        refusal.refusal=true
        check((try? await refusal.swap(DesktopCycle(refusal)))==nil && refusal.quitCount==1 && !refusal.committed && refusal.opened.isEmpty,"系统拒绝正常退出时不切换")
        let sheet=SimDesktop()
        sheet.onTick={_ in}
        let waiting=try DesktopCycle(sheet,limit:4)
        check((try? await sheet.swap(waiting))==nil && sheet.ticks==4 && !sheet.committed,"保存对话框未处理或退出取消，等待超时不切换")
        _=await waiting.finish(expected:"A",success:false,verify:sheet.verify)
        check(sheet.running==sheet.app && sheet.opened.isEmpty && sheet.quitCount==1,"退出被取消时不重复退出或重启")
        let delayed=SimDesktop()
        delayed.onTick={ c in
            if c.ticks==2 { c.running=nil;c.locked=true }
            if c.ticks==5 { c.locked=false }
        }
        _=try await delayed.swap(DesktopCycle(delayed))
        check(delayed.ticks>=7 && delayed.committed,"收到退出请求后等待进程和助手完全结束")
        let terminal=SimDesktop()
        terminal.locked=true
        check((try? await terminal.swap(DesktopCycle(terminal)))==nil && !terminal.committed && terminal.quitCount==0,"其他客户端占用不触碰桌面应用")
        let during=SimDesktop()
        during.onTick={ c in c.running=nil;c.locked=true }
        let conflict=try DesktopCycle(during)
        check((try? await during.swap(conflict))==nil && !during.committed,"退出期间有其他客户端占用，禁止切换")
        _=await conflict.finish(expected:"A",success:false,verify:during.verify)
        check(during.opened.isEmpty,"其他程序仍占用不盲目恢复")
        let before=SimDesktop(),pre=try DesktopCycle(before)
        let cancelBefore=Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            try await pre.prepare { _ in }
        }
        _=try? await cancelBefore.value
        check(before.quitCount==0 && !before.committed,"预检取消不请求退出")
        let cancel=SimDesktop(),pending=try DesktopCycle(cancel)
        cancel.onTick={ c in
            if c.ticks==1 { withUnsafeCurrentTask { $0?.cancel() } }
            if c.ticks==2 { c.running=nil }
        }
        let cancelled=Task { @MainActor in
            do { _=try await cancel.swap(pending) }
            catch { _=await pending.finish(expected:"A",success:false,verify:cancel.verify) }
        }
        await cancelled.value
        check(!cancel.committed && cancel.checks==["A"] && cancel.opened==[cancel.app.path],"退出途中取消，延迟退出后复核原身份并恢复")
        let failed=SimDesktop(),rollback=try DesktopCycle(failed)
        try await rollback.prepare { _ in }
        _=await rollback.finish(expected:"A",success:false,verify:failed.verify)
        check(failed.opened==[failed.app.path] && failed.checks==["A"],"备份失败或已回退，仅在原身份确认后重新打开")
        for success in [false,true] {
            let changed=SimDesktop(),stop=try DesktopCycle(changed)
            try await stop.prepare { _ in }
            changed.account="C"
            let warning=await stop.finish(expected:success ? "B":"A",success:success,verify:changed.verify)
            check(changed.opened.isEmpty && warning.contains("无法确认"),success ? "成功后身份变化不打开":"失败后原身份不明不打开")
        }
        let open=SimDesktop(),cycle=try DesktopCycle(open)
        try await cycle.prepare { _ in }
        _=await cycle.finish(expected:"B",success:true) { _ in open.running=open.app; return true }
        check(open.opened.isEmpty,"核对期间用户自行启动，不另开实例")
        let broken=SimDesktop()
        broken.openError=true
        let msg=try await broken.swap(DesktopCycle(broken))
        check(broken.account=="B" && broken.opened.count==1 && msg.contains("手动"),"重开失败保留已切换账号并提示手动检查")
        let duplicate=SimDesktop()
        duplicate.ambiguous=true
        check((try? DesktopCycle(duplicate))==nil && duplicate.quitCount==0,"无法唯一确认应用时停止")
        let data=Data(#"{"reopen":false,"approved":true,"grace":true,"labels":[]}"#.utf8)
        let prefs=try JSONDecoder().decode(Options.self,from:data)
        check(!prefs.reopen && prefs.grace && prefs.approved,"旧设置仍能读取，旧开关不参与启动决策")
    }
}
