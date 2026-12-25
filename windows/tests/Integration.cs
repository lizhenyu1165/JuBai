using System;
using System.IO;
using System.Threading;
using System.Reflection;
using System.Linq;
using LocalSwitch;
class Integration {
 static void Main(){
   string path=Path.GetFullPath("integration-"+Guid.NewGuid().ToString("N"));
   string home=Path.Combine(path,"home");Directory.CreateDirectory(home);
   var demo=new Engine(home,path);demo.Setup();
   File.WriteAllText(Path.Combine(path,"demo-marker"),"test");
   File.WriteAllText(demo.Auth,"{\"auth_mode\":\"chatgpt\",\"tokens\":{\"mock\":\"fakeA\"}}");
   File.WriteAllText(Path.Combine(home,"session_index.jsonl"),"thread");
   typeof(Engine).GetField("cli",BindingFlags.NonPublic|BindingFlags.Instance).SetValue(demo,Path.GetFullPath("Fake.exe"));
   demo.Add(CancellationToken.None);
   if(demo.Saved().Single().Email!="b@example.test"||!File.ReadAllText(demo.Auth).Contains("fakeA")||Directory.GetDirectories(path,"login-*").Length>0)throw new Exception();
   Console.WriteLine("PASS isolated browser-login helper, save, cleanup, current account unchanged (mock)");
   File.WriteAllText(Path.Combine(path,"wait"),"wait");
   try{demo.Add(new CancellationTokenSource(750).Token);throw new Exception();}catch(OperationCanceledException){}
   if(Directory.GetDirectories(path,"login-*").Length>0)throw new Exception();
   Console.WriteLine("PASS cancel login helper and remove temporary data (mock)");
 }
}
