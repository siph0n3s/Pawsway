using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

sealed partial class Pawsway
{
    enum Cue { None, Writing, Away, Welcome, Music, Tired, Download, Charging, Bedtime, Birthday }
    enum Option { Typing, Absence, Music, Power, Downloads, Night, Games, Fullscreen }
    readonly bool[] enabled = new bool[8];
    bool On(Option option) { return enabled[(int)option]; }
    readonly DispatcherTimer eventTimer = new DispatcherTimer { Interval=TimeSpan.FromSeconds(1) };
    bool autoHidden, sampling;
    int generation, birthday, greeted;
    Cue cue;
    bool? quietLeft;
    readonly Image accessory = new Image { IsHitTestVisible=false };
    readonly BitmapSource[] accessories = new BitmapSource[4];

    struct Sample {
        public double Idle;
        public bool Typing, Music, Download, Late, Birthday;
        public bool? Plugged;
        public int? Charge;
    }

    sealed class EventPolicy {
        bool away, low;
        bool? plugged;
        int writing, pause;
        Cue pulse;
        double until;
        public Cue Choose(Sample input,double now)
        {
            if (input.Typing) { writing = Math.Min(10,writing+1); pause = 0; }
            else if (++pause >= 4) writing = 0;
            bool returned = away && input.Idle < 300;
            away = input.Idle >= 300;
            bool charging = plugged == false && input.Plugged == true;
            plugged = input.Plugged;
            bool drained = plugged == false && (input.Charge ?? 100) <= 20;
            bool warn = drained && !low;
            if (drained || plugged == true || (input.Charge ?? 0)>23) low = drained;
            if (away) { pulse = Cue.None; return input.Late ? Cue.Bedtime : Cue.Away; }
            if (now >= until) pulse = Cue.None;
            if (input.Birthday) { pulse = Cue.Birthday; until = now+9; }
            else if (pulse != Cue.Birthday) {
                if (returned || charging) { pulse = returned ? Cue.Welcome : Cue.Charging; until = now+5; }
                else if (warn) { pulse = Cue.Tired; until = now+7; }
            }
            if (pulse != Cue.None) return pulse;
            if (input.Late) return Cue.Bedtime;
            if (writing >= 10) return Cue.Writing;
            if (input.Download) return Cue.Download;
            return input.Music ? Cue.Music : Cue.None;
        }
    }

    static void CheckEvents()
    {
        if (!InSleepHours(1380,1380,360) || !InSleepHours(359,1380,360) || InSleepHours(360,1380,360)
            || InSleepHours(1379,1380,360) || !InSleepHours(615,600,660))
            throw new InvalidOperationException("Sleep schedule");
        var test = new EventPolicy();
        var input = new Sample { Music=true, Typing=true };
        Action<int,Cue> expect = delegate(int second,Cue expected) {
            if (test.Choose(input,second)!=expected)
                throw new InvalidOperationException("Unexpected system reaction at second "+second);
        };
        for (int i=1; i<10; i++) expect(i,Cue.Music);
        expect(10,Cue.Writing);
        input.Typing = false;
        for (int i=11; i<14; i++) expect(i,Cue.Writing);
        input.Download = true;
        expect(14,Cue.Download);
        input.Download = false;
        expect(15,Cue.Music);
        input.Music = false;
        expect(16,Cue.None);
        input.Idle = 300;
        expect(316,Cue.Away);
        input.Idle = 0;
        expect(317,Cue.Welcome);
        expect(322,Cue.None);
        input.Plugged = false;
        input.Charge = 20;
        expect(323,Cue.Tired);
        expect(330,Cue.None);
        input.Plugged = true;
        expect(331,Cue.Charging);
        input.Late = true;
        expect(336,Cue.Bedtime);
        input.Birthday = true;
        expect(337,Cue.Birthday);
        input.Birthday = false;
        expect(345,Cue.Birthday);
        expect(346,Cue.Bedtime);
    }

