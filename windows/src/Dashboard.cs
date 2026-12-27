using System.Windows.Media.Imaging;
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;
using System.Globalization;
using System.Windows.Input;
namespace LocalSwitch {
partial class Program {
    readonly DispatcherTimer ticker=new DispatcherTimer{Interval=TimeSpan.FromSeconds(6)};
    bool ready;
    string page="Accounts";

    CheckBox Flag(string n){return (CheckBox)w.FindName(n);}
    ProgressBar Bar{get{return (ProgressBar)w.FindName("Progress");}}
    static string Abbr(string s){
        return String.IsNullOrWhiteSpace(s)?"·":StringInfo.GetNextTextElement(s).ToUpperInvariant();
    }
    static string Size(long len){
        return len>=1073741824?(len/1073741824.0).ToString("0.00")+" GB":len>=1048576?(len/1048576.0).ToString("0.0")+" MB":Math.Max(1,Math.Ceiling(len/1024.0))+" KB";
    }
    void Page(string name){
        page=name;
        bool a=name=="Accounts",b=name=="Archives";
        B("Settings").Visibility=a?Visibility.Visible:Visibility.Collapsed;
        B("Accounts").Visibility=a?Visibility.Collapsed:Visibility.Visible;
        ((Grid)w.FindName("AccountPane")).Visibility=a?Visibility.Visible:Visibility.Collapsed;
        ((Grid)w.FindName("ArchivePane")).Visibility=b?Visibility.Visible:Visibility.Collapsed;
        ((ScrollViewer)w.FindName("SettingsPane")).Visibility=a||b?Visibility.Collapsed:Visibility.Visible;
        T("PageTitle").Visibility=a?Visibility.Collapsed:Visibility.Visible;
        T("PageTitle").Text=b?"会话备份":"设置";

    }
    DateTime authStamp;
    void ShowPlan(Profile user){
        string plan=user==null?"":user.Plan;
        T("Hint").Text=plan??"";
        ((Border)w.FindName("PlanBadge")).Visibility=String.IsNullOrWhiteSpace(plan)?Visibility.Collapsed:Visibility.Visible;
    }
    async void RequestPlan(Profile user){
        if(user==null)return;
        string value="";
        try{value=await Task.Run(()=>engine.ReadPlan(user));}catch{}
        if(!Object.ReferenceEquals(user,active)||!w.IsVisible)return;
        user.Plan=value;
        ShowPlan(user);
    }
    void ActivateCheck(){
        if(!ready||busy||!w.IsVisible||!w.IsEnabled)return;
        try{if(authStamp!=File.GetLastWriteTimeUtc(engine.Auth))Reload();}catch{}
    }
    void InitDashboard(){
        B("Settings").Click+=(s,e)=>Page("Settings");
        B("Accounts").Click+=(s,e)=>Page(page=="Archives"?"Settings":"Accounts");
        B("Archives").Click+=(s,e)=>Page("Archives");
        B("SaveLogin").Click+=(s,e)=>SaveLogin();
        foreach(var key in new[]{"CurrentEdit","Portrait"}) B(key).Click+=(s,e)=>{if(active!=null&&!busy)Edit(active);};
        w.Activated+=(s,e)=>ActivateCheck();
        Flag("Grace").Click+=(s,e)=>{
            try{engine.Preferences(engine.Preferences()[0],Flag("Grace").IsChecked==true);Say("偏好设置已保存。");}
            catch(Exception ex){var box=(CheckBox)s;box.IsChecked=box.IsChecked!=true;Say(Explain(ex),true);}
        };
        B("History").ToolTip="在终端中选择本机对话";
        ticker.Tick+=(s,e)=>ActivateCheck();ticker.Start();
        w.Closed+=(s,e)=>ticker.Stop();
        w.PreviewKeyDown+=(s,e)=>{
            if(e.Key==Key.Escape&&stop!=null&&B("Cancel").IsVisible){stop.Cancel();e.Handled=true;}
            if(e.Key==Key.Escape&&!busy&&page!="Accounts"){Page(page=="Archives"?"Settings":"Accounts");e.Handled=true;}
            if(e.Key==Key.F5&&!busy){Reload();e.Handled=true;}
        };
        Page("Accounts");
    }
    string NameOf(Profile x){
        string nick=engine.Label(x.Key);
        return nick!=""?nick:!String.IsNullOrWhiteSpace(x.DisplayName)?x.DisplayName:(x.Email??"无法读取登录");
    }
    static Button Act(string label){
        return new Button{Content=label,VerticalAlignment=VerticalAlignment.Center,Padding=new Thickness(12,8,12,8),FontSize=13};
    }
    static void Right(DockPanel row,Button b){
        DockPanel.SetDock(b,Dock.Right);b.Margin=new Thickness(7,0,0,0);row.Children.Add(b);
    }
    Border Card(DockPanel panel){
        return new Border{Style=(Style)w.Resources["card"],Margin=new Thickness(0,0,0,10),Child=panel};
    }
    static StackPanel Details(string name,string subtitle){
        var group=new StackPanel{VerticalAlignment=VerticalAlignment.Center};
        group.Children.Add(new TextBlock{Text=name,TextTrimming=TextTrimming.CharacterEllipsis,ToolTip=name,FontSize=15,FontWeight=FontWeights.SemiBold});
        group.Children.Add(new TextBlock{Text=subtitle,TextTrimming=TextTrimming.CharacterEllipsis,ToolTip=subtitle,Foreground=Ink("#657B86"),FontSize=12,Margin=new Thickness(0,5,0,0)});
        return group;
    }
    void Draw(List<Profile> saved){
        rows.Children.Clear();
        has=active!=null&&saved.Any(a=>a.Key==active.Key&&a.Email!=null);
        string label=active==null?"未能确认账号":NameOf(active);
        string mail=active==null?"请登录 Codex 后刷新":active.Email;
        if(active!=null&&label==mail){
            int split=mail.IndexOf('@');
            if(split>0)label=mail.Substring(0,split);
        }
        T("Active").Text=label;T("Active").ToolTip=label;
        T("Email").Text=mail;T("Email").ToolTip=mail;
        ShowPlan(active);
        B("Portrait").Content=active==null?null:Avatar(active,62);
        B("Portrait").Visibility=active==null?Visibility.Collapsed:Visibility.Visible;
        B("CurrentEdit").Visibility=active==null?Visibility.Collapsed:Visibility.Visible;
        B("SaveLogin").Visibility=active!=null&&!has?Visibility.Visible:Visibility.Collapsed;
        ((System.Windows.Shapes.Ellipse)w.FindName("LoggedDot")).Fill=Ink(active==null?"#CB8945":"#098E66");
        B("Refresh").ToolTip="刷新（F5） · 上次检查 "+DateTime.Now.ToString("HH:mm");
        foreach(var item in saved){
            if(active!=null&&active.Key==item.Key)continue;
            AccountRow(item);
        }
        T("Other").Text=active==null?"已保存的账号":"其他账号";
        T("EmptyInfo").Text=active==null?"请在 Codex 中登录，然后点击右上角刷新。":"添加另一个账号后，就能在这里切换。";
        ((Border)w.FindName("Empty")).Visibility=rows.Children.Count==0?Visibility.Visible:Visibility.Collapsed;
    }
    void AccountRow(Profile item){
        string label=NameOf(item);
        var row=new DockPanel();
        var manage=Act("详情");manage.Background=Brushes.Transparent;manage.ToolTip="查看完整信息、更换头像或修改备注";
        manage.Click+=(s,e)=>Edit(item);
        var go=Act("切换");go.Style=(Style)w.Resources["primary"];go.Padding=new Thickness(20,9,20,9);go.IsEnabled=item.Email!=null&&active!=null;
        go.ToolTip=item.Email;go.Click+=(s,e)=>SwitchTo(item);
        Right(row,go);
        Right(row,manage);
        var portrait=Avatar(item,48);
        portrait.Margin=new Thickness(0,0,14,0);
        portrait.Cursor=Cursors.Hand;portrait.ToolTip="更换头像或修改备注";portrait.MouseLeftButtonUp+=(s,e)=>Edit(item);
        row.Children.Add(portrait);
        if(item.Email!=null&&label==item.Email&&label.IndexOf('@')>0)label=label.Substring(0,label.IndexOf('@'));
        row.Children.Add(Details(label,item.Email??"无法读取，请重新添加"));
        var card=Card(row);card.Padding=new Thickness(16,14,16,14);
        rows.Children.Add(card);
    }
    ImageSource ReadPortrait(Profile item){
        try{
            var b=engine.Picture(item.Key);if(b==null)return null;
            using(var ms=new MemoryStream(b)){
                BitmapDecoder d=BitmapDecoder.Create(ms,BitmapCreateOptions.PreservePixelFormat,BitmapCacheOption.OnLoad);
                var frame=d.Frames[0];frame.Freeze();return frame;
            }
        }catch{return null;}
    }
    Border Avatar(Profile item,int size){
        string[] hues={"#9E5130","#18538C","#087466","#9E4E73","#865030","#156486"};
        string[] bg={"#FFE9D8","#E0F0FD","#DAF6EE","#FBE7EF","#FFF1DD","#D8F2F6"};
        int n=Convert.ToInt32(item.Key.Substring(0,4),16)%hues.Length;
        var brush=new LinearGradientBrush(((SolidColorBrush)Ink(bg[n])).Color,Color.FromRgb(246,248,254),50);
        var face=new Border{Width=size,Height=size,CornerRadius=new CornerRadius(size/2),Background=brush,BorderThickness=new Thickness(1),BorderBrush=Ink(bg[n]),VerticalAlignment=VerticalAlignment.Center};
        string label=NameOf(item);
        var head=ReadPortrait(item);
        if(head!=null)face.Background=new ImageBrush(head){Stretch=Stretch.UniformToFill};
        else face.Child=new TextBlock{Text=Abbr(label),FontFamily=w.FontFamily,FontSize=size*0.43,FontWeight=FontWeights.Bold,Foreground=Ink(hues[n]),VerticalAlignment=VerticalAlignment.Center,HorizontalAlignment=HorizontalAlignment.Center};
        return face;
    }
    byte[] ChoosePhoto(Window owner){
        var dlg=new Microsoft.Win32.OpenFileDialog{Title="选择本地头像",Filter="图片|*.jpg;*.jpeg;*.png;*.bmp"};
        if(dlg.ShowDialog(owner)!=true)return null;
        if(new FileInfo(dlg.FileName).Length>24*1024*1024)throw new Notice("请选择小于 24 MB 的照片。");
        var pic=new BitmapImage();
        using(var f=File.OpenRead(dlg.FileName)){
            pic.BeginInit();pic.CacheOption=BitmapCacheOption.OnLoad;pic.StreamSource=f;pic.DecodePixelWidth=360;pic.EndInit();pic.Freeze();
        }
        var v=new DrawingVisual();using(var c=v.RenderOpen())c.DrawRectangle(new ImageBrush(pic){Stretch=Stretch.UniformToFill},null,new Rect(0,0,240,240));
        var img=new RenderTargetBitmap(240,240,96,96,PixelFormats.Pbgra32);img.Render(v);
        var enc=new PngBitmapEncoder();enc.Frames.Add(BitmapFrame.Create(img));using(var ms=new MemoryStream()){enc.Save(ms);return ms.ToArray();}
    }
    void Edit(Profile item){
        var d=new Window{Title="账号详情",Owner=w,ShowInTaskbar=false,WindowStartupLocation=WindowStartupLocation.CenterOwner,ResizeMode=ResizeMode.NoResize,Width=472,SizeToContent=SizeToContent.Height,FontFamily=w.FontFamily,FontSize=14,Background=Brushes.White,Foreground=w.Foreground};
        var box=new StackPanel{Margin=new Thickness(25)};
        var top=new StackPanel{Orientation=Orientation.Horizontal};var face=Avatar(item,64);face.Margin=new Thickness(0,0,16,0);top.Children.Add(face);
        var change=Act("选择头像");var clear=Act("恢复默认");clear.Margin=new Thickness(9,0,0,0);
        foreach(var b in new[]{change,clear}){b.Style=(Style)w.Resources[typeof(Button)];top.Children.Add(b);}
        box.Children.Add(top);
        bool picChanged=false;byte[] chosen=null;
        change.Click+=(s,e)=>{
            try{
                var next=ChoosePhoto(d);if(next==null)return;
                using(var ms=new MemoryStream(next)){face.Background=new ImageBrush(BitmapFrame.Create(ms,BitmapCreateOptions.None,BitmapCacheOption.OnLoad));}
                face.Child=null;picChanged=true;chosen=next;
            }catch(Exception ex){MessageBox.Show(d,ex is Notice?ex.Message:"图片无法打开，请选择其他照片。","选择头像");}
        };
        clear.Click+=(s,e)=>{picChanged=true;chosen=null;face.Background=Ink("#E2F5EF");face.Child=new TextBlock{Text=Abbr(NameOf(item)),HorizontalAlignment=HorizontalAlignment.Center,VerticalAlignment=VerticalAlignment.Center,FontSize=24};};
        var stamp=engine.SavedAt(item.Key);
        var info=new List<string>{"邮箱    "+(item.Email??"无法读取"),"登录记录    "+(stamp.HasValue?stamp.Value.ToString("yyyy/MM/dd HH:mm:ss")+" 保存":"尚未保存")};
        if(!String.IsNullOrWhiteSpace(item.DisplayName))info.Add("名称    "+item.DisplayName);
        if(!String.IsNullOrWhiteSpace(item.Workspace))info.Add("工作区    "+item.Workspace);
        if(!String.IsNullOrWhiteSpace(item.Plan))info.Add("套餐    "+item.Plan);
        box.Children.Add(new TextBox{Text=String.Join(Environment.NewLine,info),IsReadOnly=true,TextWrapping=TextWrapping.Wrap,BorderThickness=new Thickness(0),Background=Ink("#F4F7F9"),Padding=new Thickness(12),Margin=new Thickness(0,18,0,15)});
        box.Children.Add(new TextBlock{Text="本机备注",FontWeight=FontWeights.SemiBold});
        var field=new TextBox{Text=engine.Label(item.Key),MaxLength=24,Padding=new Thickness(9),Margin=new Thickness(0,8,0,7),BorderBrush=Ink("#92BEB8")};box.Children.Add(field);
        box.Children.Add(new TextBlock{Text="头像和备注只在本机显示，不更改官方账号。",Foreground=Ink("#617884"),FontSize=12});
        var buttons=new DockPanel{Margin=new Thickness(0,20,0,0)};
        var ok=Act("保存");ok.IsDefault=true;ok.Style=(Style)w.Resources["primary"];ok.Click+=(s,e)=>d.DialogResult=true;Right(buttons,ok);
        var cancel=Act("取消");cancel.IsCancel=true;cancel.Style=(Style)w.Resources[typeof(Button)];Right(buttons,cancel);
        bool remove=false;
        if(stamp.HasValue){
            var del=Act("移除登录记录");del.Style=(Style)w.Resources[typeof(Button)];del.Foreground=Ink("#B04133");del.Background=Brushes.Transparent;del.HorizontalAlignment=HorizontalAlignment.Left;
            del.Click+=(s,e)=>{remove=true;d.DialogResult=false;};buttons.Children.Add(del);
        }
        box.Children.Add(buttons);d.MaxHeight=SystemParameters.WorkArea.Height;d.Content=new ScrollViewer{Content=box,VerticalScrollBarVisibility=ScrollBarVisibility.Auto};
        if(d.ShowDialog()==true)try{
            if(picChanged)engine.Picture(item.Key,chosen);
            engine.Rename(item.Key,field.Text);Draw(engine.Saved());Say("已保存头像和备注。");
        }catch(Exception ex){Say(Explain(ex),true);}
        else if(remove)Remove(item);
    }

