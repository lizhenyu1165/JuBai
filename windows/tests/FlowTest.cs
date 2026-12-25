using System;
using LocalSwitch;
using System.Threading;
class Desk:IDesktop{
    public DesktopId now;
    public string who="A",log="";
    public int exits,opens,swaps;
    public bool refuse,stuck,blocked,failOpen;
    public Action after;
    public Desk(bool open){
        if(open)now=new DesktopId{Pid=15,Started=10};
    }
    public DesktopId Snapshot(){if(blocked)throw new Notice("busy");return now;}
    public void Quit(DesktopId d,CancellationToken token){
        if(!d.Same(now)||!d.Open)throw new Exception("wrong process");
        exits++;log+="Q";
        if(refuse)throw new Notice("declined");
        if(!stuck)now=new DesktopId();
        if(after!=null)after();
    }
    public bool Running(){return now.Open||blocked;}
    public bool Opened(){return now.Open;}
    public bool IsAccount(string k){return who==k;}
    public void Launch(){
        log+="L";opens++;if(Running())throw new Exception("duplicate");
        if(failOpen)throw new Exception("cannot start");
        now=new DesktopId{Pid=16,Started=20};
    }
    public void Swap(){
        if(Running())throw new Exception("in use");
        swaps++;log+="S";who="B";
    }
}
class Tests {
    static string Go(Desk d,DesktopId start,bool error=false,Action swap=null,CancellationToken token=default(CancellationToken)){
        try{
            var result=new SwitchFlow(d,0,0).Execute(start,"A","B","Beta",swap??d.Swap,s=>{},token);
            if(error)throw new Exception("unexpected success");
            return result;
        }catch(Notice){if(!error)throw;}
        catch(OperationCanceledException){if(!error)throw;}
        return "";
    }
    static void Check(bool b,string note){if(!b)throw new Exception(note);Console.WriteLine("PASS "+note);}
    static int Main(){
        try{
            var d=new Desk(true);var msg=Go(d,d.now);
            Check(d.log=="QSL"&&d.who=="B"&&msg.Contains("Beta"),"open -> quit once -> switch -> relaunch once");
            d=new Desk(false);msg=Go(d,d.now);Check(d.log=="S"&&!d.Opened()&&msg.Contains("Beta")&&!msg.Contains("打开"),"closed -> switch only with notification");
            d=new Desk(true){refuse=true};Go(d,d.now,true);Check(d.log=="Q"&&d.who=="A"&&d.Opened(),"veto leaves login and app untouched");
            d=new Desk(true){stuck=true};Go(d,d.now,true);Check(d.log=="Q"&&d.who=="A","still running does not switch");
            d=new Desk(true){blocked=true};Go(d,d.now,true);Check(d.log=="","busy external client");
            d=new Desk(true);var before=d.now;d.now.Started++;Go(d,before,true);Check(d.log=="","PID reuse");
            d=new Desk(true);Go(d,new DesktopId(),true);Check(d.log=="","launched during confirmation");
            d=new Desk(false);Go(d,before,true);Check(d.log=="","closed manually during confirmation");
            d=new Desk(true);Go(d,d.now,true,()=>{throw new Notice("rollback");});Check(d.log=="QL"&&d.Opened()&&d.who=="A","restart on confirmed rollback");
            d=new Desk(false);Go(d,d.now,true,()=>{throw new Notice("backup error");});Check(d.log=="","failure stays closed");
            d=new Desk(true);Go(d,d.now,true,()=>{d.who="?";throw new Notice("unknown");});Check(d.log=="Q","unknown identity never relaunched");
            d=new Desk(true);d.who="C";Go(d,d.now,true);Check(d.log=="","identity mismatch before quit");
            d=new Desk(true);var cancel=new CancellationTokenSource();d.after=()=>cancel.Cancel();Go(d,d.now,true,null,cancel.Token);Check(d.log=="QL"&&d.who=="A","cancel after exit restores A");
            d=new Desk(true);Go(d,d.now,true,null,cancel.Token);Check(d.log=="","cancel before quit");
            d=new Desk(true){failOpen=true};msg=Go(d,d.now);Check(d.log=="QSL"&&d.who=="B"&&msg.Contains("未能确认"),"relaunch error is distinct from switch failure");
            d=new Desk(true);msg=Go(d,d.now,false,()=>{d.Swap();d.now=before;});Check(d.log=="QS","no duplicate launch");
            return 0;
        }catch(Exception e){Console.WriteLine(e);return 1;}
    }
}
