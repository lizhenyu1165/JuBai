using System;
using System.IO;
using System.Threading;
using LocalSwitch;
using System.IO.Compression;
using System.Linq;
class Mock : Engine {
    public bool fail=false;public bool running=false;
    public Mock(string h,string r):base(h,r){}
    public override bool Running(){return running;}
    public override Profile Identify(string home){
        bool b=File.ReadAllText(Auth).Contains("fakeB");
        if(b&&fail)throw new Exception();
        return new Profile{Key=new string(b?'B':'A',64),Email=b?"beta@example.test":"alpha@example.test"};
    }
}
class Tests{
 static void Check(bool ok,string note){if(!ok)throw new Exception(note);Console.WriteLine("PASS "+note);}
 static void Main(string[] args){try{Run(args);}catch(Exception e){Console.WriteLine(e.GetType().Name); Console.WriteLine(e.Message);Console.WriteLine(e.StackTrace);Environment.ExitCode=1;}} static void Run(string[] args){
    string root=Path.GetFullPath("sandbox-"+Guid.NewGuid().ToString("N")); Directory.CreateDirectory(root);
    string home=Path.Combine(root,"demo"),vault=Path.Combine(root,"data");
    Directory.CreateDirectory(home);
    var t=new Mock(home,vault);t.Setup();
    string a1="{\"auth_mode\":\"chatgpt\",\"tokens\":{\"mock\":\"fakeA\"}}",b1=a1.Replace("fakeA","fakeB");
    File.WriteAllText(t.Auth,a1);
    t.SaveCurrent();var a=t.Saved().Single();
    File.WriteAllText(t.Auth,b1);t.SaveCurrent();var b=t.Saved().Single(x=>x.Key!=a.Key);
    Check(Directory.GetFiles(t.Vault).All(p=>!File.ReadAllText(p).Contains("fake")),"DPAPI encrypted storage");
    File.WriteAllText(t.Auth,a1);
    Directory.CreateDirectory(Path.Combine(home,"sessions","2026"));
    File.WriteAllText(Path.Combine(home,"sessions","2026","trace.jsonl.zst"),"compressed");
    File.WriteAllText(Path.Combine(home,"session_index.jsonl"),"thread-index");
    File.WriteAllText(Path.Combine(home,"thread_history_1.sqlite"),"history");
    File.WriteAllText(Path.Combine(home,"thread_history_1.sqlite-wal"),"WAL");
    File.WriteAllText(Path.Combine(home,"config.toml"),"fake config");
        t.Rename(b.Key,"家庭账号");Check(t.Label(b.Key)=="家庭账号","nickname roundtrip");
    t.Rename(b.Key,"");Check(t.Label(b.Key)=="","reset nickname");
    Check(t.Preferences().SequenceEqual(new[]{true,false}),"default preferences");
    t.Preferences(false,true);Check(t.Preferences().SequenceEqual(new[]{false,true}),"persist user preferences");
    try{t.Switch(b.Key,s=>{},CancellationToken.None,"different");throw new Exception();}catch(Notice){}
    Check(File.ReadAllText(t.Auth)==a1&&t.Archives().Length==0,"stale current identity blocked");
    t.Picture(b.Key,new byte[]{1,2,3});Check(t.Picture(b.Key).Length==3,"avatar save");t.Picture(b.Key,null);Check(t.Picture(b.Key)==null,"avatar reset");t.running=true;try{t.Switch(b.Key,s=>{},CancellationToken.None);throw new Exception();}catch(Notice){}
    Check(File.ReadAllText(t.Auth)==a1,"running client blocks switching");
    t.running=false;try{t.Switch(b.Key,s=>{},new CancellationToken(true));throw new Exception();}catch(OperationCanceledException){}
    Check(File.ReadAllText(t.Auth)==a1&&Directory.GetFiles(t.Backups).Length==0,"cancel and cleanup");
    t.fail=true;try{t.Switch(b.Key,s=>{},CancellationToken.None);throw new Exception();}catch(Notice){}
    Check(File.ReadAllText(t.Auth)==a1,"failed identity check rolls back");
    t.fail=false;t.Switch(b.Key,s=>{},CancellationToken.None);
    Check(File.ReadAllText(t.Auth)==b1,"A to B");
    File.WriteAllText(t.Auth,b1.Replace("fakeB","fakeB-refreshed"));t.Switch(a.Key,s=>{},CancellationToken.None);
    Check(File.ReadAllText(t.Auth)==a1,"B to A");
    t.Switch(b.Key,s=>{},CancellationToken.None);
    Check(File.ReadAllText(t.Auth).Contains("fakeB-refreshed"),"latest login cached");
    Check(t.Archives().Length==1,"identical history reuses snapshot");
    string copy=Path.Combine(root,"export.zip");
    t.Export(t.Archives()[0],copy,s=>{},CancellationToken.None);
    using(var zip=ZipFile.OpenRead(copy)){
       Check(zip.Entries.Count==4&&zip.GetEntry("auth.json")==null&&zip.GetEntry("config.toml")==null&&zip.GetEntry("thread_history_1.sqlite-wal")!=null,"history only, preserves WAL");
       using(var r=new StreamReader(zip.GetEntry("sessions/2026/trace.jsonl.zst").Open()))Check(r.ReadToEnd()=="compressed","compressed session byte preservation");
    }
        Check(t.CheckArchive(t.Archives()[0],s=>{},CancellationToken.None)==4,"read full archive");
    try{t.CheckArchive(t.Archives()[0],s=>{},new CancellationToken(true));throw new Exception();}catch(OperationCanceledException){}
    Check(t.Archives().Length==1,"cancel read check keeps files");
    for(int i=0;i<4;i++){
        File.AppendAllText(Path.Combine(home,"session_index.jsonl"),"update");
        t.Backup(s=>{},CancellationToken.None);
    }
    Check(t.Archives().Length==3,"three rotating snapshots");
    var broken=t.Archives()[1]; File.WriteAllText(broken.FullName,"invalid");
    try{t.CheckArchive(broken,s=>{},CancellationToken.None);throw new Exception();}catch(InvalidDataException){}
    Console.WriteLine("PASS reject invalid manifest");
    t.Forget(a.Key);Check(t.Saved().Single().Key==b.Key,"forget only selected local profile");
 }
}
