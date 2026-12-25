import AppKit
import Security

// Stored only in memory, at the button click and before any first-use alert.
struct DesktopInstance:Equatable {
    let path:URL
    let pid:pid_t
    let started:Date
}

@MainActor protocol DesktopControl:AnyObject {
    func current() throws -> DesktopInstance?
    func occupied(except:DesktopInstance?) -> Bool
    func requestQuit(_ instance:DesktopInstance) throws
    func outsideClient() -> Bool
    func openOnce(_ path:URL) async throws
    func tick() async throws
}

@MainActor final class MacDesktop:DesktopControl {
    private var leaving=[pid_t:String]()
    static let bundleID = "com.openai.codex"
    static var apps:[NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier:bundleID).filter { !$0.isTerminated }
    }
    static func trusted(_ path:URL, pid:pid_t? = nil)->Bool {
        guard Endpoint.desktops.contains(where:{$0.path==path.standardizedFileURL.path}),
              path.path == path.resolvingSymlinksInPath().path else { return false }
        let rule = "anchor apple generic and identifier \"com.openai.codex\""
        let flags = SecCSFlags(rawValue:0)
        var req:SecRequirement?
        guard SecRequirementCreateWithString(rule as CFString,flags,&req)==errSecSuccess,let req else { return false }
        if let pid {
            var guest:SecCode?
            let attrs = [kSecGuestAttributePid as String:NSNumber(value:pid)] as CFDictionary
            guard SecCodeCopyGuestWithAttributes(nil,attrs,flags,&guest)==errSecSuccess,let guest else { return false }
            return SecCodeCheckValidity(guest,flags,req)==errSecSuccess && OfficialPublisher.running(guest)
        }
        var code:SecStaticCode?
        guard SecStaticCodeCreateWithPath(path as CFURL,flags,&code)==errSecSuccess,let code else { return false }
        return SecStaticCodeCheckValidity(code,SecCSFlags(rawValue:kSecCSDoNotValidateResources),req)==errSecSuccess && OfficialPublisher.matches(code)
    }
    func current() throws -> DesktopInstance? {
        let apps=Self.apps
        guard !apps.isEmpty else { return nil }
        guard apps.count==1,let app=apps.first,app.isFinishedLaunching,
              let path=app.bundleURL?.standardizedFileURL, let date=app.launchDate,
              Endpoint.desktops.contains(where:{$0.path==path.path}),
              let exe=app.executableURL,exe.path==Bundle(url:path)?.executableURL?.path else {
            throw Issue("无法唯一确认正在使用的 Codex 桌面应用，请检查是否正在启动或开了多个版本。")
        }
        return DesktopInstance(path:path,pid:app.processIdentifier,started:date)
    }
    func occupied(except app:DesktopInstance?) -> Bool { Clients.busy(desktop:app) }
    func outsideClient() -> Bool {
        guard let active=Clients.clients() else { return true }
        return active.contains { pid,path in leaving[pid] != path }
    }
    func requestQuit(_ instance:DesktopInstance) throws {
        guard Self.trusted(instance.path),Self.trusted(instance.path,pid:instance.pid),
              try current()==instance,let app=Self.apps.first(where:{$0.processIdentifier==instance.pid}),
              app.launchDate==instance.started,!app.isTerminated else {
            throw Issue("无法确认原桌面应用的身份，未请求退出。请检查安装位置和版本。")
        }
        guard let snapshot=Clients.clients(),snapshot[instance.pid] != nil,
              snapshot.allSatisfy({ Clients.belongs($0.key,path:$0.value,to:instance) }) else {
            throw Issue("还有其他客户端正在使用 Codex，未退出或切换。请结束相关会话后再试。")
        }
        leaving=snapshot
        guard app.terminate() else { throw Issue("桌面应用拒绝退出，未切换。请保存工作后重试。") }
    }
    func openOnce(_ path:URL) async throws {
        guard Self.trusted(path) else { throw Issue("无法确认原应用，请手动检查。") }
        if let existing=try current() {
            guard existing.path.path==path.path else { throw Issue("另一个桌面版本已启动。") }
            return
        }
        let config=NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance=false
        config.activates=true
        let launched=try await NSWorkspace.shared.openApplication(at:path,configuration:config)
        guard launched.bundleIdentifier==Self.bundleID, launched.bundleURL?.path==path.path,
              !launched.isTerminated else { throw Issue("未确认原桌面应用已打开。") }
    }
    func tick() async throws { try await Task.sleep(nanoseconds:250_000_000) }
}

