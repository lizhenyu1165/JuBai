import SwiftUI

extension Color {
    init(_ rgb: Int) {
        self.init(red:Double(rgb>>16 & 255)/255,green:Double(rgb>>8 & 255)/255,blue:Double(rgb & 255)/255)
    }
}
let ink = Color(0x142f4b), muted = Color(0x60758a), jade = Color(0x007c72), mint = Color(0xdaf4ed)
let paper = Color(0xf5faf9), edgeColor = Color(0xdde9e7)
struct ActionStyle: ButtonStyle {
    var fill = jade
    var text = Color.white
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size:13,weight:.semibold)).padding(.horizontal,14).frame(height:34)
            .foregroundStyle(text).background(fill,in:RoundedRectangle(cornerRadius:9))
            .opacity(enabled ? (c.isPressed ? 0.66 : 1) : 0.45)
    }
}
extension View {
    func card(_ inset: CGFloat = 19) -> some View {
        padding(inset).frame(maxWidth:.infinity,alignment:.leading)
            .background(.white,in:RoundedRectangle(cornerRadius:15))
            .overlay(RoundedRectangle(cornerRadius:15).stroke(edgeColor,lineWidth:1))
    }
    func small() -> some View { font(.system(size:12)).foregroundStyle(muted) }
    func heading() -> some View { font(.system(size:16,weight:.semibold)).foregroundStyle(ink) }
}
struct Mark: View {
    static let image: NSImage? = Bundle.main.url(forResource:"AppIcon",withExtension:"icns").flatMap { NSImage(contentsOf:$0) }
    var body:some View {
        Group {
            if let image = Self.image { Image(nsImage:image).resizable().interpolation(.high).scaledToFit() }
            else { Image(systemName:"bubble.left.and.bubble.right.fill").foregroundStyle(jade) }
        }.frame(width:50,height:50)
    }
}
struct Avatar: View {
    let name: String
    var big = false
    var body: some View {
        Text(String(name.prefix(1))).font(.system(size:big ? 25 : 17,weight:.semibold))
            .frame(width:big ? 52:38,height:big ? 52:38)
            .background(big ? Color(0x9ce9d7) : Color(0xeaf1fa),in:Circle()).foregroundStyle(ink)
    }
}
struct Waves: View {
    var body: some View {
        Canvas { ctx,size in
            for i in 0..<19 {
                let y = CGFloat(i)*5
                var path = Path()
                path.move(to:CGPoint(x:size.width-410,y:size.height+36+y))
                path.addCurve(to:CGPoint(x:size.width+20,y:-32+y),control1:CGPoint(x:size.width-158,y:90-y),control2:CGPoint(x:size.width-180,y:230-y))
                ctx.stroke(path,with:.color(.white.opacity(0.12)),lineWidth:1)
            }
        }.allowsHitTesting(false)
    }
}
struct RootView: View {
    @ObservedObject var m: Model
    var s: Settings { m.settings }
    var body: some View {
        HStack(spacing:0) {
            sidebar
            Rectangle().fill(edgeColor).frame(width:1)
            VStack(alignment:.leading,spacing:18) {
                header
                ScrollView {
                    VStack(alignment:.leading,spacing:18) {
                        switch m.page {
                        case .accounts: accounts
                        case .backup: backups
                        case .settings: preferences
                        }
                    }.padding(1).frame(maxWidth:.infinity,alignment:.leading)
                }.scrollIndicators(.hidden)
                footer
            }.padding(.horizontal,30).padding(.top,27).padding(.bottom,18)
        }
        .frame(minWidth:900,minHeight:625)
        .background(paper).foregroundStyle(ink).tint(jade)
        .preferredColorScheme(.light)
        .sheet(item:$m.editor) { Editor(m:m,profile:$0,preferShared:m.settings.insistShared) }
        .sheet(item:$m.viewer) { Viewer(m:m,snapshot:$0) }
        .onReceive(Timer.publish(every:2,on:.main,in:.common).autoconnect()) { _ in m.refresh() }
        .onChange(of:m.page) { _,v in if v == .backup { m.reloadFiles() } }
    }
    var sidebar: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack(spacing:10) {
                Mark()
                VStack(alignment:.leading,spacing:3) {
                    Text("橘白").font(.system(size:17,weight:.bold))
                    Text("独立环境").font(.system(size:10,weight:.medium)).tracking(1.5).foregroundStyle(muted)
                }
            }.padding(.leading,8).padding(.bottom,31)
            ForEach(Page.allCases,id:\.self) { page in
                let on = page == m.page
                Button { m.page = page } label: {
                    HStack(spacing:11) {
                        Image(systemName:page.icon).frame(width:22)
                        Text(page.rawValue).font(.system(size:14,weight:on ? .semibold:.medium))
                        Spacer()
                        if on { Circle().fill(jade).frame(width:6,height:6) }
                    }.padding(.horizontal,14).frame(height:43).background(on ? mint : .clear,in:RoundedRectangle(cornerRadius:11))
                        .contentShape(Rectangle()).foregroundStyle(on ? jade : muted)
                }.buttonStyle(.plain).disabled(m.busy)
            }
            Spacer()
            if m.demo {
                Button { m.page = .accounts; m.reset(false) } label: { Label("退出演示",systemImage:"rectangle.portrait.and.arrow.right") }
                    .buttonStyle(ActionStyle(fill:mint,text:jade)).disabled(m.busy).padding(.bottom,10)
            }
            Divider()
            VStack(alignment:.leading,spacing:8) {
                Label(m.demo ? "演示模式" : "仅限此 Mac",systemImage:m.demo ? "play.circle.fill" : "lock.shield.fill")
                    .font(.system(size:13,weight:.semibold)).foregroundStyle(jade)
                Text(m.demo ? "模拟数据 · 不连接账号" : "登录由官方 CLI 管理").small()
            }.padding(9)
        }.padding(.horizontal,16).padding(.top,30).padding(.bottom,19).frame(width:202).background(Color.white)
    }
    var header: some View {
        HStack {
            VStack(alignment:.leading,spacing:6) {
                Text(m.page.rawValue).font(.system(size:25,weight:.bold))
                Text(m.page == .accounts ? "切换此工具启动的 Codex CLI，桌面登录保持原样。" : m.page == .backup ? "从官方历史继续会话，或查看本机的加密文字备份。" : "管理本机项目、启动方式与演示环境。").small()
            }
            Spacer()
            HStack(spacing:7) {
                Circle().fill(m.running || m.busy ? Color.orange : m.installed ? jade:.red).frame(width:7,height:7)
                Text(m.busy ? "处理中" : m.running ? "受管终端运行中" : m.installed ? "受管终端空闲" : "未找到 CLI").font(.system(size:12,weight:.medium))
            }.padding(.horizontal,12).padding(.vertical,7).background(.white,in:Capsule()).overlay(Capsule().stroke(edgeColor))
        }
    }
    var accounts: some View {
        Group {
            VStack(alignment:.leading,spacing:19) {
                HStack {
                    Label("当前账号",systemImage:"person.crop.circle").font(.system(size:13,weight:.medium)).foregroundStyle(Color(0xc5e6eb))
                    Spacer()
                    if let p = s.current {
                        Text(m.verified == p.id ? "本次已核对" : "上次选择 · 待核对").font(.system(size:11,weight:.medium)).padding(.vertical,4).padding(.horizontal,9).background(.white.opacity(0.13),in:Capsule())
                    }
                }
                HStack(spacing:14) {
                    if let p = s.current {
                        Avatar(name:p.name,big:true)
                        VStack(alignment:.leading,spacing:5) {
                            HStack { Text(p.name).font(.system(size:22,weight:.bold)).lineLimit(1)
                                if !p.plan.isEmpty { Text(p.plan).font(.system(size:11,weight:.bold)).padding(.horizontal,8).padding(.vertical,2).background(Color(0x9ce9d7),in:Capsule()).foregroundStyle(ink) }
                            }
                            Text(p.hint).font(.system(size:13)).foregroundStyle(Color(0xd4ecee))
                        }
                        Spacer()
                        Button { m.run(.resume,p) } label: { Label("继续会话",systemImage:"clock.arrow.circlepath") }.buttonStyle(ActionStyle(fill:.white.opacity(0.16),text:.white))
                        Button { m.run(.launch,p) } label: { Label("启动 Codex",systemImage:"terminal") }.buttonStyle(ActionStyle(fill:.white,text:ink))
                    } else {
                        VStack(alignment:.leading,spacing:7) {
                            Text("还未选择账号").font(.system(size:21,weight:.bold))
                            Text("分别用浏览器登录，优先共用本机会话目录。").font(.system(size:13)).foregroundStyle(Color(0xd4ecee))
                        }
                        Spacer()
                        Button { m.editor = Profile(name:"") } label: { Label("添加账号",systemImage:"plus") }.buttonStyle(ActionStyle(fill:.white,text:ink))
                    }
                }
            }.padding(23).foregroundStyle(.white).background(Waves()).background(LinearGradient(colors:[Color(0x152f50),Color(0x115c68)],startPoint:.leading,endPoint:.trailing)).clipShape(RoundedRectangle(cornerRadius:17))
            HStack {
                Text("本机账号").heading()
                Text("\(s.profiles.count)").font(.system(size:12,weight:.semibold)).padding(.horizontal,7).padding(.vertical,2).background(edgeColor,in:Capsule())
                Spacer()
                if !s.profiles.isEmpty { Button { m.editor = Profile(name:"") } label: { Label("添加账号",systemImage:"plus") }.buttonStyle(ActionStyle()) }
            }
            if s.profiles.isEmpty {
                HStack(spacing:14) {
                    icon("person.2.badge.plus")
                    VStack(alignment:.leading,spacing:5) { Text("先体验切换流程").fontWeight(.semibold); Text("演示只用模拟账号，不会触碰已有登录。").small() }
                    Spacer()
                    Button("进入演示") { m.reset(true) }.buttonStyle(ActionStyle(fill:mint,text:jade))
                }.card()
            } else {
                VStack(spacing:0) {
                    ForEach(s.profiles) { p in
                        if s.profiles.first?.id != p.id { Divider() }
                        row(p)
                    }
                }.card(0)
            }
            projectBox
        }.disabled(m.busy || m.blocked)
    }
    func row(_ p: Profile) -> some View {
        HStack(spacing:13) {
            Avatar(name:p.name)
            VStack(alignment:.leading,spacing:5) {
                HStack { Text(p.name).font(.system(size:15,weight:.semibold)).lineLimit(1)
                    if !p.plan.isEmpty { Text(p.plan).small() }
                }
                Text((p.space == nil ? "独立目录" : "共用目录") + "  ·  " + (p.note.isEmpty ? (p.linked ? p.hint : "待登录 · 可重新尝试") : p.note)).small().lineLimit(1)
            }
            Spacer()
            if p.id == s.active {
                Label("当前使用",systemImage:"checkmark.circle.fill").font(.system(size:12,weight:.medium)).foregroundStyle(jade)
            } else {
                Button(p.linked ? (p.id == s.previous ? "切回" : "切换") : "登录") { m.run(p.linked ? .select : .login,p) }.buttonStyle(ActionStyle(fill:mint,text:jade))
            }
            Menu {
                Button("修改别名与备注") { m.editor = p }
                Button("核对登录") { m.run(.verify,p) }
                Button("使用浏览器重新登录") { m.run(.login,p) }
            } label: { Image(systemName:"ellipsis").frame(width:24,height:24).foregroundStyle(muted) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("账号选项")
        }.padding(.vertical,14).padding(.horizontal,19)
    }
    func icon(_ name: String) -> some View {
        Image(systemName:name).font(.system(size:18,weight:.medium)).foregroundStyle(jade).frame(width:38,height:38).background(mint,in:RoundedRectangle(cornerRadius:10))
    }
    var projectBox: some View {
        HStack(spacing:13) {
            icon("folder.fill")
            VStack(alignment:.leading,spacing:5) {
                Text("共用项目目录").fontWeight(.semibold)
                Text(s.project.isEmpty ? "启动前请选择双方都可使用的文件夹。" : s.project).small().lineLimit(1).truncationMode(.middle).help(s.project)
            }
            Spacer()
            Button(s.project.isEmpty ? "选择目录" : "更改") { m.choose() }.buttonStyle(ActionStyle(fill:paper,text:ink))
        }.card(16)
    }
    var backups: some View {
        Group {
            if let p = s.current {
                HStack(spacing:15) {
                    icon("clock.arrow.circlepath")
                    VStack(alignment:.leading,spacing:6) {
                        Text("\(p.name) 的历史会话").heading().lineLimit(1)
                        Text("在官方列表中选择有权继续的原会话。").small()
                    }
                    Spacer()
                    Button { m.run(.resume,p) } label: { Label("继续会话",systemImage:"arrow.up.right") }.buttonStyle(ActionStyle())
                }.card()
                HStack {
                    Text("加密备份与交接").heading()
                    Spacer()
                    Button { m.run(.backup,p) } label: { Label("立即备份",systemImage:"archivebox") }.buttonStyle(ActionStyle(fill:mint,text:jade))
                }
                if m.files.isEmpty {
                    VStack(spacing:12) {
                        Image(systemName:"tray").font(.system(size:28)).foregroundStyle(muted)
                        Text("还没有本机备份").fontWeight(.medium)
                    }.padding(24).frame(maxWidth:.infinity).card()
                } else {
                    ForEach(m.files,id:\.self) { u in
                        HStack(spacing:14) {
                            icon("lock.doc")
                            let stamp = Double(u.lastPathComponent.split(separator:"-").first ?? "") ?? 0
                            if u.lastPathComponent.contains("-handoff") { Text("收到的交接").foregroundStyle(jade) }
                            Text(Date(timeIntervalSince1970:stamp).formatted(date:.abbreviated,time:.standard)).fontWeight(.medium)
                            Spacer()
                            Button(u.lastPathComponent.contains("-handoff") ? "查看交接" : "查看与交接") { m.show(u) }.buttonStyle(ActionStyle(fill:paper,text:ink))
                        }.card(15)
                    }
                }
                Text("原会话不可见时，由原账号备份并选择「查看与交接」，只交接获准分享的文字。接收人在新会话中使用。备份仅含当前账号可见的未归档 CLI 会话文字，不能导回历史库。").small().lineSpacing(5).fixedSize(horizontal:false,vertical:true)
            } else {
                Button("前往账号页添加登录") { m.page = .accounts }.buttonStyle(ActionStyle()).card()
            }
        }.disabled(m.busy || m.blocked)
    }
    var preferences: some View {
        Group {
            projectBox
            HStack {
                VStack(alignment:.leading,spacing:6) {
                    Text("切换后启动 Codex").fontWeight(.semibold)
                    Text("预检通过后，在 macOS 终端打开所选项目。").small()
                }
                Spacer()
                Toggle("",isOn:Binding(get:{s.autoLaunch},set:m.auto)).labelsHidden().toggleStyle(.switch)
            }.card()
            HStack {
                VStack(alignment:.leading,spacing:6) {
                    Text("多账号接口不可用时仍共用目录").fontWeight(.semibold)
                    Text("开启后，切换可能需要本人在浏览器重新登录。关闭时，新账号改用独立目录并保留一键切换。已有目录不迁移。").small().fixedSize(horizontal:false,vertical:true)
                }
                Spacer()
                Toggle("",isOn:Binding(get:{s.insistShared},set:m.policy)).labelsHidden().toggleStyle(.switch)
            }.card()
            VStack(alignment:.leading,spacing:12) {
                Label("登录与历史范围",systemImage:"lock.shield.fill").heading()
                Text("优先使用官方多账号接口和同一个本机会话目录。仅能恢复官方允许的历史。CLI 使用本机钥匙串，不接管桌面端或其他终端。").small().lineSpacing(4)
                Text("切换仅由你手动发起。共用项目中的文件对双方可见，请勿在备注中填写密码。").small().lineSpacing(4)
                if !m.demo {
                    Button("在 Finder 中显示数据目录") {
                        do { try m.local.prepare(m.local.root); NSWorkspace.shared.open(m.local.root) }
                        catch { m.report("无法打开本机目录。",error:true) }
                    }.buttonStyle(.link)
                }
            }.card()
            HStack {
                Text("使用模拟账号体验所有页面").fontWeight(.medium)
                Spacer()
                Button(m.demo ? "退出演示" : "进入演示") { m.reset(!m.demo); m.page = .accounts }.buttonStyle(ActionStyle(fill:mint,text:jade))
            }.card()
        }.disabled(m.busy || m.blocked)
    }
    var footer: some View {
        VStack(spacing:10) {
            Divider()
            if m.busy {
                HStack {
                    Text(m.phase).fontWeight(.medium)
                    Spacer()
                    if !m.committing { Button("取消") { m.cancel() }.buttonStyle(.link) }
                }
                ProgressView(value:m.progress).progressViewStyle(.linear)
            } else {
                HStack(spacing:7) {
                    Image(systemName:m.issue ? "exclamationmark.triangle.fill" : "info.circle")
                    Text(m.status.isEmpty ? "切换前会检查登录与运行状态，可在预检时取消。" : m.status).fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    if m.canRetry { Button("重试",action:m.retryNow).buttonStyle(.link) }
                    if !m.status.isEmpty && !m.blocked { Button { m.report("") } label: { Image(systemName:"xmark") }.buttonStyle(.plain) }
                }.font(.system(size:12)).foregroundStyle(m.issue ? Color(0xaa491d) : muted)
            }
        }
    }
}
struct Editor: View {
    @ObservedObject var m: Model
    @State var profile: Profile
    @State var preferShared: Bool
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let fresh = !m.settings.profiles.contains(where:{$0.id == profile.id})
        let name = profile.name.trimmingCharacters(in:.whitespacesAndNewlines)
        let taken = m.settings.profiles.contains(where:{$0.id != profile.id && $0.name.lowercased() == name.lowercased()})
        VStack(alignment:.leading,spacing:14) {
            Text(fresh ? "添加账号" : "修改账号信息").heading()
            Text("账号别名（最多 22 字）").fontWeight(.medium)
            TextField("例如：小禾",text:$profile.name).controlSize(.large)
            Text("备注（选填，最多 80 字）").fontWeight(.medium)
            TextField("用一句话区分账号",text:$profile.note).controlSize(.large)
            if fresh && m.settings.profiles.contains(where: { $0.linked }) {
                Toggle("官方不支持一键切换时仍共用目录",isOn:$preferShared)
                Text(preferShared ? "可能需要在切换时用浏览器重新登录。能否续聊原线程由官方决定。" : "若官方多账号接口不可用，将保留一键切换并使用独立目录，可通过文字交接继续工作。").small().fixedSize(horizontal:false,vertical:true)
            }
            Text(taken ? "别名已存在，请换一个。" : fresh ? "先保存别名，再通过官方浏览器登录。默认优先共用目录，其他使用者可能看见历史。请确认双方同意，且选择了本人账号。" : "仅修改此工具的显示名称与备注。").small().lineSpacing(4).fixedSize(horizontal:false,vertical:true)
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(fresh ? "保存并登录" : "保存") { profile.name = name; m.edit(profile,preferShared:preferShared) }.buttonStyle(ActionStyle()).disabled(name.isEmpty || taken || name.count > 22 || profile.note.count > 80)
            }
        }.padding(26).frame(width:420).preferredColorScheme(.light).foregroundStyle(ink)
    }
}
struct Viewer: View {
    @ObservedObject var m: Model
    let snapshot: Snapshot
    @State var selected: String?
    @State var editing = false
    @State var consent = false
    @State var draft = ""
    @State var target: UUID?
    @State var failure = ""
    @Environment(\.dismiss) var dismiss
    var thread: Transcript? { snapshot.threads.first(where:{$0.id == selected}) ?? snapshot.threads.first }
    var recipients: [Profile] { m.settings.profiles.filter { $0.id != snapshot.owner && $0.linked } }
    var body: some View {
        VStack(spacing:14) {
            HStack {
                Text(editing ? "确认本机交接" : snapshot.sender.map { "来自「\($0)」的工作交接" } ?? "文字备份 · \(snapshot.threads.count) 个会话").heading()
                Spacer()
                Button(editing ? "返回" : "完成") { if editing { editing = false } else { dismiss() } }.keyboardShortcut(.cancelAction)
            }
            if editing {
                Picker("接收账号",selection:$target) {
                    ForEach(recipients) { p in Text(p.name).tag(Optional(p.id)) }
                }
                Text("请删去密码、私密资料及无权分享的内容。接收人会看到下方全部文字。").small()
                TextEditor(text:$draft).font(.body).padding(8).background(.white).overlay(RoundedRectangle(cornerRadius:8).stroke(edgeColor))
                Toggle("我有权分享上面的文字，并同意在这台 Mac 上交给所选账号。",isOn:$consent)
                HStack {
                    Text(failure).foregroundStyle(Color.red).font(.caption)
                    Spacer()
                    Button("确认交接") {
                        guard let target else { return }
                        do { try m.deliver(snapshot,to:target,text:draft) }
                        catch { failure = (error as? Issue)?.message ?? "写入失败，请检查钥匙串。" }
                    }.buttonStyle(ActionStyle()).disabled(!consent || target == nil || draft.isEmpty)
                }
            } else {
                HSplitView {
                    List(snapshot.threads,selection:$selected) { t in Text(t.title).lineLimit(2).tag(t.id) }.frame(minWidth:170,idealWidth:215)
                    ScrollView {
                        Text(verbatim:thread?.messages.joined(separator:"\n\n") ?? "").textSelection(.enabled).lineSpacing(4).frame(maxWidth:.infinity,alignment:.leading).padding()
                    }.frame(minWidth:400)
                }
                HStack {
                    if snapshot.sender != nil {
                        Text("这是交接副本。选中并复制需要的内容，打开新会话后自行粘贴。").small()
                        Spacer()
                        Button("打开新会话") { dismiss(); if let p = m.settings.current { m.run(.launch,p) } }.buttonStyle(ActionStyle())
                    } else {
                        Text(recipients.isEmpty ? "请先添加接收账号。" : "仅交接此条对话的选定文字，接收人将开启新会话。").small()
                        Spacer()
                        Button("准备交接") {
                            draft = thread?.messages.joined(separator:"\n\n") ?? ""
                            target = recipients.first?.id; consent = false; failure = ""; editing = true
                        }.buttonStyle(ActionStyle()).disabled(recipients.isEmpty)
                    }
                }
            }
        }.padding(22).frame(width:760,height:525).preferredColorScheme(.light)
    }
}
