using System;
using System.IO;
using System.Threading;
public class FakeCli {
 public static void Main(string[] args){
  string home=Environment.GetEnvironmentVariable("CODEX_HOME");
  if(!File.Exists(Path.Combine(Directory.GetParent(home).FullName,"demo-marker")))Environment.Exit(4);
  if(args[0]=="login"){
   if(File.Exists(Path.Combine(Directory.GetParent(home).FullName,"wait")))Thread.Sleep(30000);
   File.WriteAllText(Path.Combine(home,"auth.json"),"{\"auth_mode\":\"chatgpt\",\"tokens\":{\"mock\":\"fakeB\"}}");
   return;
  }
  string line;
  while((line=Console.ReadLine())!=null){
   if(line.Contains("accountSession/list")){
     string who=File.ReadAllText(Path.Combine(home,"auth.json")).Contains("fakeB")?"b":"a";
     Console.WriteLine("{\"id\":2,\"result\":{\"sessions\":[{\"isActive\":true,\"userId\":\""+who+"\",\"email\":\""+who+"@example.test\",\"selectedWorkspaceAccountId\":\"demo\",\"workspaces\":[]}]}}");
   }else if(line.Contains("clientInfo"))Console.WriteLine("{\"id\":1,\"result\":{}}");
  }
 }
}
