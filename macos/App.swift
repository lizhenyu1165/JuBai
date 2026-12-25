import SwiftUI
import AppKit

@main @MainActor struct Launcher {
    static func main() {
        umask(0o077)
        signal(SIGPIPE,SIG_IGN)
        if CommandLine.arguments.dropFirst().first == "--verify-default" {
            Task { @MainActor in
                let board = Dashboard()
                await board.reload()
                let detected = board.item != nil
                print("recognized=\(detected) defaultPathsMatch=\(board.pair?.sameRoot == true) cliAgreement=\(board.pair?.ready == true) planAvailable=\(!(board.item?.plan ?? "").isEmpty) desktopWindowVerified=false")
                exit(detected ? 0:2)
            }
            RunLoop.main.run()
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}
@MainActor final class AppDelegate: NSObject,NSApplicationDelegate,NSWindowDelegate {
    var window: NSWindow!
    var model: Model!
    var dash: Dashboard!
    var preview = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        preview = args.count == 3 && args[1] == "--snapshots"
        model = Model(demo:true)
        dash = Dashboard(mock:preview || args.contains("--demo"))
        if args.contains("--demo") { dash.legacy = true }
        let menu = NSMenu()
        let main = menu.addItem(withTitle:"橘白",action:nil,keyEquivalent:"")
        let appMenu = NSMenu(title:"橘白")
        let about = appMenu.addItem(withTitle:"关于橘白",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        about.target = NSApp
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"隐藏 橘白",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        appMenu.addItem(withTitle:"退出 橘白",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        main.submenu = appMenu
        let edit = menu.addItem(withTitle:"编辑",action:nil,keyEquivalent:"")
        let actions = NSMenu(title:"编辑")
        for (label,selector,key) in [("撤销","undo:","z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            actions.addItem(withTitle:label,action:NSSelectorFromString(selector),keyEquivalent:key)
        }
        edit.submenu = actions
        let windows = menu.addItem(withTitle:"窗口",action:nil,keyEquivalent:"")
        let wm = NSMenu(title:"窗口")
        wm.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        wm.addItem(withTitle:"关闭",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        windows.submenu = wm
        NSApp.mainMenu = menu
        if let icon = Mark.image { NSApp.applicationIconImage = icon }
        NSApp.appearance = NSAppearance(named:.aqua)
        let size = NSSize(width:808,height:584)
        let host = NSHostingView(rootView: HomeView(d:dash,legacy:model))
        window = NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.delegate = self
        window.title = "橘白"
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.contentMinSize = NSSize(width:640,height:500)
        window.setContentSize(size)
        window.center()
        if preview {
            guard Bundle.main.object(forInfoDictionaryKey:"CFBundleDisplayName") as? String == "橘白",
                  Bundle.main.object(forInfoDictionaryKey:"CFBundleName") as? String == "橘白",
                  window.title == "橘白", main.title == "橘白", appMenu.item(at:0)?.title == "关于橘白",
                  about.target === NSApp, Mark.image != nil else { exit(3) }
            // Render only our own NSView. No screen or other windows are read.
            Task {
                do {
                    for (index,page) in Page.allCases.enumerated() {
                        dash.page = page

                        try await capture(host,args[2],"\(index+1)-\(page.rawValue)")
                    }
                    dash.page = .accounts
                    dash.busy = true; dash.phase = "正在校验会话备份  76%"; dash.progress = 0.72
                    try await capture(host,args[2],"4-切换预检")
                    dash.busy = false
                    if let pair = dash.pair {
                        var different = pair.bundled
                        different.current?.id = digest("other")
                        dash.pair = Pair(primary:pair.primary,bundled:different,sameRoot:true)
                    }
                    try await capture(host,args[2],"5-身份不一致")
                    dash.simulated()
                    dash.options = Options()
                    if let pair = dash.pair {
                        var first = pair.primary
                        first.current?.plan = ""
                        first.reference = true
                        dash.pair = Pair(primary:first,bundled:first,sameRoot:true)
                    }
                    try await capture(host,args[2],"6-首次识别")
                    dash.desktopState = .closed
                    dash.terminalRunning = true
                    let longMail = "m•••@research-laboratory.long-domain-name.department.example.com"
                    if var first = dash.pair?.primary {
                        first.current?.mask = longMail
                        first.current?.detailEmail = "this-is-a-very-long-personal-name-for-testing@research-laboratory.long-domain-name.department.example.com"
                        dash.pair = Pair(primary:first,bundled:first,sameRoot:true)
                    }
                    window.setContentSize(NSSize(width:640,height:500))
                    try await capture(host,args[2],"7-小窗口长邮箱")
                    dash.expanded = dash.item?.id
                    try await capture(host,args[2],"8-展开账号详情")
                    dash.expanded = nil; dash.terminalRunning = false
                    dash.pair = Pair(primary:Inspection(),bundled:Inspection(),sameRoot:true)
                    dash.desktopState = .open
                    try await capture(host,args[2],"9-仅桌面版运行")
                    dash.simulated()
                    dash.say(dash.switchedMessage)
                    try await capture(host,args[2],"10-切换完成")
                    dash.say("")
                    dash.options.labels[0].avatar = "🍊"
                    dash.expanded = dash.detected?.id
                    window.setContentSize(size)
                    try await capture(host,args[2],"11-账号资料")
                    dash.simulated()
                    dash.say("")
                    dash.busy = true; dash.phase = "正在请求正常退出，如有保存提示请自行处理。若已拒绝退出，请点取消。"; dash.progress = 0.04
                    try await capture(host,args[2],"12-正常退出")
                    dash.busy = false; dash.desktopState = .closed
                    dash.say("本机账号已切换。下次打开 Codex 时，请在头像菜单确认账号。")
                    try await capture(host,args[2],"13-保持关闭")
                    exit(0)
                } catch { print("渲染失败",error); exit(1) }
            }
        } else {
            dash.refresh()
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps:true)
        }
    }
    func capture(_ view: NSView,_ path: String,_ name:String) async throws {
        try await Task.sleep(nanoseconds:400_000_000)
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { throw Issue("无法创建位图。") }
        view.cacheDisplay(in:view.bounds,to:rep)
        guard let data = rep.representation(using:.png,properties:[:]) else { throw Issue("编码失败。") }
        try data.write(to:URL(fileURLWithPath:path).appendingPathComponent(name + ".png"),options:.withoutOverwriting)
    }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        if dash.busy || model.busy { dash.cancel(); model.cancel(); return false }
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidResignActive(_ notification:Notification) {
        if !preview { dash?.expanded = nil }
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        guard !preview,let dash else { return }
        dash.refresh(clear:false)
    }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        if dash?.busy == true || model?.busy == true {
            dash?.cancel(); model?.cancel()
            window.makeKeyAndOrderFront(nil)
            return .terminateCancel
        }
        return .terminateNow
    }
    func applicationWillTerminate(_ notification: Notification) { dash?.cancel(); model?.cancel() }
}