// One transaction owns at most one quit request and one reopen attempt.
@MainActor final class DesktopCycle {
    let control:DesktopControl
    let original:DesktopInstance?
    private var requested=false
    private var finished=false
    private var started=false
    private let limit:Int
    init(_ control:DesktopControl,limit:Int=180) throws {
        self.control=control
        self.limit=limit
        self.original=try control.current()
    }
    var wasOpen:Bool { original != nil }
    private let occupiedError=Issue("还有其他程序在使用 Codex，已停止切换。请先结束相关会话或插件，橘白不会关闭它们。")
    private let changedError=Issue("桌面应用的运行状态已变化，未切换。请核对后重新点击切换。")
    func prepare(_ phase:(String)->Void) async throws {
        guard !started else { throw changedError }
        started=true
        try Task.checkCancellation()
        guard try control.current()==original else { throw changedError }
        guard !control.occupied(except:original) else { throw occupiedError }
        if let app=original {
            phase("正在请求正常退出，如有保存提示请自行处理。若已拒绝退出，请点取消。")
            try Task.checkCancellation()
            try control.requestQuit(app)
            requested=true
            for _ in 0..<limit {
                try Task.checkCancellation()
                guard let running=try control.current() else { break }
                guard running==app else { throw changedError }
                guard !control.outsideClient() else { throw occupiedError }
                try await control.tick()
            }
            guard try control.current()==nil else {
                throw Issue("桌面应用未退出，可能已取消退出或仍有保存提示。未切换，请处理后重试。")
            }
        }
        // Registration can disappear before the process and its helpers finish.
        phase(wasOpen ? "正在确认应用已退出并检查占用…" : "正在确认没有其他程序使用 Codex…")
        var quiet=0
        for _ in 0..<(wasOpen ? 24 : 3) {
            try Task.checkCancellation()
            guard try control.current()==nil else { throw changedError }
            if control.occupied(except:nil) {
                guard wasOpen,!control.outsideClient() else { throw occupiedError }
                quiet=0
            } else {
                quiet+=1
                if quiet==3 { return }
            }
            try await control.tick()
        }
        throw occupiedError
    }
    // A cancelled parent must not cancel the read-only identity check or recovery.
    func finish(expected:String,success:Bool,verify:@escaping @MainActor (String) async -> Bool) async -> String {
        guard requested,!finished,let original else { return "" }
        finished=true
        return await Task { @MainActor in
            do {
                if !success {
                    // Cancellation may race a normal exit already accepted by macOS.
                    for _ in 0..<12 {
                        if try control.current() != original { break }
                        try await control.tick()
                    }
                }
                if let running=try control.current() {
                    if running==original { return "若稍后退出，请自行重新打开。" }
                    return "桌面应用已重新启动，请在头像菜单确认账号。"
                }
                for _ in 0..<12 {
                    if !control.occupied(except:nil) { break }
                    try await control.tick()
                }
                guard !control.occupied(except:nil) else { return "仍有程序占用，未自动打开。请核对登录后手动打开。" }
                guard await verify(expected) else { return "无法确认登录身份，未自动打开。请先核对账号。" }
                guard try control.current()==nil else { return "桌面应用已打开，请在头像菜单确认账号。" }
                guard !control.occupied(except:nil) else { return "其他程序正在使用 Codex，未自动打开。" }
                try await control.openOnce(original.path)
                return success ? "" : "已核对原登录并重新打开桌面应用。"
            } catch { return "未能确认原应用已打开。请手动检查并核对账号。" }
        }.value
    }
}
