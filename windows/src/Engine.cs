using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Security.AccessControl;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Management;
[assembly:System.Reflection.AssemblyVersion("2.3.0.0")]
[assembly:System.Reflection.AssemblyFileVersion("2.3.0.0")]
[assembly:System.Reflection.AssemblyProduct("橘白")]
[assembly:System.Reflection.AssemblyTitle("橘白")]

namespace LocalSwitch {
public class Notice : Exception { public Notice(string s):base(s){} }
public class Profile {
    public string Key, Email, DisplayName, Workspace, Plan;
    public byte[] Data;
    public void Clear(){ if(Data!=null) Array.Clear(Data,0,Data.Length); Data=null; }
}
public class Engine {
    public readonly string Home, Root, Vault, Backups, Auth;
    string cli;
    static readonly Encoding Utf8=new UTF8Encoding(false,true);
    public Engine(string home,string root) {
        Home=Path.GetFullPath(home); Root=root; Auth=Path.Combine(Home,"auth.json");
        Vault=Path.Combine(root,"profiles"); Backups=Path.Combine(root,"history");
    }
    public static void PlainPath(string p) {
        if((File.GetAttributes(p)&FileAttributes.ReparsePoint)!=0) throw new Notice("遇到符号链接或重定向目录，已停止。请检查数据目录。");
    }
    public static void PrivateDir(string p){
        var acl=new DirectorySecurity();
        var user=WindowsIdentity.GetCurrent().User;
        acl.SetAccessRuleProtection(true,false);
        acl.AddAccessRule(new FileSystemAccessRule(user,FileSystemRights.FullControl,InheritanceFlags.ContainerInherit|InheritanceFlags.ObjectInherit,PropagationFlags.None,AccessControlType.Allow));
        if(!Directory.Exists(p)) Directory.CreateDirectory(p,acl);
        PlainPath(p);
        Directory.SetAccessControl(p,acl);
    }
    public void Setup(){
        if(!Directory.Exists(Home)) throw new Notice("找不到本机 Codex 数据目录。请先登录桌面应用。");
        PlainPath(Home); PrivateDir(Root); PrivateDir(Vault); PrivateDir(Backups);
        foreach(string d in Directory.GetDirectories(Root,"login-*")){
            Guid g; if(Guid.TryParseExact(Path.GetFileName(d).Substring(6),"N",out g)) CleanLogin(d);
        }
    }
    static void CleanLogin(string d){
        if(!Directory.Exists(d))return;
        PlainPath(d);
        foreach(string p in Directory.GetFiles(d)){PlainPath(p); File.Delete(p);}
        foreach(string p in Directory.GetDirectories(d)) CleanLogin(p);
        Directory.Delete(d);
    }
    static ProcessStartInfo StartInfo(string exe,string args,string cwd){
        var si=new ProcessStartInfo(exe,args);
        si.WorkingDirectory=cwd;
        si.UseShellExecute=false; si.CreateNoWindow=true;
        si.RedirectStandardError=true; si.RedirectStandardOutput=true; si.RedirectStandardInput=true;
        si.StandardOutputEncoding=Encoding.UTF8;
        foreach(string n in new[]{"OPENAI_API_KEY","CODEX_API_KEY","CODEX_ACCESS_TOKEN","CODEX_THREAD_ID","CODEX_SHELL","CODEX_SQLITE_HOME"}) si.EnvironmentVariables.Remove(n);
        return si;
    }
    public string ResolveCli(){
        if(cli!=null && File.Exists(cli))return cli;
        string ps=Path.Combine(Environment.SystemDirectory,@"WindowsPowerShell\v1.0\powershell.exe");
        var si=StartInfo(ps,"-NoLogo -NoProfile -NonInteractive -Command \"[Console]::OutputEncoding=[Text.Encoding]::UTF8; (Get-AppxPackage -Name OpenAI.Codex).InstallLocation\"",Root);
        using(var p=Process.Start(si)){
            p.StandardInput.Close();
            if(!p.WaitForExit(15000)){p.Kill(); throw new Notice("查找桌面应用超时，请重试。");}
            string dir=p.StandardOutput.ReadToEnd().Trim().TrimStart('\ufeff');
            if(!String.IsNullOrWhiteSpace(dir) && Path.IsPathRooted(dir) && Path.GetFileName(dir).StartsWith("OpenAI.Codex_",StringComparison.OrdinalIgnoreCase) && Path.GetFileName(dir).EndsWith("__2p2nqsd0c76g0",StringComparison.OrdinalIgnoreCase)){
                string candidate=Path.Combine(dir,@"app\resources\codex.exe");
                if(File.Exists(candidate)){ cli=candidate;return cli; }
            }
        }
        throw new Notice("没有找到 Microsoft Store 版 ChatGPT 随附的 Codex，请检查安装。");
    }
    Process RunCli(string home,string args){
        var si=StartInfo(ResolveCli(),args,Root);
        si.EnvironmentVariables["CODEX_HOME"]=home;
        var p=Process.Start(si); p.BeginErrorReadLine();return p;
    }
    static void StopHelper(Process p){
        try{p.StandardInput.Close(); if(!p.WaitForExit(2500)) {p.Kill();p.WaitForExit(3000);}}catch{}
    }
    static Dictionary<string,object> Rpc(Process p,int id,string method,object param,int timeout=24000){
        var js=new JavaScriptSerializer();
        p.StandardInput.WriteLine(js.Serialize(new {id=id,method=method,@params=param}));p.StandardInput.Flush();
        Stopwatch clock=Stopwatch.StartNew();
        while(clock.ElapsedMilliseconds<timeout){
            var task=p.StandardOutput.ReadLineAsync();
            if(!task.Wait(Math.Max(1,timeout-(int)clock.ElapsedMilliseconds))||task.Result==null)break;
            var r=js.Deserialize<Dictionary<string,object>>(task.Result);
            if(!r.ContainsKey("id")||Convert.ToString(r["id"])!=id.ToString()||r.ContainsKey("method"))continue;
            if(r.ContainsKey("result"))return (Dictionary<string,object>)r["result"];
            throw new Notice("本机 Codex 不支持读取登录列表，或当前工作区限制了该操作。");
        }
        throw new Notice("读取账号超时，请重试。");
    }
    static string Value(Dictionary<string,object> m,string k){return m.ContainsKey(k)?Convert.ToString(m[k]):"";}
    static string Digest(string s){using(var h=SHA256.Create())return BitConverter.ToString(h.ComputeHash(Utf8.GetBytes(s))).Replace("-","");}
    public virtual Profile Identify(string home) {
        using(var p=RunCli(home,"app-server --listen stdio://")){
            try{
                Rpc(p,1,"initialize",new {clientInfo=new {name="local_account_switcher",version="2.3.0"},capabilities=new {experimentalApi=true}});
                p.StandardInput.WriteLine("{\"method\":\"initialized\"}");p.StandardInput.Flush();
                var list=Rpc(p,2,"accountSession/list",new {refreshWorkspaceMetadata=false});
                var sessions=(System.Collections.IEnumerable)list["sessions"];
                if(sessions.Cast<object>().Count()>1) throw new Notice("Codex 已管理多个登录，请直接使用官方账号菜单切换。");
                foreach(Dictionary<string,object> a in sessions){
                    if(!Convert.ToBoolean(a["isActive"]))continue;
                    string mail=Value(a,"email"), ws=Value(a,"selectedWorkspaceAccountId"), uid=Value(a,"userId");
                    if(ws.Length==0||mail.Length==0)break;
                    string workspace="";
                    foreach(Dictionary<string,object> w in (System.Collections.IEnumerable)a["workspaces"]){
                        if(Value(w,"accountId")==ws)workspace=Value(w,"name");
                        if(Value(w,"accountId")==ws && (Value(w,"isDeactivated")=="True"||Value(w,"canAccessWithSession")=="False")) throw new Notice("当前工作区不可用，请在官方应用中确认权限。");
                    }
                    return new Profile{Key=Digest((uid.Length==0?mail.ToLowerInvariant():uid)+"|"+ws),Email=mail,DisplayName=Value(a,"displayName"),Workspace=workspace};
                }
                throw new Notice("没有可用的 ChatGPT 登录，请先在桌面应用里登录个人账号。");
            }finally{StopHelper(p);}
        }
    }
    public string ReadPlan(Profile current){
        using(var p=RunCli(Home,"app-server --listen stdio://")){
            try{
                Rpc(p,1,"initialize",new {clientInfo=new {name="local_account_switcher",version="2.3.0"},capabilities=new {experimentalApi=true}},5500);
                p.StandardInput.WriteLine("{\"method\":\"initialized\"}");p.StandardInput.Flush();
                var result=Rpc(p,2,"account/read",new {refreshToken=false},7500);
                var account=result["account"] as Dictionary<string,object>;
                if(account==null||!String.Equals(Value(account,"email"),current.Email,StringComparison.OrdinalIgnoreCase))return "";
                var a=Rpc(p,3,"accountSession/list",new {refreshWorkspaceMetadata=false},4000);
                foreach(Dictionary<string,object> s in (System.Collections.IEnumerable)a["sessions"]){
                    if(!Convert.ToBoolean(s["isActive"]))continue;
                    string uid=Value(s,"userId"), ws=Value(s,"selectedWorkspaceAccountId");
                    if(Digest((uid.Length==0?current.Email.ToLowerInvariant():uid)+"|"+ws)!=current.Key)return "";
                    var plan=Value(account,"planType");
                    if(plan.Length==0||plan=="unknown")return "";
                    return Char.ToUpperInvariant(plan[0])+plan.Substring(1);
                }
                return "";
            }finally{StopHelper(p);}
        }
    }
    public DateTime? SavedAt(string k){
        string f=Slot(k);
        return File.Exists(f)?(DateTime?)File.GetLastWriteTime(f):null;
    }
    public byte[] Picture(string key){
        var path=Slot(key)+".picture";
        if(!File.Exists(path))return null;
        PlainPath(path);
        if(new FileInfo(path).Length>1024*1024)return null;
        return ProtectedData.Unprotect(File.ReadAllBytes(path),null,DataProtectionScope.CurrentUser);
    }
    public void Picture(string key,byte[] value){
        PlainPath(Vault);
        var path=Slot(key)+".picture";
        if(value==null){if(File.Exists(path))File.Delete(path);return;}
        if(value.Length>900000)throw new Notice("图片过大，请选择其他图片。");
        Atomic(path,ProtectedData.Protect(value,null,DataProtectionScope.CurrentUser),null);
    }
    public static bool[] ClientStatus(){
        int id,me;
        using(var p=Process.GetCurrentProcess()){id=p.SessionId;me=p.Id;}
        var apps=new HashSet<int>();var helpers=new Dictionary<int,int>();
        using(var query=new ManagementObjectSearcher("SELECT ProcessId,ParentProcessId,Name FROM Win32_Process WHERE SessionId="+id+" AND (Name='ChatGPT.exe' OR Name='codex.exe')"))
        using(var result=query.Get()){
            foreach(ManagementObject proc in result)using(proc){
                int pid=Convert.ToInt32(proc["ProcessId"]);
                if(String.Equals((string)proc["Name"],"ChatGPT.exe",StringComparison.OrdinalIgnoreCase))apps.Add(pid);
                else helpers[pid]=Convert.ToInt32(proc["ParentProcessId"]);
            }
        }
        bool other=false;
        foreach(var pair in helpers){
            int parent=pair.Value;
            for(int j=0;j<10 && helpers.ContainsKey(parent);j++)parent=helpers[parent];
            if(!apps.Contains(parent)&&parent!=me){other=true;break;}
        }
        return new[]{apps.Count>0,other};
    }
    static byte[] ReadAuth(string file){
        PlainPath(file);
        if(new FileInfo(file).Length>1024*1024)throw new Notice("登录文件格式异常，已停止。");
        byte[] b=File.ReadAllBytes(file);
        try{
            var obj=new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(Utf8.GetString(b).TrimStart('\ufeff'));
            if(Value(obj,"auth_mode")!="chatgpt" || Value(obj,"OPENAI_API_KEY")!="" || !obj.ContainsKey("tokens") || obj["tokens"]==null)throw new Exception();
            return b;
        }catch{Array.Clear(b,0,b.Length);throw new Notice("只支持 Codex 文件缓存方式的 ChatGPT 个人登录。");}
    }
    Profile Capture(string home){
        var path=Path.Combine(home,"auth.json");
        if(!File.Exists(path))throw new Notice("未找到文件形式的登录缓存，请先在桌面应用登录。");
        byte[] before=ReadAuth(path);
        try{
            var result=Identify(home);
            if(!Same(path,before))throw new Notice("登录信息刚刚发生变化，请刷新后重试。");
            result.Data=before;before=null;return result;
        }finally{if(before!=null)Array.Clear(before,0,before.Length);}
    }
    static bool Same(string path,byte[] b){
        var a=File.ReadAllBytes(path);try{return b.SequenceEqual(a);}finally{Array.Clear(a,0,a.Length);}
    }
    static void Atomic(string path,byte[] data,Action check){
        string tmp=Path.Combine(Path.GetDirectoryName(path),".local-switch-"+Guid.NewGuid().ToString("N")+".tmp");
        try{

                var acl=new FileSecurity();acl.SetAccessRuleProtection(true,false);
                acl.AddAccessRule(new FileSystemAccessRule(WindowsIdentity.GetCurrent().User,FileSystemRights.FullControl,AccessControlType.Allow));
                using(var f=new FileStream(tmp,FileMode.CreateNew,FileSystemRights.Write,FileShare.None,4096,FileOptions.None,acl)){f.Write(data,0,data.Length);f.Flush(true);
            }
            if(check!=null)check();
            if(File.Exists(path)){PlainPath(path);File.Replace(tmp,path,null);} else File.Move(tmp,path);
        }finally{if(File.Exists(tmp))File.Delete(tmp);}
    }
    string Slot(string k){
        if(k==null||k.Length!=64||!k.All(Uri.IsHexDigit))throw new Notice("账号编号无效。");
        return Path.Combine(Vault,k+".bin");
    }
    public void Store(Profile item){
        byte[] raw;
        using(var stream=new MemoryStream())using(var writer=new BinaryWriter(stream,Utf8)){
            writer.Write(item.Key);writer.Write(item.Email);writer.Write(item.Data.Length);writer.Write(item.Data);writer.Flush();
            raw=stream.ToArray();Array.Clear(stream.GetBuffer(),0,(int)stream.Length);
        }
        try{Atomic(Slot(item.Key),ProtectedData.Protect(raw,null,DataProtectionScope.CurrentUser),null);}
        finally{Array.Clear(raw,0,raw.Length);}
    }
    Profile Load(string key,bool needData){
        PlainPath(Vault);string path=Slot(key);PlainPath(path);
        if(new FileInfo(path).Length>2*1024*1024)throw new Notice("登录副本大小异常，请重新添加。");
        byte[] b=ProtectedData.Unprotect(File.ReadAllBytes(path),null,DataProtectionScope.CurrentUser);
        try{
            using(var br=new BinaryReader(new MemoryStream(b),Utf8)){
                var item=new Profile{Key=br.ReadString(),Email=br.ReadString()};
                if(item.Key!=key)throw new Notice("缓存与账号不匹配。");
                int len=br.ReadInt32();
                if(len<=0||len>1024*1024||len!=br.BaseStream.Length-br.BaseStream.Position)throw new Notice("缓存数据不完整。");
                if(needData)item.Data=br.ReadBytes(len);
                return item;
            }
        }finally{Array.Clear(b,0,b.Length);}
    }
    public List<Profile> Saved(){
        var list=new List<Profile>();
        foreach(var f in Directory.GetFiles(Vault,"*.bin").OrderBy(x=>File.GetCreationTimeUtc(x))){
            string key=Path.GetFileNameWithoutExtension(f);
            try{list.Add(Load(key,false));}catch{if(key.Length==64&&key.All(Uri.IsHexDigit))list.Add(new Profile{Key=key,Email=null});}
        }
        return list;
    }
    public void Forget(string key){File.Delete(Slot(key));}
    public string Label(string key){
        string f=Slot(key)+".label";
        if(!File.Exists(f))return "";
        try{
            PlainPath(f);
            if(new FileInfo(f).Length>4096)return "";
            return Utf8.GetString(ProtectedData.Unprotect(File.ReadAllBytes(f),null,DataProtectionScope.CurrentUser));
        }catch{return "";}
    }
    public void Rename(string key,string label){
        PlainPath(Vault);
        if(label.Length>24||label.Any(char.IsControl))throw new Notice("请输入不超过 24 个字符的单行备注。");
        string f=Slot(key)+".label";
        if(label.Trim().Length==0){if(File.Exists(f))File.Delete(f);return;}
        Atomic(f,ProtectedData.Protect(Utf8.GetBytes(label.Trim()),null,DataProtectionScope.CurrentUser),null);
    }
    public bool[] Preferences(){
        string file=Path.Combine(Root,"preferences-v2.txt");
        if(!File.Exists(file))return new[]{true,false};
        PlainPath(file);
        if(new FileInfo(file).Length>64)throw new Notice("本地设置异常。");
        var s=File.ReadAllText(file);
        return new[]{!s.StartsWith("0"),s.EndsWith("1")};
    }
    public void Preferences(bool open,bool delay){
        PlainPath(Root);
        Atomic(Path.Combine(Root,"preferences-v2.txt"),Utf8.GetBytes((open?"1":"0")+(delay?"1":"0")),null);
    }
    public void SaveCurrent(string expected=null){var a=Capture(Home);try{if(expected!=null&&expected!=a.Key)throw new Notice("账号已变化，请刷新后重试。");Store(a);}finally{a.Clear();}}
    public void Add(CancellationToken token){
        string d=Path.Combine(Root,"login-"+Guid.NewGuid().ToString("N"));
        PrivateDir(d);
        try{
            using(var p=RunCli(d,"login")){
                try{
                    p.BeginOutputReadLine();
                    Stopwatch sw=Stopwatch.StartNew();
                    while(!p.WaitForExit(250)){
                        token.ThrowIfCancellationRequested();
                        if(sw.Elapsed.TotalMinutes>7)throw new Notice("登录超时。请再次添加账号。");
                    }
                    token.ThrowIfCancellationRequested();
                    if(p.ExitCode!=0)throw new Notice("官方登录未完成，请检查网络、浏览器和登录端口后重试。");
                }finally{StopHelper(p);}
            }
            var a=Capture(d);
            try{
                var current=Identify(Home);
                if(a.Key==current.Key)throw new Notice("浏览器登录的是当前账号。请在浏览器切换到另一个账号，再点击添加。");
                token.ThrowIfCancellationRequested();Store(a);
            }finally{a.Clear();}
        }finally{CleanLogin(d);}
    }
    public virtual bool Running(){
        int session=Process.GetCurrentProcess().SessionId;
        foreach(var name in new[]{"ChatGPT","Codex"}){
            foreach(var p in Process.GetProcessesByName(name))using(p){
                try{if(p.SessionId==session&&!p.HasExited)return true;}catch(InvalidOperationException){}
            }
        }
        return false;
    }
    public void EnsureIdle(){if(Running())throw new Notice("请先从托盘完全退出 ChatGPT，并关闭 Codex 终端和 IDE 插件，再重试。");}
    IEnumerable<string> History(string dir){
        PlainPath(dir);
        foreach(string f in Directory.GetFiles(dir)){
            PlainPath(f);
            if(f.EndsWith(".jsonl")||f.EndsWith(".zst"))yield return f;
        }
        foreach(string sub in Directory.GetDirectories(dir))foreach(string p in History(sub))yield return p;
    }
    IEnumerable<string> Files(){
        foreach(string sub in new[]{"sessions","archived_sessions"}){
            string d=Path.Combine(Home,sub);if(Directory.Exists(d))foreach(string f in History(d))yield return f;
        }
        foreach(string name in new[]{"session_index.jsonl","history.jsonl",".codex-global-state.json",".codex-global-state.sqlite","state_*.sqlite","thread_history_*.sqlite","turn_metadata_*.sqlite","goals_*.sqlite"}){
            foreach(string f in Directory.GetFiles(Home,name)){
                if(name.EndsWith("sqlite")&&!f.EndsWith(".sqlite"))continue;
                PlainPath(f);yield return f;
                if(f.EndsWith(".sqlite") && File.Exists(f+"-wal")){PlainPath(f+"-wal");yield return f+"-wal";}
            }
        }
    }
    public FileInfo[] Archives(){
        PlainPath(Backups);
        return Directory.GetFiles(Backups,"Codex-*.zip").Where(x=>System.Text.RegularExpressions.Regex.IsMatch(Path.GetFileName(x),@"^Codex-\d{8}-\d{6}-\d{3}\.zip$")).Select(f=>new FileInfo(f)).OrderByDescending(f=>f.Name).ToArray();
    }
    public int CheckArchive(FileInfo f,Action<string> status,CancellationToken token){
        if(!Archives().Any(x=>x.FullName==f.FullName))throw new Notice("此备份已更新，请刷新列表。");
        PlainPath(f.FullName);
        using(var zip=ZipFile.OpenRead(f.FullName)){
            if(zip.Entries.Count==0)throw new InvalidDataException();
            var buf=new byte[1024*256];int prev=-1;
            long done=0,total=zip.Entries.Sum(x=>x.Length);
            foreach(var entry in zip.Entries){
                token.ThrowIfCancellationRequested();
                if(entry.FullName.Contains("..")||entry.Name=="auth.json"||entry.FullName.StartsWith("/")||entry.FullName.Contains(":"))throw new InvalidDataException();
                long size=0;
                using(var s=entry.Open()){
                    int n;
                    while((n=s.Read(buf,0,buf.Length))!=0){
                        token.ThrowIfCancellationRequested();
                        size+=n;done+=n;
                        int pct=(int)(100*done/Math.Max(1,total));
                        if(prev!=pct){status("正在检查备份可读性   "+pct+"%");prev=pct;}
                    }
                }
                if(size!=entry.Length)throw new InvalidDataException();
            }
            return zip.Entries.Count;
        }
    }
    public string Backup(Action<string> status,CancellationToken cancel){
        cancel.ThrowIfCancellationRequested();EnsureIdle();PlainPath(Home);PlainPath(Backups);
        var files=Files().Distinct().OrderBy(x=>x).Select(x=>new FileInfo(x)).ToList();
        if(files.Count==0)throw new Notice("没有找到会话数据，请确认 Codex 数据目录。");
        long total=files.Sum(x=>x.Length), done=0;
        var times=files.Select(x=>x.LastWriteTimeUtc).ToArray();
        string final=Path.Combine(Backups,"Codex-"+DateTime.Now.ToString("yyyyMMdd-HHmmss-fff")+".zip");
        string tmp=final+".part";
        try{
            using(var archive=ZipFile.Open(tmp,ZipArchiveMode.Create)){
                var buf=new byte[1024*1024];int prev=-1;
                foreach(var f in files){
                    var entry=archive.CreateEntry(f.FullName.Substring(Home.Length+1).Replace('\\','/'),CompressionLevel.Fastest);
                    entry.LastWriteTime=f.LastWriteTime;
                    using(var src=f.Open(FileMode.Open,FileAccess.Read,FileShare.Read))
                    using(var dest=entry.Open()){
                        int n;
                        while((n=src.Read(buf,0,buf.Length))>0){
                            cancel.ThrowIfCancellationRequested();
                            dest.Write(buf,0,n);done+=n;
                            int percent=(int)(100*done/Math.Max(1,total));
                            if(prev!=percent){status("正在备份会话与索引   "+percent+"%");prev=percent;}
                        }
                    }
                }
            }
            cancel.ThrowIfCancellationRequested();
            EnsureIdle();
            if(!files.Select(x=>x.FullName).SequenceEqual(Files().Distinct().OrderBy(x=>x)) || files.Where((x,i)=>File.GetLastWriteTimeUtc(x.FullName)!=times[i]).Any())throw new Notice("备份期间会话数据有更新，请完全退出 Codex 后重试。");
            using(var check=ZipFile.OpenRead(tmp)){
                if(check.Entries.Count!=files.Count || check.Entries.Sum(e=>e.Length)!=total)throw new Notice("备份大小校验失败，已停止。");
            }
            cancel.ThrowIfCancellationRequested();EnsureIdle();File.Move(tmp,final);
            foreach(var old in Archives().Where(f=>f.FullName!=final).Skip(2)){
                try{PlainPath(old.FullName);File.Delete(old.FullName);}catch(IOException){}catch(UnauthorizedAccessException){}
            }
            return final;
        }finally{if(File.Exists(tmp))File.Delete(tmp);}
    }
    public void Switch(string key,Action<string> status,CancellationToken cancel,string expected=null){
        cancel.ThrowIfCancellationRequested();EnsureIdle();PlainPath(Root);PlainPath(Vault);PlainPath(Home);
        Profile target=null;
        Profile original=null;
        try{
            original=Capture(Home);
            if(expected!=null && expected!=original.Key)throw new Notice("当前账号已变化。请核对刷新后的账号，再重新切换。");
            if(original.Key==key)throw new Notice("已是该账号，请刷新。");
            EnsureIdle();cancel.ThrowIfCancellationRequested();
            var stamp=File.GetLastWriteTimeUtc(Slot(key));
            Backup(status,cancel);
            cancel.ThrowIfCancellationRequested();
            status("正在切换并核对登录账号…");
            EnsureIdle();
            if(!Same(Auth,original.Data)||stamp!=File.GetLastWriteTimeUtc(Slot(key)))throw new Notice("登录状态有变化，已停止。请刷新后重试。");
            target=Load(key,true);
            cancel.ThrowIfCancellationRequested();Store(original);
            Atomic(Auth,target.Data,delegate{
                EnsureIdle();cancel.ThrowIfCancellationRequested();
                if(!Same(Auth,original.Data))throw new Notice("当前登录已更新，请刷新后重试。");
            });
            try{
                if(Identify(Home).Key!=key)throw new Notice("目标账号核对失败。");
            }catch{
                if(!Running() && Same(Auth,target.Data)){
                    Atomic(Auth,original.Data,delegate{EnsureIdle();if(!Same(Auth,target.Data))throw new Notice("登录状态有变化，请在官方应用核对账号。");});
                    throw new Notice("目标登录无法确认，已恢复原账号。请重新添加目标账号。");
                }
                throw new Notice("登录状态已被更新，无法安全回退，请打开官方应用核对账号。");
            }
        }finally{if(target!=null)target.Clear();if(original!=null)original.Clear();}
    }
    public static void Launch(){
        Process.Start(new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"explorer.exe"),@"shell:AppsFolder\OpenAI.Codex_2p2nqsd0c76g0!App"){UseShellExecute=false});
    }
}
}
