using System;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Threading;
using LocalSwitch;

class IncrementalTest : Engine {
    long available=long.MaxValue;
    IncrementalTest(string home,string state):base(home,state){}
    protected override long FreeSpace(){return available;}
    public override bool Running(){return false;}
    static void Check(bool ok,string label){
        if(!ok)throw new Exception(label);
        Console.WriteLine("PASS "+label);
    }
    static void Main(){
        string root=Path.GetFullPath("inc-"+Guid.NewGuid().ToString("N"));
        var t=new IncrementalTest(Path.Combine(root,"codex"),Path.Combine(root,"state"));
        string dir=Path.Combine(t.Home,"sessions"), blocks=Path.Combine(t.Backups,"Blocks-v3");
        Directory.CreateDirectory(dir);
        t.Setup();
        string session=Path.Combine(dir,"mock.jsonl");
        File.WriteAllText(session,new string('a',1048576)+new string('b',1048576));
        Action<string> noop=s=>{};
        var none=CancellationToken.None;
        string old=Path.Combine(t.Backups,"Codex-20251212-112233-123.zip");
        using(var z=ZipFile.Open(old,ZipArchiveMode.Create))z.CreateEntry("sessions/legacy.jsonl");
        Check(t.CheckArchive(new FileInfo(old),noop,none)==1,"legacy ZIP readable");
        var initial=t.Backup(noop,none);
        var first=Directory.GetFiles(blocks);
        var stamp=first.Select(File.GetLastWriteTimeUtc).ToArray();
        Check(first.Length==2&&t.StoredBytes()<65536,"compress 2 MiB repetitive history below 64 KiB");
        Check(initial==t.Backup(noop,none),"unchanged history reuses index");
        for(int i=1;i<=5;i++){
            File.AppendAllText(session,"tail");
            t.Backup(noop,none);
        }
        Check(t.Archives().Length==4&&File.Exists(old),"rotate three independent manifests, keep legacy ZIP");
        Check(Directory.GetFiles(blocks).Length==5 && stamp.SequenceEqual(first.Select(File.GetLastWriteTimeUtc)),"append reuses existing full blocks, unused tails collected");
        foreach(var snap in t.Archives()) Check(t.CheckArchive(snap,noop,none)==1,"each retained snapshot is readable");
        var output=Path.Combine(root,"copy.zip");
        t.Export(t.Archives()[0],output,noop,none);
        using(var zip=ZipFile.OpenRead(output))
        using(var input=new StreamReader(zip.Entries.Single().Open()))
            Check(input.ReadToEnd()==File.ReadAllText(session),"byte-identical standalone export");
        File.Delete(session);
        string alt=Path.Combine(dir,"other.jsonl");
        File.WriteAllText(alt,new string('z',1500000));
        var start=t.StoredBytes();
        t.available=1024;
        try{t.Preflight();throw new Exception();}catch(Notice e){Check(e.Message.Contains("空间不足"),"preflight before closing desktop");}
        t.available=long.MaxValue;
        try{t.Backup(s=>t.available=0,none);throw new Exception();}catch(Notice){}
        Check(t.StoredBytes()==start,"space pressure after writing rolls back");
        t.available=long.MaxValue;
        var cts=new CancellationTokenSource();
        try{t.Backup(s=>cts.Cancel(),cts.Token);throw new Exception();}catch(OperationCanceledException){}
        Check(t.StoredBytes()==start,"cancellation cleans new chunks only");
        bool changed=false;
        try{t.Backup(s=>{if(!changed){File.WriteAllText(session,"race");changed=true;}},none);throw new Exception();}catch(Notice){}
        Check(changed&&t.StoredBytes()==start&&!Directory.GetFiles(t.Backups,"*.part",SearchOption.AllDirectories).Any(),"live mutation rejected without partial data");
        File.WriteAllText(first[0],"broken");
        try{t.CheckArchive(t.Archives()[0],noop,none);throw new Exception();}catch(InvalidDataException){}
        Check(File.Exists(old),"detect corrupt shared block without touching old ZIP");
    }
}