    EventPolicy policy = new EventPolicy();
    struct LastInput { public uint Size, Time; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LastInput value);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd,out int id);
    [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int state);
    [DllImport("shell32.dll")] static extern int SHGetKnownFolderPath(ref Guid folder,uint flags,IntPtr token,out IntPtr path);
    uint? lastInput;
    System.Drawing.Point lastPointer;

    bool ShouldHide()
    {
        int state;
        if (On(Option.Games) && SHQueryUserNotificationState(out state)==0 && state==3) return true;
        if (!On(Option.Games) && !On(Option.Fullscreen)) return false;
        IntPtr hwnd = GetForegroundWindow();
        if (hwnd==IntPtr.Zero || hwnd==handle || hwnd==GetShellWindow() || IsIconic(hwnd)) return false;
        Box r;
        if (DwmGetWindowAttribute(hwnd,9,out r,16)!=0) return false;
        var screen = Forms.Screen.FromHandle(hwnd).Bounds;
        if (r.Left>screen.Left+2 || r.Top>screen.Top+2 || r.Right<screen.Right-2 || r.Bottom<screen.Bottom-2) return false;
        if (On(Option.Fullscreen)) return true;
        int id;
        GetWindowThreadProcessId(hwnd,out id);
        try {
            using (var process = Process.GetProcessById(id)) {
                string path = process.MainModule.FileName.ToLowerInvariant();
                return path.Contains(@"\steamapps\") || path.Contains(@"\epic games\") ||
                       path.Contains(@"\xboxgames\") || path.Contains(@"\games\");
            }
        } catch (Exception) { return false; }
    }

    static bool Downloading()
    {
        Guid folder = new Guid("374DE290-123F-4565-9164-39C4925E467B");
        IntPtr path;
        if (SHGetKnownFolderPath(ref folder,0,IntPtr.Zero,out path)!=0) return false;
        try {
            string root = Marshal.PtrToStringUni(path);
            DateTime limit = DateTime.UtcNow.AddMinutes(-2);
            foreach (string file in Directory.EnumerateFileSystemEntries(root)) {
                switch (Path.GetExtension(file).ToLowerInvariant()) {
                    case ".crdownload": case ".part": case ".download": case ".opdownload":
                        if (File.GetLastWriteTimeUtc(file)>limit) return true;
                        break;
                }
            }
        } catch (IOException) { }
        catch (UnauthorizedAccessException) { }
        finally { Marshal.FreeCoTaskMem(path); }
        return false;
    }

    // Use the .NET Framework WinRT projection without requiring a Windows SDK
    // at build time. Read playback state/type only, never track metadata.
    sealed class MediaSession {
        static Type FindApi() { return Type.GetType("Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType=WindowsRuntime",false); }
        Type api;
        object request, manager;
        double retry;
        public bool Playing(double now)
        {
            if (now<retry) return false;
            try {
                if (api == null) api = FindApi();
                if (api == null) { retry = double.PositiveInfinity; return false; }
                if (manager == null) {
                    var method = api.GetMethod("RequestAsync");
                    if (request == null) { request = method.Invoke(null,null); return false; }
                    manager = method.ReturnType.GetMethod("GetResults").Invoke(request,null);
                    request = null;
                }
                var current = api.GetMethod("GetCurrentSession");
                object session = current.Invoke(manager,null);
                if (session == null) return false;
                var query = current.ReturnType.GetMethod("GetPlaybackInfo");
                object info = query.Invoke(session,null);
                if (info == null || query.ReturnType.GetProperty("PlaybackStatus").GetValue(info,null).ToString()!="Playing")
                    return false;
                object type = query.ReturnType.GetProperty("PlaybackType").GetValue(info,null);
                if (type != null) return type.ToString()=="Music";
                string player = (string)current.ReturnType.GetProperty("SourceAppUserModelId").GetValue(session,null);
                string id = (player ?? "").ToLowerInvariant();
                return id.Contains("spotify") || id.Contains("applemusic") || id.Contains("zunemusic");
            } catch (Exception) {
                request = manager = null;
                retry = now+15;
                return false;
            }
        }
    }
    MediaSession media;

    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr window,uint command);

    void RaisePet()
    {
        if (!alwaysOnTop || !active || !IsVisible || handle==IntPtr.Zero || menu.Visible ||
            Forms.Form.ActiveForm!=null) return;
        const uint GW_HWNDPREV = 3;
        if (GetWindow(handle,GW_HWNDPREV)==IntPtr.Zero && (GetWindowLong(handle,-20)&8)!=0) return;
        // Refresh the topmost band without activating, moving or resizing the pet.
        const uint noSize=1, noMove=2, noActivate=0x10, noOwnerOrder=0x200;
        SetWindowPos(handle,new IntPtr(-1),0,0,0,0,noSize|noMove|noActivate|noOwnerOrder);
    }

    bool UpdateVisibility()
    {
        if (!eventTimer.IsEnabled) return false;
        if (!alwaysOnTop && mode!=Mode.Grabbed && ShouldHide()) {
            if (!autoHidden) { autoHidden = true; HidePet(); }
            return false;
        }
        if (autoHidden) { autoHidden = false; StartPet(); }
        else RaisePet();
        return true;
    }

    async void PollEvents()
    {
        if (sampling) return;
        sampling = true;
        int token = generation;
        try {
            if (!UpdateVisibility()) return;
            DateTime date = DateTime.Now;
            double now = clock.Elapsed.TotalSeconds;
            var input = new Sample {
                Late=On(Option.Night) && InSleepHours(date.Hour*60+date.Minute,sleepStart,sleepEnd),
                Birthday=birthday==date.Month*100+date.Day && greeted!=date.Year
            };
            var lastEvent = new LastInput { Size=8 };
            if ((On(Option.Typing) || On(Option.Absence)) && GetLastInputInfo(ref lastEvent)) {
                var pointer = Forms.Cursor.Position;
                if (On(Option.Absence)) input.Idle = unchecked((uint)Environment.TickCount-lastEvent.Time)/1000.0;
                // Activity with a stationary pointer approximates typing. No key hook.
                input.Typing = On(Option.Typing) && lastInput.HasValue && lastEvent.Time!=lastInput && pointer==lastPointer;
                lastInput = lastEvent.Time;
                lastPointer = pointer;
            }
            if (On(Option.Power)) {
                var power = Forms.SystemInformation.PowerStatus;
                if (power.BatteryChargeStatus!=Forms.BatteryChargeStatus.Unknown &&
                    (power.BatteryChargeStatus & Forms.BatteryChargeStatus.NoSystemBattery)==0 &&
                    power.PowerLineStatus!=Forms.PowerLineStatus.Unknown) {
                    input.Plugged = power.PowerLineStatus==Forms.PowerLineStatus.Online;
                    input.Charge = (int)Math.Round(power.BatteryLifePercent*100);
                }
            }
            bool music = On(Option.Music), downloads = On(Option.Downloads);
            if (music || downloads) {
                await Task.Run(delegate {
                    if (music) {
                        if (media==null) media = new MediaSession();
                        input.Music = media.Playing(now);
                    }
                    if (downloads) input.Download = Downloading();
                });
            }
            if (token!=generation || !eventTimer.IsEnabled || !active) return;
            night = input.Late;
            Respond(policy.Choose(input,now));
            if (cue==Cue.Birthday && greeted!=date.Year) {
                greeted = date.Year;
                Registry.SetValue(Key,"Greeted",greeted);
            }
        } catch (Exception ex) { Log(ex.Message); }
        finally { sampling = false; }
    }

    void Respond(Cue next)
    {
        if (cue==next || mode==Mode.Grabbed || expectedCursor.HasValue || manual || released || requested || userTrip || intro) return;
        ResetPlan();
        cue = next;
        previousCursor = null;
        remaining = 4;
        switch (cue) {
            case Cue.Away: case Cue.Bedtime: case Cue.Tired: mode = Mode.Sleep; break;
            case Cue.Download: case Cue.Writing: mode = Mode.Sit; break;
            case Cue.Music: MusicStep(true); break;
            case Cue.Birthday: mode = Mode.Dance; break;
            case Cue.Welcome: case Cue.Charging:
                reaction = Reaction.Joy; mode = Mode.Idle;
                remaining = poses[(int)Reaction.Joy,0].Duration;
                mood = Math.Min(100,mood+10);
                break;
            default: mode = Mode.Idle; remaining = 1.2; break;
        }
        accessory.RenderTransform = cue==Cue.Bedtime ? facing : null;
        if (cue==Cue.Bedtime) accessory.Source = accessories[femme ? 1 : 0];
        if (cue==Cue.Birthday) accessory.Source = accessories[3];
        if (cue==Cue.Tired) accessory.Source = accessories[2];
        if (cue==Cue.Writing) ClickThrough(true);
        Schedule();
    }

    void ClickThrough(bool value)
    {
        if (handle==IntPtr.Zero) return;
        int flags = GetWindowLong(handle,-20);
        SetWindowLong(handle,-20,value ? flags|0x20 : flags & ~0x20);
    }

    int sinceListen, sinceRest, sinceDance;
    void MusicStep(bool first)
    {
        if (first) { sinceListen = sinceRest = sinceDance = 0; mode = Mode.Idle; }
        bool listened = reaction==Reaction.Listen;
        bool danced = mode==Mode.Dance;
        bool tired = energy<34;
        double chance = profile.Rhythm*(mood+energy)/150;
        reaction = null;
        sitTime = 0;
        stretch.ScaleX = stretch.ScaleY = 1;
        shift.X = shift.Y = sway.Angle = 0;
        sinceListen++; sinceRest++; sinceDance++;
        if (!tired && !danced && sinceRest<4 && sinceListen<4 &&
            (first || sinceDance>=3 || random.NextDouble()<chance)) {
            sinceDance = 0;
            mode = Mode.Dance;
            remaining = random.Next(2,6)*2;
            boredom = Math.Max(0,boredom-20);
        } else if (!listened && sinceRest<4 && (sinceListen>=4 || mode==Mode.Sit || (!tired && random.Next(2)==0))) {
            sinceListen = 0;
            mode = Mode.Idle;
            reaction = Reaction.Listen;
            remaining = poses[(int)Reaction.Listen,0].Duration;
        } else {
            sinceRest = 0;
            mode = Mode.Sit;
            remaining = 4+random.NextDouble()*6+(tired ? 5 : 0);
        }
    }

    void CheckMusic()
    {
        foreach (Profile personality in profiles) {
            profile = personality;
            energy = 75;
            bool danced = false, listened = false, rested = false;
            for (int i=0; i<10; i++) {
                MusicStep(i==0);
                danced |= mode==Mode.Dance;
                listened |= reaction==Reaction.Listen;
                rested |= mode==Mode.Sit;
            }
            if (!danced || !listened || !rested) throw new InvalidOperationException("Music sequence");
            energy = 15;
            MusicStep(true);
            if (mode!=Mode.Sit) throw new InvalidOperationException("Low energy");
        }
    }

    void AdvanceEvent(double dt,Rect area,double right,double bottom,Point cursor)
    {
        if (cue==Cue.Music) {
            remaining -= dt;
            if (mode==Mode.Sit) energy = Math.Min(100,energy+dt*1.4);
            if (remaining<=0) MusicStep(false);
            else if (reaction==Reaction.Listen) AnimateReaction(area,right);
        } else if (cue==Cue.Writing) {
            if (!quietLeft.HasValue) quietLeft = cursor.X>=area.Left+area.Width/2;
            Vector delta = new Point(quietLeft.Value ? area.Left : right,bottom)-new Point(px,py);
            if (delta.Length>1) {
                mode = Mode.Run;
                facing.ScaleX = delta.X<0 ? -1 : 1;
                double step = Stride(dt,delta.Length,TravelSpeed);
                phase += step/Span*12;
                px += delta.X/delta.Length*step;
                py += delta.Y/delta.Length*step;
            } else if (mode!=Mode.Sit) { mode = Mode.Sit; sitTime = 0; }
        } else if (reaction==Reaction.Joy) {
            remaining -= dt;
            if (remaining>0) AnimateReaction(area,right);
            else { reaction = null; mode = Mode.Dance; remaining = 4; sway.Angle = shift.Y = 0; stretch.ScaleX = stretch.ScaleY = 1; }
        } else if (mode==Mode.Dance) {
            remaining -= dt;
            if (remaining<=0) remaining += 4;
        }
    }

    void LoadAccessories()
    {
        using (var stream = typeof(Pawsway).Assembly.GetManifestResourceStream("EventArt.png")) {
            var strip = new PngBitmapDecoder(stream,BitmapCreateOptions.None,BitmapCacheOption.OnLoad).Frames[0];
            for (int i=0; i<accessories.Length; i++) {
                var img = new CroppedBitmap(strip,new Int32Rect(i*240,0,240,240));
                img.Freeze();
                accessories[i] = img;
            }
        }
        accessory.RenderTransformOrigin = new Point(.5,.5);
        viewport.Children.Add(accessory);
    }

    void ResetEvents()
    {
        generation++;
        lastInput = null;
        policy = new EventPolicy();
    }

    void EventMenu()
    {
        alwaysOnTop = Object.Equals(Registry.GetValue(Key,"AlwaysOnTop",0),1);
        var priority = new Forms.ToolStripMenuItem("Всегда поверх окон") { Checked=alwaysOnTop, CheckOnClick=true };
        menu.Items.Add(priority);
        var sub = new Forms.ToolStripMenuItem("Реакции");
        menu.Items.Add(sub);
        string[] labels = {"Не мешать при печати","Уход и возвращение","Музыка","Батарея и зарядка",
            "Загрузки файлов","Ночной сон","Скрывать в полноэкранных играх","Скрывать в любом полном экране"};
        for (int i=0; i<labels.Length; i++) {
            int index = i;
            string key = "Events."+((Option)i);
            enabled[i] = Object.Equals(Registry.GetValue(Key,key,i==4 || i==7 ? 0 : 1),1);
            var item = new Forms.ToolStripMenuItem(labels[i]) { Checked=enabled[i],CheckOnClick=true };
            item.Click += delegate {
                enabled[index] = item.Checked;
                ResetEvents();
                Registry.SetValue(Key,key,item.Checked ? 1 : 0);
            };
            sub.DropDownItems.Add(item);
        }
        Action updateOptions = delegate {
            foreach (var option in new[]{Option.Games,Option.Fullscreen}) {
                var item = (Forms.ToolStripMenuItem)sub.DropDownItems[(int)option];
                item.Enabled = !alwaysOnTop;
                item.Checked = !alwaysOnTop && On(option);
                item.ToolTipText = alwaysOnTop ? "Отключите «Всегда поверх окон» в главном меню" : "";
            }
        };
        updateOptions();
        priority.CheckedChanged += delegate {
            alwaysOnTop = priority.Checked;
            updateOptions();
            Registry.SetValue(Key,"AlwaysOnTop",alwaysOnTop ? 1 : 0);
            UpdateVisibility();
        };
        birthday = (int)Registry.GetValue(Key,"Birthday",0);
        greeted = (int)Registry.GetValue(Key,"Greeted",0);
        sleepStart = ReadMinute("SleepStart",1380);
        sleepEnd = ReadMinute("SleepEnd",360);
        sub.DropDownItems.Add("Расписание сна…",null,delegate { EditSleep(); });
        sub.DropDownItems.Add("День рождения…",null,delegate { EditBirthday(); });
        eventTimer.Tick += delegate { PollEvents(); };
        eventTimer.Start();
    }

    int sleepStart, sleepEnd;
    static int ReadMinute(string key,int fallback)
    {
        object saved = Registry.GetValue(Key,key,fallback);
        return saved is int && (int)saved>=0 && (int)saved<1440 ? (int)saved : fallback;
    }
    static bool InSleepHours(int minute,int start,int end)
    {
        return start<end ? minute>=start && minute<end : start>end && (minute>=start || minute<end);
    }
    static Forms.DateTimePicker TimeField(int x,int minute)
    {
        return new Forms.DateTimePicker { Left=x,Top=48,Width=98,Format=Forms.DateTimePickerFormat.Custom,
            CustomFormat="HH:mm",ShowUpDown=true,Value=DateTime.Today.AddMinutes(minute) };
    }
    void EditSleep()
    {
        using (var dialog = new Forms.Form { Text="Расписание сна",TopMost=true,Width=340,Height=197,
            StartPosition=Forms.FormStartPosition.CenterScreen,FormBorderStyle=Forms.FormBorderStyle.FixedDialog,
            MinimizeBox=false,MaximizeBox=false }) {
            var start = TimeField(18,sleepStart);
            var end = TimeField(168,sleepEnd);
            var save = new Forms.Button { Left=18,Top=100,Width=125,Height=30,Text="Сохранить",DialogResult=Forms.DialogResult.OK };
            var cancel = new Forms.Button { Left=168,Top=100,Width=125,Height=30,Text="Отмена",DialogResult=Forms.DialogResult.Cancel };
            dialog.Controls.AddRange(new Forms.Control[]{start,end,save,cancel,
                new Forms.Label { Text="Начало сна",Left=18,Top=18,AutoSize=true },
                new Forms.Label { Text="Пробуждение",Left=168,Top=18,AutoSize=true }});
            dialog.AcceptButton = save;
            dialog.CancelButton = cancel;
            while (dialog.ShowDialog()==Forms.DialogResult.OK) {
                int a = start.Value.Hour*60+start.Value.Minute, b = end.Value.Hour*60+end.Value.Minute;
                if (a==b) { Forms.MessageBox.Show("Укажите два разных времени."); continue; }
                sleepStart = a;
                sleepEnd = b;
                Registry.SetValue(Key,"SleepStart",a);
                Registry.SetValue(Key,"SleepEnd",b);
                generation++;
                PollEvents();
                break;
            }
        }
    }

    void EditBirthday()
    {
        using (var dialog = new Forms.Form { Text="День рождения",TopMost=true,Width=325,Height=162,
            StartPosition=Forms.FormStartPosition.CenterScreen,FormBorderStyle=Forms.FormBorderStyle.FixedDialog,
            MinimizeBox=false,MaximizeBox=false }) {
            var picker = new Forms.DateTimePicker { Left=18,Top=14,Width=110,Format=Forms.DateTimePickerFormat.Custom,
                CustomFormat="dd.MM",ShowUpDown=true,Value=new DateTime(2000,1,1),MinDate=new DateTime(2000,1,1),MaxDate=new DateTime(2000,12,31) };
            picker.Value = birthday==0 ? new DateTime(2000,DateTime.Today.Month,DateTime.Today.Day) :
                new DateTime(2000,birthday/100,birthday%100);
            var title = new Forms.Label { Left=144,Top=18,Width=150,Text="День и месяц" };
            var save = new Forms.Button { Left=18,Top=58,Width=115,Text="Сохранить",DialogResult=Forms.DialogResult.OK };
            var clear = new Forms.Button { Left=148,Top=58,Width=130,Text="Отключить",DialogResult=Forms.DialogResult.No };
            dialog.Controls.AddRange(new Forms.Control[]{ picker,title,save,clear });
            dialog.AcceptButton = save;
            var result = dialog.ShowDialog();
            if (result!=Forms.DialogResult.OK && result!=Forms.DialogResult.No) return;
            birthday = result==Forms.DialogResult.OK ? picker.Value.Month*100+picker.Value.Day : 0;
            Registry.SetValue(Key,"Birthday",birthday);
            ResetEvents();
        }
    }
}
