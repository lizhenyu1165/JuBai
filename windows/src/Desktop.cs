using System;
using System.IO;
using System.Text;
using System.Linq;
using System.Threading;
using System.Diagnostics;
using System.Management;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

namespace LocalSwitch {
[StructLayout(LayoutKind.Sequential,Pack=4)]
public struct DesktopId {
    public int Pid;
    public long Started;
    public bool Open {get{return Pid!=0;}}
    public bool Same(DesktopId b){return Pid==b.Pid&&Started==b.Started;}
    public static DesktopId From(Process p){
        return new DesktopId{Pid=p.Id,Started=p.StartTime.ToUniversalTime().ToFileTimeUtc()};
    }
}

// Register a single process identity, never a file, a service, or a process name.
internal static class WindowsQuit {
    [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode,Pack=4)]
    struct Info {
        public DesktopId Process;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=256)] public string App;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=64)] public string Service;
        public uint Kind,Status,Session;
        public int Restartable;
    }
    const string Library="rstrtmgr.dll";
    [DllImport(Library,CharSet=CharSet.Unicode,ExactSpelling=true)]
    static extern int RmStartSession(out uint session,uint flags,StringBuilder key);
    [DllImport(Library)] static extern int RmEndSession(uint session);
    [DllImport(Library)] static extern int RmRegisterResources(uint session,uint nFiles,IntPtr files,uint nApps,[In] DesktopId[] apps,uint nServices,IntPtr services);
    [DllImport(Library)] static extern int RmGetList(uint session,out uint needed,ref uint count,[In,Out] Info[] info,out uint reboot);
    [DllImport(Library)] static extern int RmShutdown(uint session,uint flags,IntPtr progress);
    [DllImport(Library)] static extern int RmCancelCurrentTask(uint session);
    static void Check(int rc){
        if(rc!=0)throw new Notice("Windows 未能请求正常退出（"+rc+"）。请从托盘退出 ChatGPT 后重试。");
    }
    internal static void Request(DesktopId target,CancellationToken token,bool inspectOnly){
        if(!target.Open)throw new Notice("未识别到可退出的应用。");
        token.ThrowIfCancellationRequested();
        uint session;
        Check(RmStartSession(out session,0,new StringBuilder(33)));
        try{
            Check(RmRegisterResources(session,0,IntPtr.Zero,1,new[]{target},0,IntPtr.Zero));
            uint need,count=1,reboot;
            var info=new Info[1];
            Check(RmGetList(session,out need,ref count,info,out reboot));
            if(count!=1||reboot!=0||!info[0].Process.Same(target)||!String.IsNullOrEmpty(info[0].Service)
                ||info[0].Session!=(uint)Process.GetCurrentProcess().SessionId)
                throw new Notice("无法单独退出 Codex。请从托盘手动退出后重试。");
            if(inspectOnly)Console.WriteLine("Window kind="+info[0].Kind);
            if(info[0].Kind!=1 && info[0].Kind!=2)
                throw new Notice("Codex 当前没有可正常退出的窗口。请先从托盘打开它再试。");
            if(inspectOnly)return;
            using(token.Register(()=>RmCancelCurrentTask(session))){
                token.ThrowIfCancellationRequested();
                // No RmForceShutdown. A veto or timeout must stop the switch.
                int result=RmShutdown(session,0,IntPtr.Zero);
                token.ThrowIfCancellationRequested();
                if(result!=0)throw new Notice("应用未同意退出或仍在工作。未切换账号，请保存工作后再试。");
            }
        }finally{RmEndSession(session);}
    }
}
public interface IDesktop {
    DesktopId Snapshot();
    void Quit(DesktopId id,CancellationToken cancel);
    bool Running();
    bool Opened();
    bool IsAccount(string key);
    void Launch();
}
public sealed class WindowsDesktop:IDesktop {
    readonly Engine engine;
    public WindowsDesktop(Engine value){engine=value;}
    public DesktopId Snapshot(){
        try{return Read();}
        catch(Notice){throw;}
        catch{throw new Notice("无法确认 Codex 的运行状态，暂未切换。请刷新后重试。");}
    }
    DesktopId Read(){
        var appPath=Path.Combine(Directory.GetParent(Path.GetDirectoryName(engine.ResolveCli())).FullName,"ChatGPT.exe");
        if(!File.Exists(appPath))throw new Notice("未找到当前版本的桌面应用，请检查安装。");
        var clients=new Dictionary<int,int>();
        var cmd=new Dictionary<int,int>();
        var ids=new Dictionary<int,DesktopId>();
        int session,me;
        using(var p=Process.GetCurrentProcess()){session=p.SessionId;me=p.Id;}
        using(var query=new ManagementObjectSearcher("SELECT Name,ProcessId,ParentProcessId FROM Win32_Process WHERE SessionId="+session+" AND (Name='ChatGPT.exe' OR Name='codex.exe')"))
        using(var result=query.Get()){
            foreach(ManagementObject item in result)using(item){
                int pid=Convert.ToInt32(item["ProcessId"]),parent=Convert.ToInt32(item["ParentProcessId"]);
                if(String.Equals((string)item["Name"],"codex.exe",StringComparison.OrdinalIgnoreCase)){
                    cmd[pid]=parent;continue;
                }
                using(var p=Process.GetProcessById(pid)){
                    if(p.SessionId!=session||!String.Equals(p.MainModule.FileName,appPath,StringComparison.OrdinalIgnoreCase))
                        throw new Notice("检测到其他版本的 ChatGPT。为避免关闭错误的应用，请先手动退出它。");
                    clients[pid]=parent;ids[pid]=DesktopId.From(p);
                }
            }
        }
        foreach(int parent in cmd.Values){
            int next=parent;
            for(int i=0;i<16&&cmd.ContainsKey(next);i++)next=cmd[next];
            if(!clients.ContainsKey(next)&&next!=me)throw new Notice("请先关闭正在使用 Codex 的终端或编辑器插件，再点「切换」。");
        }
        if(clients.Count==0)return new DesktopId();
        var roots=clients.Where(k=>!clients.ContainsKey(k.Value)).Select(k=>k.Key).ToArray();
        if(roots.Length!=1)throw new Notice("检测到多个应用实例，暂未切换。请保存工作后重试。");
        return ids[roots[0]];
    }
    public void Quit(DesktopId id,CancellationToken cancel){
        if(!id.Open||!Snapshot().Same(id))throw new Notice("应用状态已变化。请重新点击「切换」。");
        WindowsQuit.Request(id,cancel,false);
    }
    public bool Running(){return engine.Running();}
    public bool Opened(){
        string path=Path.Combine(Directory.GetParent(Path.GetDirectoryName(engine.ResolveCli())).FullName,"ChatGPT.exe");
        int session;
        using(var me=Process.GetCurrentProcess())session=me.SessionId;
        bool open=false;
        foreach(var p in Process.GetProcessesByName("ChatGPT"))using(p){
            try{if(p.SessionId==session&&String.Equals(p.MainModule.FileName,path,StringComparison.OrdinalIgnoreCase)&&!p.HasExited)open=true;}catch{}
        }
        return open;
    }
    public bool IsAccount(string key){return engine.Identify(engine.Home).Key==key;}
    public void Launch(){Engine.Launch();}
}