    void DrawBackups(){
        var files=engine.Archives();
        T("LastArchive").Text=files.Length==0?"自动压缩增量备份，保留最近 3 次变化。":"最近备份  "+files[0].LastWriteTime.ToString("MM/dd HH:mm");
        var list=(StackPanel)w.FindName("ArchivesList");list.Children.Clear();
        T("Total").Text=files.Length==0?"还没有本地备份":files.Length+" 份备份   ·   "+Size(engine.StoredBytes());
        if(files.Length==0)list.Children.Add(Details("首次切换前会自动备份","也可以完全退出 ChatGPT 和 Codex 后，点击「立即备份」。"));
        foreach(var f in files){
            var row=new DockPanel();
            var test=Act("检查可读性");Right(row,test);
            test.Click+=(s,e)=>Run("正在打开备份…",async token=>{
                int count=await Task.Run(()=>engine.CheckArchive(f,Update,token));
                return "检查完成，已成功读取 "+count+" 个文件。未修改任何会话。";
            },true);
            if(f.Extension==".jb3"){
                var export=Act("导出 ZIP");Right(row,export);
                export.Click+=(s,e)=>{
                    var dialog=new Microsoft.Win32.SaveFileDialog{Filter="ZIP 压缩包|*.zip",FileName="JuBai-"+f.LastWriteTime.ToString("yyyyMMdd-HHmmss")+".zip",Title="导出未加密的会话副本，请选择新文件"};
                    if(dialog.ShowDialog(w)!=true)return;
                    string path=dialog.FileName;
                    if(File.Exists(path)){Say("请使用新的文件名，已有文件不会被覆盖。",true);return;}
                    Run("正在导出…",async token=>{
                        await Task.Run(()=>engine.Export(f,path,Update,token));
                        return "已导出独立 ZIP。文件未加密，请妥善保管。";
                    },true);
                };
            }
            var folder=Act("定位");Right(row,folder);folder.Click+=(s,e)=>{
                try{Engine.PlainPath(f.FullName);Process.Start(new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"explorer.exe"),"/select,\""+f.FullName+"\""){UseShellExecute=false});}
                catch(Exception ex){Say(Explain(ex),true);}
            };
            row.Children.Add(Details(f.LastWriteTime.ToString("yyyy.MM.dd    HH:mm:ss")+(f==files[0]?"     最新":""),f.Extension==".jb3"?"增量快照 · 共享压缩分块":"旧版 ZIP · "+Size(f.Length)));
            list.Children.Add(Card(row));
        }
    }
}
}
