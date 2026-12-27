using System;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Collections.Generic;
using System.Threading;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace LocalSwitch {
public partial class Engine {
    const int BlockSize = 1024*1024;
    const int IndexLimit = 64*1024*1024;
    const string FullDisk = "备份磁盘空间不足，未切换。请腾出空间后重试，保留会话和原备份。";
    string Blocks { get { return Path.Combine(Backups,"Blocks-v3"); } }
    string BlockPath(string id){ return Path.Combine(Blocks,id+".gz"); }
    static readonly Regex BlockId = new Regex(@"\A[a-f0-9]{64}\z");
    static readonly Regex IndexName = new Regex(@"\ACodex-[0-9]{8}-[0-9]{6}-[0-9]{3}-[a-f0-9]{32}\.jb3\z");
    static readonly Regex OldName = new Regex(@"\ACodex-[0-9]{8}-[0-9]{6}-[0-9]{3}\.zip\z");

    public sealed class Stamp {
        public long Size,Write,Created;
        public static Stamp Read(string path){
            PlainPath(path);
            var f=new FileInfo(path);
            return new Stamp{Size=f.Length,Write=f.LastWriteTimeUtc.Ticks,Created=f.CreationTimeUtc.Ticks};
        }
        public bool Same(Stamp s){return s!=null && Size==s.Size && Write==s.Write && Created==s.Created;}
    }
    public sealed class Record {
        public string Name;
        public Stamp Tag;
        public List<string> Ids = new List<string>();
    }
    public sealed class Snapshot {
        public List<Record> Items = new List<Record>();
        public Dictionary<string,Stamp> Objects = new Dictionary<string,Stamp>();
    }
    static string Digest(byte[] bytes,int count){
        using(var hash=SHA256.Create())
            return BitConverter.ToString(hash.ComputeHash(bytes,0,count)).Replace("-","").ToLowerInvariant();
    }
    static bool Allowed(string name){
        if(String.IsNullOrEmpty(name)||name.Contains("\\")||name.Contains(":")||name.Split('/').Any(s=>s==""||s==".."||s=="."))return false;
        if(name.StartsWith("sessions/",StringComparison.Ordinal)||name.StartsWith("archived_sessions/",StringComparison.Ordinal))
            return name.EndsWith(".jsonl",StringComparison.Ordinal)||name.EndsWith(".zst",StringComparison.Ordinal);
        return Regex.IsMatch(name,@"\A(?:(?:session_index|history)\.jsonl|\.codex-global-state\.json|(?:\.codex-global-state|(?:state|thread_history|turn_metadata|goals)_[^/]*)\.sqlite(?:-wal)?)\z");
    }
    Snapshot ReadIndex(string path){
        var info=Stamp.Read(path);
        if(info.Size<=64 || info.Size>IndexLimit)throw new InvalidDataException();
        var bytes=File.ReadAllBytes(path);
        int length=bytes.Length-64;
        if(length<1 || Utf8.GetString(bytes,length,64)!=Digest(bytes,length))throw new InvalidDataException();
        var snap=new JavaScriptSerializer{MaxJsonLength=IndexLimit}.Deserialize<Snapshot>(Utf8.GetString(bytes,0,length));
        if(snap==null||snap.Items==null||snap.Objects==null||snap.Items.Count==0)throw new InvalidDataException();
        var names=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var used=new HashSet<string>();
        foreach(var r in snap.Items){
            if(r==null||!Allowed(r.Name)||!names.Add(r.Name)||r.Tag==null||r.Tag.Size<0||r.Ids==null ||
               r.Ids.Count!=r.Tag.Size/BlockSize+(r.Tag.Size%BlockSize==0?0:1))throw new InvalidDataException();
            foreach(string id in r.Ids){
                if(id==null||!BlockId.IsMatch(id)||!snap.Objects.ContainsKey(id)||snap.Objects[id]==null)throw new InvalidDataException();
                used.Add(id);
            }
        }
        if(used.Count!=snap.Objects.Count)throw new InvalidDataException();
        return snap;
    }
    public FileInfo[] Archives(){
        PlainPath(Backups);
        return Directory.GetFiles(Backups,"Codex-*").Select(f=>new FileInfo(f))
            .Where(f=>IndexName.IsMatch(f.Name)||OldName.IsMatch(f.Name))
            .OrderByDescending(f=>f.LastWriteTimeUtc).ThenByDescending(f=>f.Name).ToArray();
    }
    public long StoredBytes(){
        long total=Archives().Sum(f=>f.Length);
        if(Directory.Exists(Blocks)){
            PlainPath(Blocks);
            total+=new DirectoryInfo(Blocks).EnumerateFiles("*.gz").Where(f=>BlockId.IsMatch(Path.GetFileNameWithoutExtension(f.Name))).Sum(f=>f.Length);
        }
        return total;
    }
    protected virtual long FreeSpace(){return new DriveInfo(Path.GetPathRoot(Backups)).AvailableFreeSpace;}
    public void Preflight(){
        PlainPath(Backups);
        if(FreeSpace()<256L*1024*1024)throw new Notice(FullDisk);
    }
    static void ReadExact(Stream source,byte[] buf,int n){
        int offset=0;
        while(offset<n){
            int got=source.Read(buf,offset,n-offset);
            if(got<=0)throw new InvalidDataException();
            offset+=got;
        }
    }
    static void Decode(string path,string id,int count,byte[] buf){
        var info=Stamp.Read(path);
        if(info.Size==0||info.Size>BlockSize+65536)throw new InvalidDataException();
        using(var input=File.OpenRead(path))
        using(var gzip=new GZipStream(input,CompressionMode.Decompress)){
            ReadExact(gzip,buf,count);
            if(gzip.ReadByte()!=-1||Digest(buf,count)!=id)throw new InvalidDataException();
        }
    }
    // Decode in manifest order. Optional export always goes to a new, independent ZIP.
    int Replay(FileInfo file,Action<string> status,CancellationToken token,ZipArchive export){
        PlainPath(Blocks);
        var snap=ReadIndex(file.FullName);
        var buf=new byte[BlockSize];
        long total=snap.Items.Sum(r=>r.Tag.Size),done=0;
        int previous=-1;
        foreach(var r in snap.Items){
            token.ThrowIfCancellationRequested();
            long left=r.Tag.Size;
            using(var dest=export==null ? Stream.Null : export.CreateEntry(r.Name,CompressionLevel.Optimal).Open()){
                foreach(var id in r.Ids){
                    token.ThrowIfCancellationRequested();
                    int count=(int)Math.Min(left,BlockSize);
                    Decode(BlockPath(id),id,count,buf);
                    dest.Write(buf,0,count);
                    left-=count; done+=count;
                    int pct=(int)(100*done/Math.Max(1,total));
                    if(pct!=previous){status((export==null?"正在校验全部分块   ":"正在导出 ZIP   ")+pct+"%");previous=pct;}
                }
            }
        }
        return snap.Items.Count;
    }
    public void Export(FileInfo file,string target,Action<string> status,CancellationToken token){
        if(!IndexName.IsMatch(file.Name)||!Archives().Any(f=>f.FullName==file.FullName))throw new InvalidDataException();
        string tmp=target+"."+Guid.NewGuid().ToString("N")+".part";
        try{
            using(var zip=ZipFile.Open(tmp,ZipArchiveMode.Create)) Replay(file,status,token,zip);
            token.ThrowIfCancellationRequested();
            File.Move(tmp,target);
        }finally{if(File.Exists(tmp))File.Delete(tmp);}
    }
    public string Backup(Action<string> status,CancellationToken cancel){
        cancel.ThrowIfCancellationRequested();EnsureIdle();PlainPath(Home);Preflight();
        try{
            using(var lease=new FileStream(Path.Combine(Backups,".write-lock"),FileMode.OpenOrCreate,
                FileAccess.ReadWrite,FileShare.None,1,FileOptions.DeleteOnClose))
                return SaveSnapshot(status,cancel);
        }catch(IOException ex){
            if((ex.HResult&65535)==112 || (ex.HResult&65535)==39)throw new Notice(FullDisk);
            throw;
        }
    }
    List<Record> Catalog(){
        return Files().Distinct().OrderBy(p=>p,StringComparer.Ordinal)
            .Select(p=>new Record{Name=p.Substring(Home.Length+1).Replace('\\','/'),Tag=Stamp.Read(p)}).ToList();
    }
    bool Reuse(string id,Snapshot prior,Snapshot next){
        if(next.Objects.ContainsKey(id))return true;
        Stamp known;
        if(prior==null||!prior.Objects.TryGetValue(id,out known))return false;
        string path=BlockPath(id);
        if(!File.Exists(path)||!known.Same(Stamp.Read(path)))throw new InvalidDataException();
        next.Objects.Add(id,known);
        return true;
    }
    void StoreBlock(string id,byte[] bytes,int count,byte[] scratch,List<string> created){
        string path=BlockPath(id);
        if(File.Exists(path)){Decode(path,id,count,scratch);return;}
        if(created.Count%16==0)Preflight();
        string tmp=Path.Combine(Blocks,Guid.NewGuid().ToString("N")+".part");
        try{
            using(var stream=new FileStream(tmp,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
                using(var gzip=new GZipStream(stream,CompressionLevel.Optimal,true))gzip.Write(bytes,0,count);
                stream.Flush(true);
            }
            Decode(tmp,id,count,scratch);
            File.Move(tmp,path);
            created.Add(path);
        }finally{if(File.Exists(tmp))File.Delete(tmp);}
    }
    string SaveSnapshot(Action<string> status,CancellationToken cancel){
        PrivateDir(Blocks);
        var older=Archives().Where(f=>IndexName.IsMatch(f.Name)).ToArray();
        Snapshot prior=older.Length==0 ? null : ReadIndex(older[0].FullName);
        var previous=prior==null ? new Dictionary<string,Record>() : prior.Items.ToDictionary(r=>r.Name);
        var next=new Snapshot{Items=Catalog()};
        if(next.Items.Count==0)throw new Notice("没有找到会话数据，请确认 Codex 数据目录。");
        long total=next.Items.Sum(r=>r.Tag.Size),done=0;
        int prev=-1;
        Action<long> advance=delta=>{
            done+=delta;
            int pct=(int)(100*done/Math.Max(1,total));
            if(prev!=pct){status("正在处理压缩增量备份   "+pct+"%");prev=pct;}
        };
        var buf=new byte[BlockSize];var scratch=new byte[BlockSize];
        var created=new List<string>();
        bool committed=false,unchanged=previous.Count==next.Items.Count;
        string final=Path.Combine(Backups,"Codex-"+DateTime.Now.ToString("yyyyMMdd-HHmmss-fff")+"-"+Guid.NewGuid().ToString("N")+".jb3");
        string tmp=final+".part";
        try{
            foreach(var r in next.Items){
                cancel.ThrowIfCancellationRequested();
                Record old;
                if(previous.TryGetValue(r.Name,out old)&&r.Tag.Same(old.Tag)){
                    foreach(var id in old.Ids)if(!Reuse(id,prior,next))throw new InvalidDataException();
                    r.Ids=old.Ids;
                    advance(r.Tag.Size);
                    continue;
                }
                unchanged=false;
                string path=Path.Combine(Home,r.Name);
                PlainPath(path);
                using(var input=File.OpenRead(path)){
                    long left=r.Tag.Size;
                    while(left>0){
                        cancel.ThrowIfCancellationRequested();
                        int n=(int)Math.Min(BlockSize,left);
                        ReadExact(input,buf,n);
                        string id=Digest(buf,n);
                        if(!Reuse(id,prior,next)){
                            StoreBlock(id,buf,n,scratch,created);
                            next.Objects.Add(id,Stamp.Read(BlockPath(id)));
                        }
                        r.Ids.Add(id);
                        left-=n;advance(n);
                    }
                }
            }
            if(!unchanged){
                Preflight();
                byte[] data=Utf8.GetBytes(new JavaScriptSerializer{MaxJsonLength=IndexLimit}.Serialize(next));
                using(var file=new FileStream(tmp,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
                    file.Write(data,0,data.Length);
                    file.Write(Utf8.GetBytes(Digest(data,data.Length)),0,64);
                    file.Flush(true);
                }
                ReadIndex(tmp);
            }
            cancel.ThrowIfCancellationRequested();EnsureIdle();
            foreach(var part in next.Objects){
                if(!part.Value.Same(Stamp.Read(BlockPath(part.Key))))throw new InvalidDataException();
            }
            var after=Catalog();
            if(after.Count!=next.Items.Count||after.Where((r,i)=>r.Name!=next.Items[i].Name||!r.Tag.Same(next.Items[i].Tag)).Any())
                throw new Notice("备份期间会话数据有更新，请完全退出 Codex 后重试。");
            cancel.ThrowIfCancellationRequested();EnsureIdle();
            if(unchanged)return older[0].FullName;
            File.Move(tmp,final);
            committed=true;
            // Never prune on a partial index read, or undo a completed publication.
            try{Prune(older,next);}catch(IOException){}catch(InvalidDataException){}catch(UnauthorizedAccessException){}catch(Notice){}
            return final;
        }finally{
            if(!committed){
                foreach(string path in created)try{File.Delete(path);}catch(IOException){}catch(UnauthorizedAccessException){}
                if(File.Exists(tmp))File.Delete(tmp);
            }
        }
    }
    void Prune(FileInfo[] older,Snapshot latest){
        var keep=new HashSet<string>(latest.Objects.Keys);
        foreach(var f in older.Take(2))keep.UnionWith(ReadIndex(f.FullName).Objects.Keys);
        foreach(var f in older.Skip(2)){PlainPath(f.FullName);File.Delete(f.FullName);}
        PlainPath(Blocks);
        foreach(string path in Directory.GetFiles(Blocks,"*.gz")){
            string id=Path.GetFileNameWithoutExtension(path);
            if(BlockId.IsMatch(id)&&Path.GetFileName(path)==id+".gz"&&!keep.Contains(id)){
                PlainPath(path);File.Delete(path);
            }
        }
    }
}
}