// The choice to reopen is determined solely by the original snapshot.
// Only the switch callback touches account storage.
public sealed class SwitchFlow {
    readonly IDesktop app;
    readonly int settleMs,launchMs;
    public SwitchFlow(IDesktop desktop,int exitTimeout=18000,int startupTimeout=12000){
        app=desktop;settleMs=exitTimeout;launchMs=startupTimeout;
    }
    bool WaitClosed(int timeout,CancellationToken token){
        var timer=Stopwatch.StartNew();
        while(true){
            token.ThrowIfCancellationRequested();
            if(!app.Running()){
                if(timeout>0)Thread.Sleep(350);
                token.ThrowIfCancellationRequested();
                if(!app.Running())return true;
            }
            if(timer.ElapsedMilliseconds>=timeout)return false;
            token.WaitHandle.WaitOne(200);
        }
    }
    bool Restore(string account){
        try{
            if(app.Running()||!app.IsAccount(account)||app.Running())return false;
            app.Launch();
            var watch=Stopwatch.StartNew();
            do{
                if(app.Opened())return true;
                if(watch.ElapsedMilliseconds>=launchMs)break;
                Thread.Sleep(300);
            }while(true);
        }catch{}
        return false;
    }
    public string Execute(DesktopId initial,string from,string to,string name,Action change,Action<string> report,CancellationToken token){
        bool requested=false;
        try{
            token.ThrowIfCancellationRequested();
            if(!app.IsAccount(from))throw new Notice("当前账号已变化，请刷新后重试。");
            if(!app.Snapshot().Same(initial))throw new Notice("Codex 的运行状态已改变，未切换。请重试。");
            token.ThrowIfCancellationRequested();
            if(initial.Open){
                report("正在请求 Codex 正常退出… 如有保存提示，请先处理。");
                requested=true;
                app.Quit(initial,token);
                report("正在等待 Codex 完全退出…");
            }
            if(!WaitClosed(settleMs,token))throw new Notice("Codex 仍在运行，未切换。请保存工作并从托盘退出后重试。");
            token.ThrowIfCancellationRequested();
            report("正在备份会话并切换账号…");
            change();
        }catch{
            // No restart on an unknown login, a still-running app, or an external change.
            if(requested){
                try{
                    if(WaitClosed(Math.Min(2000,settleMs),CancellationToken.None)){
                        report("切换未完成，正在核对原账号…");
                        Restore(from);
                    }
                }catch{}
            }
            throw;
        }
        string done="本机已切换至 "+name+"。";
        if(!initial.Open)return done;
        report("切换成功，正在重新打开 Codex…");
        if(!Restore(to))return done+"未能确认 Codex 已重新打开。请检查应用，必要时点「打开 Codex」。";
        return done+"已重新打开 Codex，请在头像菜单核对账号。";
    }
}
}
