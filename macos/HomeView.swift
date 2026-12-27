import SwiftUI

struct AccountFace:View {
    let label:SavedLabel
    var size:CGFloat = 40
    var body:some View {
        let colors = [[0x0a9a91,0x075870],[0xe59a57,0xad5034],[0x339bea,0x19548e],[0xeea24e,0xbd5725],[0x0ba899,0x166874]]
        let scheme = colors[(Int(label.id.prefix(6),radix:16) ?? 0) % colors.count]
        ZStack {
            Circle().fill(LinearGradient(colors:scheme.map{ Color($0) },startPoint:.topLeading,endPoint:.bottomTrailing))
            Circle().stroke(.white.opacity(0.4),lineWidth:1)
            Text(label.avatar ?? String(label.name.prefix(1)).uppercased()).font(.system(size:size*0.45,weight:.semibold,design:.rounded)).foregroundStyle(.white)
        }.frame(width:size,height:size)
    }
}
struct HomeView: View {
    @ObservedObject var d:Dashboard
    @ObservedObject var legacy:Model
    @State private var diagnostics = false
    var disabled:Bool { d.busy || d.scanning }
    var body: some View {
        Group {
            if d.legacy {
                VStack(spacing:0) {
                    HStack {
                        Label("1.0 受管环境 · 与默认登录分开",systemImage:"archivebox").foregroundStyle(muted)
                        Spacer()
                        Button("返回首页") { d.legacy = false; d.refresh() }.disabled(legacy.busy)
                    }.padding(12)
                    ScrollView([.horizontal,.vertical]) { RootView(m:legacy).frame(width:930,height:625) }
                }
            } else {
                GeometryReader { geo in
                  let compact = geo.size.width < 740 || geo.size.height < 540
                    VStack(alignment:.leading,spacing:compact ? 12:17) {
                        header
                        ScrollViewReader { reader in
                          ScrollView {
                            VStack(alignment:.leading,spacing:compact ? 12:16) {
                                switch d.page {
                                case .accounts: accounts(compact:compact)
                                case .backup: backups
                                case .settings: settings
                                }
                            }.padding(1).frame(maxWidth:.infinity,alignment:.leading)
                          }.onChange(of:d.expanded) { _,key in
                              guard let key, key != d.detected?.id else { return }
                              DispatchQueue.main.async { reader.scrollTo(key,anchor:.center) }
                          }
                        }
                        .disabled(disabled)
                        status
                    }.padding(.horizontal,compact ? 19:30).padding(.top,compact ? 12:17).padding(.bottom,compact ? 11:18)
                    .frame(maxWidth:880).frame(maxWidth:.infinity)
                }
            }
        }.frame(minWidth:640,minHeight:500).foregroundStyle(ink).background(paper).tint(jade).preferredColorScheme(.light)
        .sheet(item:$d.editor) { NameEditor(d:d,record:$0) }
        .alert(question,isPresented:Binding(get:{ d.pending != nil },set:{ if !$0 { DispatchQueue.main.async { d.pending = nil } } })) {
            Button("取消",role:.cancel) { d.pending = nil }
            Button("确认继续") { d.confirm() }
        } message:{ Text(detail) }
        .onReceive(Timer.publish(every:2,on:.main,in:.common).autoconnect()) { _ in d.poll() }
    }
    var question:String {
        switch d.pending {
        case .save: return "保存本人的登录副本？"
        case .forget: return "移除所选登录副本？"
        case .add: return "在浏览器添加个人账号？"
        case .swap(let id,_): return "切换到「" + (d.choices.first{$0.id == id}?.name ?? "所选账号") + "」？"
        default: return "确认操作"
        }
    }
    var detail:String {
        switch d.pending {
        case .save: return "请确认这是本人有权使用的个人账号。保存到本机钥匙串后，切出该账号时会更新这份副本。工具不会读取官方钥匙串。"
        case .forget: return "仅移除本工具在钥匙串中保存的副本。不会退出账号，也不会删除项目或历史。"
        case .add: return d.isNative ? "通过官方多账号接口添加。请在浏览器选择另一个本人可用的账号。" : "请由另一位使用者本人在官方浏览器登录。完成后仅将个人登录副本保存在本机钥匙串。"
        case .swap: return "请确认双方有权共用本机历史。桌面应用开着时，橘白会请求正常退出，备份会话并切换后再打开。原本没开则保持关闭。请自行处理保存提示。已保存的登录副本会随切换更新，只有共用本机登录的应用会跟随。继续旧对话可能向目标工作区发送历史。后续切换不再重复提示。"
        default:return ""
        }
    }
    func icon(_ symbol:String) -> some View {
        Image(systemName:symbol).font(.system(size:17)).foregroundStyle(jade).frame(width:38,height:38).background(mint,in:RoundedRectangle(cornerRadius:11))
    }
    func navigate(_ page:Page) {
        d.expanded = nil; d.page = page; d.say("")
    }
    var header:some View {
        HStack(spacing:12) {
            if d.page == .accounts {
                Mark().scaleEffect(0.9)
                Text("橘白").font(.system(size:23,weight:.bold)).tracking(1)
            } else {
                Button { navigate(d.page == .backup ? .settings:.accounts) } label: {
                    Image(systemName:"chevron.left").fontWeight(.semibold).frame(width:30,height:30)
                }.buttonStyle(.plain).help("返回").accessibilityLabel("返回")
                Text(d.page == .settings ? "设置":"会话备份").font(.system(size:21,weight:.bold))
            }
            if d.mock { Text("模拟预览").small() }
            Spacer()
            Button { d.refresh() } label:{
                if d.scanning { ProgressView().controlSize(.small).frame(width:32,height:32) }
                else { Image(systemName:"arrow.clockwise").font(.system(size:15,weight:.medium)).foregroundStyle(muted).frame(width:32,height:32).contentShape(Rectangle()) }
            }.buttonStyle(.plain).disabled(disabled).help("刷新登录信息").accessibilityLabel("刷新")
            if d.page == .accounts {
                Button { navigate(.settings) } label: { Label("设置",systemImage:"gearshape") }
                    .buttonStyle(ActionStyle(fill:.white,text:ink)).overlay(RoundedRectangle(cornerRadius:9).stroke(edgeColor))
            }
        }.frame(height:46).disabled(d.busy)
    }
    func detailButton(_ a:SavedLabel)->some View {
        Button { d.expanded = d.expanded == a.id ? nil : a.id } label: {
            HStack(spacing:5) {
                Text(d.expanded == a.id ? "收起" : "详情")
                Image(systemName:d.expanded == a.id ? "chevron.up":"chevron.down").font(.caption)
            }.font(.system(size:13,weight:.medium)).frame(minHeight:26)
        }.buttonStyle(.plain).fixedSize()
    }
    func planBadge(_ name:String) -> some View {
        Text(verbatim:name.count > 16 ? String(name.prefix(15)) + "…" : name).font(.system(size:11,weight:.bold)).lineLimit(1).padding(.horizontal,9).padding(.vertical,3)
            .background(Color(0xc9f6ea),in:Capsule()).foregroundStyle(Color(0x075d57)).help(name).layoutPriority(1)
    }
    func currentCard(_ compact:Bool)->some View {
        let a = d.detected
        let waiting = d.scanning || d.initial
        return VStack(alignment:.leading,spacing:compact ? 12:16) {
            HStack(spacing:8) {
                Text("当前账号").font(.system(size:14,weight:.semibold))
                Spacer()
                if let a { detailButton(a) }
            }.foregroundStyle(Color(0xd1f6ec))
            HStack(spacing:compact ? 14:18) {
                if let a {
                    AccountFace(label:a,size:compact ? 52:62).overlay(Circle().stroke(.white.opacity(0.68),lineWidth:2))
                } else {
                    Image(systemName:waiting ? "person.crop.circle":"person.crop.circle.badge.questionmark")
                        .font(.system(size:39)).foregroundStyle(Color(0xc3eae6)).frame(width:56,height:56)
                }
                VStack(alignment:.leading,spacing:6) {
                    HStack(spacing:9) {
                        Text(verbatim:a?.displayName ?? (waiting ? "正在检查登录…" : "尚未确认账号"))
                            .font(.system(size:compact ? 21:25,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                        if !d.visiblePlan.isEmpty { planBadge(d.visiblePlan) }
                    }
                    if let a {
                        Text(verbatim:a.mask).font(.system(size:14)).foregroundStyle(Color(0xdaf5f1)).lineLimit(1).truncationMode(.middle)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    .onTapGesture { if let a { d.expanded = d.expanded == a.id ? nil:a.id } }
                Button { d.desktop() } label:{
                    HStack(spacing:8) { Text("打开 Codex"); Image(systemName:"arrow.up.right").fontWeight(.semibold) }
                        .frame(minHeight:36)
                }.buttonStyle(ActionStyle(fill:.white,text:Color(0x095c58))).fixedSize().disabled(d.desktopState == .unavailable)
            }
            if a != nil {
                Label("显示本机登录，请在 Codex 头像菜单确认桌面账号。",systemImage:"info.circle")
                    .font(.system(size:12)).foregroundStyle(Color(0xd2eee9)).fixedSize(horizontal:false,vertical:true)
            }
        }
        .foregroundStyle(.white).padding(.horizontal,compact ? 20:25).padding(.vertical,compact ? 15:19)
        .frame(maxWidth:.infinity,alignment:.leading)
        .background(alignment:.bottomTrailing) { Waves().frame(height:112).opacity(0.46) }
        .background(LinearGradient(colors:[Color(0x133e50),Color(0x096363),Color(0x098070)],startPoint:.topLeading,endPoint:.bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius:19))
    }
    @ViewBuilder func accounts(compact:Bool)->some View {
        currentCard(compact)
        if let a = d.detected,d.expanded == a.id { accountDetail(a,true).card(16).id(a.id) }
        if !d.notice.isEmpty {
            HStack(spacing:10) {
                Image(systemName:"exclamationmark.triangle.fill")
                Text(d.notice).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:2)
                Button("查看设置") { diagnostics = true; navigate(.settings) }.buttonStyle(.link).fixedSize()
            }.foregroundStyle(Color(0x974718)).padding(13).background(Color(0xfff1de),in:RoundedRectangle(cornerRadius:12))
        }
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:10) {
                Text("其他账号").font(.system(size:17,weight:.semibold))
                Spacer()
                Button { d.present(.add) } label:{ Label("添加账号",systemImage:"plus") }.buttonStyle(ActionStyle()).disabled(!d.canChange || d.detected == nil)
            }
            if d.needsSave {
                HStack(spacing:10) {
                    Image(systemName:"key.fill").foregroundStyle(jade)
                    Text("首次切换前，请先保存当前登录，方便以后切回。").font(.system(size:13)).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:4)
                    Button("保存当前登录") { d.present(.save) }.buttonStyle(ActionStyle(fill:.white,text:jade)).fixedSize()
                }.padding(12).background(mint,in:RoundedRectangle(cornerRadius:12))
            }
            VStack(spacing:0) {
                ForEach(d.choices) { a in
                    if a.id != d.choices.first?.id { Divider().padding(.horizontal,18) }
                    row(a).id(a.id)
                }
                if d.choices.isEmpty {
                    HStack(spacing:14) {
                        icon("person.2")
                        Text("还没有其他账号").fontWeight(.medium).foregroundStyle(muted)
                        Spacer()
                    }.padding(18)
                }
            }.card(0)
        }.padding(.top,compact ? 1:5)
    }
    var mode:String {
        if let value = d.pair?.primary.diagnostic,!value.isEmpty { return value }
        if d.isNative { return "已启用官方多账号切换。" }
        if d.fileOK { return "文件缓存 · 仅限本人个人账号，对共用此缓存的客户端生效。" }
        return "桌面窗口身份未独立验证。"
    }
    func displayTime(_ date:Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier:"zh_CN")
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        return fmt.string(from:date)
    }
    func datum(_ label:String,_ text:String) -> some View {
        HStack(alignment:.top,spacing:12) {
            Text(label).small().frame(width:78,alignment:.leading)
            Text(verbatim:text).font(.system(size:13)).fixedSize(horizontal:false,vertical:true).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    func row(_ a:SavedLabel) -> some View {
        let plan = SavedLabel.visiblePlan(a.plan)
        return VStack(alignment:.leading,spacing:0) {
            HStack(spacing:17) {
                Button { d.expanded = d.expanded == a.id ? nil : a.id } label: {
                    HStack(spacing:13) {
                        AccountFace(label:a,size:44)
                        VStack(alignment:.leading,spacing:5) {
                            HStack(spacing:8) {
                                Text(verbatim:a.name).font(.system(size:16,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                                if !plan.isEmpty { planBadge(plan).help("上次记录的套餐") }
                            }
                            Text(verbatim:a.title.isEmpty ? (d.isNative ? "由官方管理":"已保存在本机") : a.mask).small().lineLimit(1).truncationMode(.middle)
                        }
                        Spacer(minLength:2)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).help("展开账号详情")
                detailButton(a).foregroundStyle(muted)
                Button("切换") { d.beginSwitch(a.id) }.buttonStyle(ActionStyle(fill:mint,text:jade)).disabled(!d.canSwitch)
            }.padding(.horizontal,18).padding(.vertical,16)
            if d.expanded == a.id {
                accountDetail(a,false).padding(14).background(paper,in:RoundedRectangle(cornerRadius:11)).padding(.horizontal,16).padding(.bottom,14)
            }
        }
    }
    func accountDetail(_ a:SavedLabel,_ active:Bool) -> some View {
        let item = d.identity(a.id)
        let plan = SavedLabel.visiblePlan(active ? (item?.plan ?? ""):a.plan)
        return VStack(alignment:.leading,spacing:10) {
            datum("账号邮箱",item?.detailEmail ?? (a.mask + "（仅有部分邮箱）"))
            datum("账号备注",a.title.isEmpty ? "尚未设置" : a.title)
            if !plan.isEmpty { datum(active ? "当前套餐":"上次记录套餐",plan) }
            datum("登录记录",d.isNative ? "由官方管理" : a.saved ? "已保存在本机钥匙串":"未保存")
            if a.saved { datum("上次保存",a.savedAt.map(displayTime) ?? "原记录未包含时间") }
            HStack(spacing:14) {
                Button("编辑备注和头像") { d.editor = a }.buttonStyle(.link)
                if a.saved { Button("移除登录副本") { d.present(.forget(a.id)) }.buttonStyle(.link).foregroundStyle(Color(0x9b4c37)) }
            }
        }
    }
    @ViewBuilder var backups:some View {
        HStack {
            Text("压缩增量备份").heading();Spacer()
            Button("在 Finder 中显示") { NSWorkspace.shared.open(d.engine.history.directory) }.buttonStyle(.link).disabled(d.backups.isEmpty)
            Button("立即备份") { d.execute(.backup) }.buttonStyle(ActionStyle())
        }
        if d.backups.isEmpty { Text("尚无备份。切换前会自动创建并验证备份。").small().card() }
        ForEach(d.backups,id:\.self) { url in
            HStack(spacing:13) {
                icon("lock.doc")
                let date = Double(url.lastPathComponent.split(separator:"-").dropFirst().first ?? "") ?? 0
                Text(Date(timeIntervalSince1970:date).formatted(date:.abbreviated,time:.standard))
                Spacer()
                if url.pathExtension == "cs3" { Text("增量 · 已加密").small() }
                else if !d.mock,let size = try? FileTag(url).size { Text(ByteCountFormatter.string(fromByteCount:size,countStyle:.file)).small() }
                Button("校验") { d.execute(.check(url)) }.buttonStyle(ActionStyle(fill:mint,text:jade))
            }.card(14)
        }
        Text("保留最近三次变化，旧版备份另存。请完整保留备份目录和钥匙串。点「校验」可检查全部共享分块。").small().lineSpacing(4).fixedSize(horizontal:false,vertical:true)
    }
    func option(_ text:String,_ key:WritableKeyPath<Options,Bool>) -> some View {
        HStack {
            Text(text).fontWeight(.medium); Spacer()
            Toggle(text,isOn:Binding(get:{ d.options[keyPath:key] },set:{ d.update(key,$0) })).labelsHidden().toggleStyle(.switch)
        }
    }
    @ViewBuilder var settings:some View {
        VStack(spacing:14) {
            HStack(spacing:12) {
                icon("bubble.left.and.bubble.right")
                VStack(alignment:.leading,spacing:4) {
                    Text("历史对话").fontWeight(.semibold)
                    Text("打开官方会话列表，选择原来的对话。").small()
                }
                Spacer()
                Button("继续对话") { d.launch(true) }.buttonStyle(ActionStyle())
            }
            Divider()
            HStack(spacing:12) {
                icon("lock.doc")
                VStack(alignment:.leading,spacing:4) {
                    Text("会话备份").fontWeight(.semibold)
                    Text(d.latestBackup.map { "最近备份  " + displayTime($0) } ?? "切换前自动备份").small()
                }
                Spacer()
                Button("管理备份") { navigate(.backup) }.buttonStyle(ActionStyle(fill:mint,text:jade))
            }
        }.card(16)
        VStack(spacing:16) {
            HStack(spacing:12) {
                icon("macwindow")
                VStack(alignment:.leading,spacing:5) {
                    Text("切换后保持原来的打开状态").fontWeight(.semibold)
                    Text("Codex 开着时会先正常退出，切换后重开。原本没开就保持关闭。").small().fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
            }
            Divider()
            option("开始切换前留出 3 秒取消时间",\.grace)
        }.card()
        DisclosureGroup(isExpanded:$diagnostics) {
          VStack(alignment:.leading,spacing:11) {
            Text("桌面版 · " + d.desktopState.status + "     命令行 · " + d.terminalStatus).small()
            Text(d.pair?.status ?? "正在检查").fontWeight(.medium).fixedSize(horizontal:false,vertical:true)
            Text("橘白 2.4.0 · 桌面版状态来自 macOS，窗口账号请在头像处确认。").small().fixedSize(horizontal:false,vertical:true)
            if let pair = d.pair, pair.conflict {
                let first = pair.primary.current?.mask ?? "未确认"
                let second = pair.bundled.current?.mask ?? "未确认"
                Text("终端  \(first)    /    随附 CLI  \(second)").small()
            }
            Text("终端目录  ·  " + (d.mock ? "~/.codex" : d.engine.main.home.path)).small().fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
            Text("桌面随附 CLI 默认目录  ·  " + (d.mock ? "~/.codex" : d.engine.bundled.home.path)).small().fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
            Text("终端程序  ·  " + d.engine.main.exe.path).small().fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
            Text("命令行运行状态仅统计连接终端的 Codex 进程，不含后台服务。").small().fixedSize(horizontal:false,vertical:true)
            Text(mode + (d.pair?.primary.reference == true ? "  通过只读引用核对。" : "")).small()
            Text("仅检查本应用继承的环境与默认路径。若终端启动脚本另设目录，或桌面独立保存登录，请在相应客户端手动核对。").small().lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            Button("打开终端") { d.launch(false) }.buttonStyle(.link)
          }.padding(.top,10).frame(maxWidth:.infinity,alignment:.leading)
        } label: { Label("本机登录诊断",systemImage:"stethoscope").fontWeight(.medium) }.card(16)
        HStack(spacing:12) {
            icon("archivebox")
            VStack(alignment:.leading,spacing:5) {
                Text("以前的独立登录环境").fontWeight(.medium)
                Text("保留原有别名、项目、文字备份与演示模式。").small()
            }
            Spacer()
            Button("查看独立环境") { legacy.reset(false); d.legacy = true }.buttonStyle(ActionStyle(fill:mint,text:jade))
        }.card()
    }
    @ViewBuilder var status:some View {
      if d.busy || !d.status.isEmpty {
        VStack(spacing:9) {
            Divider()
            if d.busy {
                HStack {
                    Text(d.phase).fontWeight(.medium).fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    if !d.committing { Button("取消") { d.cancel() }.keyboardShortcut(.cancelAction).buttonStyle(.link) }
                }
                ProgressView(value:d.progress).tint(jade)
            } else {
                HStack {
                    Image(systemName:d.issue ? "exclamationmark.triangle.fill" : "info.circle")
                    Text(d.status).fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    if !d.status.isEmpty { Button { d.say("") } label:{Image(systemName:"xmark")}.buttonStyle(.plain) }
                }.font(.system(size:12)).foregroundStyle(d.issue ? Color(0xaa491d):muted)
            }
        }
      }
    }
}
struct NameEditor:View {
    @ObservedObject var d:Dashboard
    @State var record:SavedLabel
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            Text("备注和头像").heading()
            HStack(spacing:12) {
                AccountFace(label:record,size:48)
                Button("首字") { record.avatar = nil }.buttonStyle(.link).fixedSize()
                ForEach(["🐱","🐰","🍊","🌿","🐻","🌻"],id:\.self) { choice in
                    Button { record.avatar = choice } label: {
                        Text(choice).font(.system(size:21)).padding(4).background(record.avatar == choice ? mint:Color.clear,in:Circle())
                    }.buttonStyle(.plain).accessibilityLabel("选择头像" + choice)
                }
            }
            Text(record.mask).small().lineLimit(1).truncationMode(.middle).help(record.mask)
            TextField("最多 24 个字，留空恢复默认",text:$record.title).controlSize(.large)
            HStack { Spacer(); Button("取消"){d.editor = nil}.keyboardShortcut(.cancelAction)
                Button("保存"){record.title = record.title.trimmingCharacters(in:.whitespacesAndNewlines);d.rename(record)}.buttonStyle(ActionStyle()).disabled(record.title.count > 24 || record.title.rangeOfCharacter(from:.controlCharacters) != nil)
            }
        }.padding(24).frame(width:418).preferredColorScheme(.light)
    }
}
