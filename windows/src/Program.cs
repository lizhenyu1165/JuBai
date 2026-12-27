using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Markup;
using System.Windows.Media;
namespace LocalSwitch {
partial class Program {
    Engine engine;
    Window w;
    Profile active;
    bool busy,has;
    CancellationTokenSource stop;
    StackPanel rows;
    Button B(string n){return (Button)w.FindName(n);}
    TextBlock T(string n){return (TextBlock)w.FindName(n);}
    static Brush Ink(string c){return (Brush)new BrushConverter().ConvertFromString(c);}
    void Say(string s,bool error=false){
        ((Border)w.FindName("NoticeBar")).Visibility=String.IsNullOrEmpty(s)?Visibility.Collapsed:Visibility.Visible;
        T("Status").Text=s;T("Status").Foreground=Ink(error?"#AD382B":"#345883");
    }
    void Update(string s){w.Dispatcher.Invoke(new Action(()=>{
        Say(s);
        double percent;
        if(s.EndsWith("%")&&Double.TryParse(s.Split(' ').Last().TrimEnd('%'),out percent)){
            Bar.IsIndeterminate=false;Bar.Value=percent;
        }else Bar.IsIndeterminate=true;
        if(s.Contains("核对登录")||s.StartsWith("切换成功")||s.StartsWith("切换未完成")) B("Cancel").Visibility=Visibility.Collapsed;
    }));}
    void Enable(bool enabled,bool cancel=false){
        busy=!enabled;
        Bar.Visibility=enabled?Visibility.Collapsed:Visibility.Visible;
        Bar.IsIndeterminate=!enabled;
        foreach(var id in new[]{"Accounts","Archives","Settings","SaveLogin","Portrait","CurrentEdit"})B(id).IsEnabled=enabled;
        ((StackPanel)w.FindName("ArchivesList")).IsEnabled=enabled;
        ((ScrollViewer)w.FindName("SettingsPane")).IsEnabled=enabled;
        foreach(var n in new[]{"OpenApp","History","Add","Refresh","Backup","OpenBackups","OpenCli"})B(n).IsEnabled=enabled;
        B("Add").IsEnabled=enabled&&active!=null;
        rows.IsEnabled=enabled;
        B("Cancel").Visibility=cancel?Visibility.Visible:Visibility.Collapsed;
    }
    string Explain(Exception ex){
        if(ex is Notice)return ex.Message;
        if(ex is OperationCanceledException)return "操作已取消。";
        if(ex is UnauthorizedAccessException)return "无法访问本地目录。请检查访问权限，并使用原 Windows 用户运行。";
        if(ex is InvalidDataException)return "无法完整读取这份备份。请保留原文件，检查其他备份。";
        if(ex is IOException)return "文件正在使用或空间不足。请检查磁盘和应用状态，再刷新确认账号。";
        if(ex is System.Security.Cryptography.CryptographicException)return "此登录副本无法解密。请在原 Windows 用户下重试，或重新添加。";
        return "未能完成操作，请刷新核对当前登录。错误类型为 "+ex.GetType().Name+"。";
    }
    async void Run(string msg,Func<CancellationToken,Task<string>> work,bool cancel=false){
        if(busy)return;
        Enable(false,cancel);Say(msg);
        stop=new CancellationTokenSource();
        string result="";bool error=false;
        try{result=await work(stop.Token);}
        catch(Exception ex){result=Explain(ex);error=true;}
        finally{stop.Dispose();stop=null;B("Cancel").Visibility=Visibility.Collapsed;}
        active=null;
        var profiles=new List<Profile>();
        try{
            if(!ready)throw new Notice("准备本机数据失败，请刷新。");
            DrawBackups();
            profiles=await Task.Run(()=>engine.Saved());
            var stamp=File.GetLastWriteTimeUtc(engine.Auth);
            var detected=await Task.Run(()=>engine.Identify(engine.Home));
            if(stamp!=File.GetLastWriteTimeUtc(engine.Auth)){
                stamp=File.GetLastWriteTimeUtc(engine.Auth);
                detected=await Task.Run(()=>engine.Identify(engine.Home));
                if(stamp!=File.GetLastWriteTimeUtc(engine.Auth))throw new Notice("登录状态正在变化，请稍后刷新。");
            }
            active=detected;
        }catch(Exception ex){
            if(!error){result=(String.IsNullOrWhiteSpace(result)?"":result+"  ")+Explain(ex);error=true;}
        }
        try{
            authStamp=File.GetLastWriteTimeUtc(engine.Auth);
            Draw(profiles);
            if(active!=null)RequestPlan(active);
        }catch(Exception ex){
            active=null;
            Draw(new List<Profile>());
            result=Explain(ex);error=true;
        }
        Enable(true);
        Say(result,error);
    }
    void Reload(){if(busy)return;ready=false;Run("正在读取本机账号…",async token=>{await Task.Run(()=>{engine.Setup();engine.ResolveCli();});var prefs=engine.Preferences();Flag("Grace").IsChecked=prefs[1];ready=true;return "";});}
    void Remove(Profile p){
        if(MessageBox.Show(w,"移除 "+(p.Email??"不可用账号")+" 的登录记录和本机备注、头像？\n\n这不会退出当前登录，也不会删除会话。下次从该账号切出时将再次自动保存。","移除登录副本",MessageBoxButton.OKCancel,MessageBoxImage.Question)!=MessageBoxResult.OK)return;
        Run("正在移除…",async token=>{await Task.Run(()=>{engine.Forget(p.Key);engine.Rename(p.Key,"");engine.Picture(p.Key,null);});return "已移除所选登录记录。";});
    }
    async Task AwaitIdle(string activity,CancellationToken token){
        if(!engine.Running())return;
        Say("等待"+activity+"。请从托盘退出 ChatGPT，关闭 Codex 终端和插件。无需退出登录。");
        var timer=Stopwatch.StartNew();
        while(engine.Running()){
            if(timer.Elapsed.TotalMinutes>=5)throw new Notice("等待超时，未执行切换或备份。完全退出后再试。");
            await Task.Delay(800,token);
        }
        await Task.Delay(1000,token);
    }
    void SwitchTo(Profile item){
        if(active==null)return;
        string expected=active.Key;
        string target=NameOf(item);
        bool delay=Flag("Grace").IsChecked==true;
        Run("正在检查应用状态…",async token=>{
            var app=new WindowsDesktop(engine);
            var original=await Task.Run(()=>app.Snapshot());
            token.ThrowIfCancellationRequested();
            if(!File.Exists(Path.Combine(engine.Root,"acknowledged-v1"))){
                string msg="请先保存工作。Codex 已打开时，橘白会请求它正常退出，切换后重新打开。原来没打开时，会保持关闭。\n\n切换前会保存当前登录并备份本机对话。备份未加密。继续旧对话可能把历史内容发给新账号所在的工作区。请确认有权共享。\n\n继续切换到 "+item.Email+"？";
                if(MessageBox.Show(w,msg,"首次切换",MessageBoxButton.OKCancel,MessageBoxImage.Information)!=MessageBoxResult.OK)return "已取消，当前账号未变。";
            }
            if(delay)for(int i=3;i>0;i--){
                Say(i+" 秒后切换至 "+target+"。按 Esc 可取消。");
                await Task.Delay(1000,token);
            }
            Say("正在检查备份空间…");
            await Task.Run(()=>engine.Preflight());
            Say("正在核对本机登录…");
            string result=await Task.Run(()=>new SwitchFlow(app).Execute(original,expected,item.Key,target,
                ()=>engine.Switch(item.Key,Update,token,expected),Update,token));
            B("Cancel").Visibility=Visibility.Collapsed;
            try{File.WriteAllText(Path.Combine(engine.Root,"acknowledged-v1"),"1");}catch{}
            return result;
        },true);
    }
    void SaveLogin(){
        if(active==null)return;
        string expected=active.Key;
        Run("正在保存当前登录…",async token=>{await Task.Run(()=>engine.SaveCurrent(expected));return "已保存当前登录，切换账号前会自动更新。";});
    }
    void LaunchTerminal(bool resume){
        try{
            string docs=Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
            var start=new ProcessStartInfo(engine.ResolveCli(),resume?"resume --all":""){
                WorkingDirectory=Directory.Exists(Path.Combine(docs,"Codex"))?Path.Combine(docs,"Codex"):docs,
                UseShellExecute=true,WindowStyle=ProcessWindowStyle.Normal
            };
            Process.Start(start);
            Say(resume?"请在终端选择要继续的对话，按回车打开。":"已请求打开 Codex 终端。");
        }catch(Exception ex){Say(Explain(ex),true);}
    }
    Program(){
        using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("Main.xaml"))w=(Window)XamlReader.Load(stream);
        var area=SystemParameters.WorkArea;
        w.MinHeight=Math.Min(w.MinHeight,area.Height);w.Height=Math.Min(w.Height,area.Height);
        w.MinWidth=Math.Min(w.MinWidth,area.Width);w.Width=Math.Min(w.Width,area.Width);
        rows=(StackPanel)w.FindName("Rows");
        string h=Environment.GetEnvironmentVariable("CODEX_HOME");
        if(String.IsNullOrWhiteSpace(h))h=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".codex");
        engine=new Engine(h.TrimEnd('\\','/'),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"CodexLocalSwitch"));
        using(var image=Assembly.GetExecutingAssembly().GetManifestResourceStream("Switch.ico")){
            var ico=new System.Windows.Media.Imaging.IconBitmapDecoder(image,System.Windows.Media.Imaging.BitmapCreateOptions.PreservePixelFormat,System.Windows.Media.Imaging.BitmapCacheOption.OnLoad);
            ((Image)w.FindName("ProductIcon")).Source=ico.Frames.OrderByDescending(f=>f.PixelWidth).First();
            w.Icon=ico.Frames.OrderBy(f=>Math.Abs(f.PixelWidth-48)).First();
        }
        InitDashboard();
        B("Refresh").Click+=(s,e)=>Reload();
        B("Cancel").Click+=(s,e)=>{if(stop!=null)stop.Cancel();};
        B("OpenApp").Click+=(s,e)=>{try{Engine.Launch();}catch(Exception ex){Say(Explain(ex),true);}};
        B("History").Click+=(s,e)=>LaunchTerminal(true);
        B("OpenCli").Click+=(s,e)=>LaunchTerminal(false);
        B("OpenBackups").Click+=(s,e)=>{try{Process.Start(new ProcessStartInfo(engine.Backups){UseShellExecute=true});}catch(Exception ex){Say(Explain(ex),true);}};
        B("Add").Click+=(s,e)=>Run("请在默认浏览器中登录另一个个人账号。完成后会自动加密保存，无需退出当前账号。",async token=>{
            await Task.Run(()=>engine.Add(token));return "账号已添加。现在可以点击「切换」。";
        },true);
        B("Backup").Click+=(s,e)=>Run("正在检查应用状态…",async token=>{
            await AwaitIdle("备份",token);
            await Task.Run(()=>engine.Backup(Update,token));return "压缩增量备份已就绪。未变化的内容已复用。";
        },true);
        w.Closing+=(s,e)=>{if(busy){e.Cancel=true;if(stop!=null)stop.Cancel();Say("正在结束操作，请稍后关闭。");}};
        w.Loaded+=(s,e)=>Reload();
    }
    [STAThread] static void Main(){
        bool first;
        using(var mutex=new Mutex(true,@"Local\CodexLocalSwitch-1",out first)){
            if(!first){MessageBox.Show("工具已打开，请从任务栏切回。","橘白");return;}
            try{
                var app=new Application();
                var program=new Program();
                app.Run(program.w);
            }catch(Exception ex){MessageBox.Show("无法启动或操作未完成，请核对账号后重试。\n"+ex.GetType().Name,"橘白");}
        }
    }
}
}
