using System;
using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Runtime.InteropServices;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

sealed class Mintu : Window
{
    enum Mode { Idle, Run, Sleep, Sit, Dance, Drink, Grabbed, Carry, ExtraA, ExtraB, Angry }
    const string Key = @"HKEY_CURRENT_USER\Software\Mintuuu";
    readonly Image pet = new Image();
    readonly ScaleTransform facing = new ScaleTransform();
    // Same order as animationClips in Sources/Export.swift.
    static readonly int[] Counts = {24,48,24,24,60,192,120,48,72,72};
    static readonly string[] SkinNames = { "Мята", "Персик", "Сирень", "Иней", "Femme Soule" };
    const int FemmeIndex = 4;
    const int LastShortcut = 13;
    readonly Forms.ToolStripMenuItem skinMenu = new Forms.ToolStripMenuItem("Персонаж");
    int currentSkin = -1;
    bool femme;
    int untilExtra;
    Mode nextExtra;
    const int Columns = 18;
    readonly int[] offsets = new int[Counts.Length];
    BitmapSource atlas;
    WriteableBitmap sprite;
    byte[] pixels;
    int tile, displayed = -1;
    bool active, synced;
    TimeSpan previousRender = TimeSpan.MinValue;
    readonly Forms.NotifyIcon tray = new Forms.NotifyIcon();
    readonly DispatcherTimer timer = new DispatcherTimer();
    readonly Stopwatch clock = Stopwatch.StartNew();
    readonly Random random = new Random();
    readonly double[] sizes = {84,120,168}, speeds = {70,140,240};
    readonly RotateTransform sway = new RotateTransform();
    Point anchor;
    double heldTime;
    Mode mode;
    double speed, remaining = 1.2, phase, last, recentMovement;
    Point? destination, previousCursor;
    bool following, intro;
    readonly Forms.ContextMenuStrip menu = new Forms.ContextMenuStrip();
    IntPtr handle;

    [DllImport("user32.dll")]
    static extern bool RegisterHotKey(IntPtr hwnd, int id, uint modifiers, uint key);
    [DllImport("user32.dll")]
    static extern bool UnregisterHotKey(IntPtr hwnd, int id);
    [DllImport("user32.dll")]
    static extern int GetWindowLong(IntPtr hwnd, int index);
    [DllImport("user32.dll")]
    static extern int SetWindowLong(IntPtr hwnd, int index, int value);

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        handle = new WindowInteropHelper(this).Handle;
        // Keep the overlay non-activating, but allow capture on opaque pixels.
        SetWindowLong(handle,-20,(GetWindowLong(handle,-20) & ~0x20) | 0x08000000);
        HwndSource.FromHwnd(handle).AddHook(OnMessage);
        bool ok = true;
        for (int i=1; i<=10; i++)
            ok &= RegisterHotKey(handle,i,0x4005,(uint)(0x30+i%10));
        ok &= RegisterHotKey(handle,11,0x4005,0x25); // Left
        ok &= RegisterHotKey(handle,12,0x4005,0x27); // Right
        ok &= RegisterHotKey(handle,13,0x4005,0x46); // F
        if (!ok) MessageBox.Show("Не все сочетания доступны. Используйте значок Mintu в трее.");
    }

    IntPtr OnMessage(IntPtr hwnd,int message,IntPtr w,IntPtr l,ref bool handled)
    {
        if (message == 0x0312) {
            handled = true;
            int id = w.ToInt32();
            Dispatcher.BeginInvoke(new Action(delegate {
                if (id == 1) StartPet();
                if (id == 2) StopPet();
                if (id == 3) { CancelChase(); menu.Show(Forms.Cursor.Position); }
                if (id >= 4 && id <= 10) { StartPet(); Perform(id); Schedule(); }
                if (id == 11 || id == 12) CycleSkin(id == 11 ? -1 : 1);
                if (id == 13) SelectSkin(FemmeIndex);
            }));
        }
        return IntPtr.Zero;
    }

    Point? expectedCursor;
    Point origin, pickup, escapePoint;
    double chaseTime;

    [DllImport("user32.dll")]
    static extern short GetAsyncKeyState(int key);

    void CancelChase()
    {
        if (!expectedCursor.HasValue) return;
        expectedCursor = previousCursor = null;
        mode = Mode.Idle;
        remaining = 2;
    }

    void Perform(int id)
    {
        if (mode == Mode.Grabbed) return;
        CancelChase();
        destination = null;
        following = intro = false;
        switch (id) {
            case 4: mode = Mode.Dance; remaining = 4; break;
            case 5: mode = Mode.Drink; remaining = 8; break;
            case 6:
                Rect area = SystemParameters.WorkArea;
                Point p = CursorPosition();
                if (!area.Contains(p)) { mode = Mode.Sit; remaining = 2; break; }
                origin = new Point(Left,Top);
                bool rightward = p.X < area.Left+area.Width/2;
                facing.ScaleX = rightward ? 1 : -1;
                pickup = new Point(Math.Max(area.Left,Math.Min(area.Right-Width,p.X-Width*(rightward ? .73 : .27))),
                                   Math.Max(area.Top,Math.Min(area.Bottom-Height,p.Y-Height*.64)));
                escapePoint = new Point(rightward ? area.Right-Width : area.Left,
                    area.Top+area.Height*(p.Y < area.Top+area.Height/2 ? .6 : .4)-Height/2);
                expectedCursor = p;
                chaseTime = 0;
                mode = Mode.Run;
                break;
            case 7: mode = Mode.Sleep; remaining = 10; break;
            case 8: mode = Mode.Sit; remaining = 6; break;
            case 9: mode = Mode.Run; following = true; destination = CursorPosition(); remaining = 8; break;
            case 10: mode = Mode.Angry; remaining = 3; heldTime = 0; break;
        }
    }

    void Chase(double dt, Point cursor)
    {
        chaseTime += dt;
        if (chaseTime >= 2.4 || (cursor-expectedCursor.Value).Length > 2 ||
            Forms.Control.MouseButtons != Forms.MouseButtons.None || GetAsyncKeyState(0x1B)<0) {
            CancelChase();
            return;
        }
        bool carry = chaseTime >= .9;
        Point a = carry ? pickup : origin;
        Point b = carry ? escapePoint : pickup;
        if (Math.Abs(b.X-a.X)>1) facing.ScaleX = Math.Sign(b.X-a.X);
        double u = carry ? (chaseTime-.9)/1.5 : chaseTime/.9;
        double k = u*u*(3-2*u);
        Left = a.X+(b.X-a.X)*k;
        Rect area = SystemParameters.WorkArea;
        Top = Math.Max(area.Top,Math.Min(area.Bottom-Height,a.Y+(b.Y-a.Y)*k-
            (carry ? Height*.25*Math.Sin(2*Math.PI*u) : 0)));
        phase += dt*22;
        if (!carry) return;
        mode = Mode.Carry;
        Point hand = new Point(Left+Width*(facing.ScaleX>0 ? .73 : .27),
                               Top+Height*(.64-.035*Math.Abs(Math.Sin(phase))));
        expectedCursor = hand;
        Point pixel = PresentationSource.FromVisual(this).CompositionTarget.TransformToDevice.Transform(hand);
        Forms.Cursor.Position = new System.Drawing.Point((int)Math.Round(pixel.X),(int)Math.Round(pixel.Y));
    }

    void ReleasePet()
    {
        if (mode != Mode.Grabbed) return;
        mode = Mode.Sit;
        remaining = 3;
        sway.Angle = 0;
        if (IsMouseCaptured) ReleaseMouseCapture();
    }

    Point CursorPosition()
    {
        var pos = Forms.Cursor.Position;
        return PresentationSource.FromVisual(this).CompositionTarget.TransformFromDevice
            .Transform(new Point(pos.X,pos.Y));
    }

    void StopClock()
    {
        active = false;
        timer.Stop();
        if (synced) CompositionTarget.Rendering -= RenderFrame;
        synced = false;
    }

    void Schedule()
    {
        if (!active) return;
        bool resting = !following && (mode == Mode.Idle || mode == Mode.Sleep || mode == Mode.Sit);
        if (!resting) {
            if (!synced) {
                timer.Stop();
                previousRender = TimeSpan.MinValue;
                CompositionTarget.Rendering += RenderFrame;
                synced = true;
            }
            return;
        }
        if (synced) CompositionTarget.Rendering -= RenderFrame;
        synced = false;
        var interval = TimeSpan.FromMilliseconds(mode == Mode.Sleep ? 83 : 50);
        if (timer.Interval != interval) timer.Interval = interval;
        if (!timer.IsEnabled) timer.Start();
    }

    void RenderFrame(object sender, EventArgs e)
    {
        var timestamp = ((RenderingEventArgs)e).RenderingTime;
        if (timestamp == previousRender || !synced) return;
        previousRender = timestamp;
        Tick();
    }

    void StopPet() { CancelChase(); ReleasePet(); StopClock(); Hide(); }
    void StartPet()
    {
        if (active) return;
        last = clock.Elapsed.TotalSeconds;
        Show();
        active = true;
        Tick();
    }

    static string Log(string text)
    {
        try {
            string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Mintu");
            Directory.CreateDirectory(folder);
            string file = Path.Combine(folder,"Mintu.log");
            File.AppendAllText(file,DateTime.Now.ToString("s")+" "+text+Environment.NewLine);
            return Environment.NewLine+"Журнал: "+file;
        } catch (Exception) { return ""; }
    }

    [STAThread]
    static int Main(string[] args)
    {
        try {
            var app = new Application();
            bool check = args.Length == 1 && args[0] == "--check";
            var window = new Mintu(check);
            if (check) {
                for (int i=0; i<SkinNames.Length; i++) {
                    window.LoadSkin(i);
                    window.DrawFrame(window.frameCount-1);
                }
                window.Close();
                return 0;
            }
            EventHandler ready = null;
            ready = delegate {
                window.ContentRendered -= ready;
                string signal = Environment.GetEnvironmentVariable("MINTU_READY");
                if (args.Length == 1 && args[0] == "--start" && !String.IsNullOrEmpty(signal)) {
                    try { File.WriteAllText(signal,"OK"); }
                    catch (IOException ex) { Log(ex.ToString()); }
                }
            };
            window.ContentRendered += ready;
            return app.Run(window);
        } catch (Exception ex) {
            string info = Log(ex.ToString());
            MessageBox.Show("Ошибка Mintu: "+ex.GetBaseException().Message+info,
                "Mintu",MessageBoxButton.OK,MessageBoxImage.Error);
            return 1;
        }
    }

    Mintu(bool check)
    {
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = null;
        Topmost = true;
        ShowInTaskbar = false;
        ShowActivated = false;
        ResizeMode = ResizeMode.NoResize;
        pet.RenderTransformOrigin = new Point(.5,.5);
        var transforms = new TransformGroup();
        transforms.Children.Add(facing);
        transforms.Children.Add(sway);
        pet.RenderTransform = transforms;
        MouseLeftButtonDown += (sender,e) => {
            anchor = e.GetPosition(this);
            if (!CaptureMouse()) return;
            CancelChase();
            mode = Mode.Grabbed;
            destination = previousCursor = null;
            intro = following = false;
            recentMovement = heldTime = 0;
            last = clock.Elapsed.TotalSeconds;
            Schedule();
            e.Handled = true;
        };
        MouseLeftButtonUp += delegate {
            if (mode == Mode.Grabbed) Advance(0,CursorPosition());
            ReleasePet();
        };
        LostMouseCapture += delegate { ReleasePet(); };
        Content = pet;
        if (check) return;

        menu.Items.Add(skinMenu);
        for (int i=0; i<SkinNames.Length; i++) {
            int index = i;
            skinMenu.DropDownItems.Add(SkinNames[i],null,delegate { SelectSkin(index); });
        }
        menu.Items.Add("Предыдущий    Alt+Shift+←",null,delegate { CycleSkin(-1); });
        menu.Items.Add("Следующий    Alt+Shift+→",null,delegate { CycleSkin(1); });
        object savedSkin = Registry.GetValue(Key,"Color",0);
        int preferred = savedSkin is int ? (int)savedSkin : 0;
        if (preferred < 0 || preferred >= SkinNames.Length) preferred = 0;
        for (int i=0; i<SkinNames.Length && currentSkin<0; i++)
            SelectSkin((preferred+i)%SkinNames.Length,true);
        if (currentSkin<0) throw new InvalidOperationException("Не удалось загрузить ни одного персонажа. Распакуйте новый архив целиком и запустите Start.cmd.");
        if (preferred != currentSkin)
            MessageBox.Show("Не удалось открыть "+SkinNames[preferred]+". Временно выбран персонаж "+SkinNames[currentSkin]+@". Проверьте журнал %LOCALAPPDATA%\Mintu\Mintu.log.");
        Choice(menu,"Размер","Size",new[]{"Маленький","Средний","Большой"},1,
            i => Width = Height = sizes[i]);
        Choice(menu,"Скорость","Speed",new[]{"Медленно","Обычно","Быстро"},1,
            i => speed = speeds[i]);
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("Запустить    Alt+Shift+1",null,delegate { StartPet(); });
        menu.Items.Add("Выключить    Alt+Shift+2",null,delegate { StopPet(); });
        menu.Items.Add("Выйти из Mintu",null,delegate { Close(); });
        tray.Text = "Mintu — "+SkinNames[currentSkin];
        tray.Icon = System.Drawing.SystemIcons.Application;
        tray.ContextMenuStrip = menu;
        tray.Visible = true;
        Closing += delegate {
            for (int i=1; i<=LastShortcut; i++) UnregisterHotKey(handle,i);
        };
        Closed += delegate { StopClock(); tray.Dispose(); menu.Dispose(); };

        Rect area = SystemParameters.WorkArea;
        Left = area.Left + (area.Width - Width)/2;
        Top = area.Bottom - Height;
        active = true;
        timer.Tick += delegate { Tick(); };
        Tick();
    }

    void Choice(Forms.ContextMenuStrip menu, string title, string key,
                       string[] labels, int fallback, Action<int> apply)
    {
        var parent = new Forms.ToolStripMenuItem(title);
        menu.Items.Add(parent);
        object saved = Registry.GetValue(Key,key,fallback);
        int selected = saved is int ? (int)saved : fallback;
        if (selected < 0 || selected >= labels.Length) selected = fallback;
        for (int i=0; i<labels.Length; i++) {
            int value = i;
            var option = new Forms.ToolStripMenuItem(labels[i]);
            option.Checked = selected == i;
            option.Click += delegate {
                ReleasePet();
                CancelChase();
                apply(value);
                Registry.SetValue(Key,key,value);
                foreach (Forms.ToolStripMenuItem item in parent.DropDownItems)
                    item.Checked = item == option;
            };
            parent.DropDownItems.Add(option);
        }
        apply(selected);
    }

    void CycleSkin(int step)
    {
        int n = SkinNames.Length;
        SelectSkin((currentSkin+step+n)%n);
    }

    void SelectSkin(int index, bool startup = false)
    {
        try {
            if (index != currentSkin) LoadSkin(index);
        } catch (Exception ex) {
            string info = Log(SkinNames[index]+": "+ex);
            if (!startup) MessageBox.Show("Не удалось открыть "+SkinNames[index]+". "+ex.Message+info);
            return;
        }
        ReleasePet();
        CancelChase();
        currentSkin = index;
        femme = index == FemmeIndex;
        untilExtra = 0;
        nextExtra = random.Next(2) == 0 ? Mode.ExtraA : Mode.ExtraB;
        destination = previousCursor = null;
        following = false;
        intro = !startup && index == 3;
        mode = intro ? Mode.Dance : Mode.Idle;
        remaining = intro ? 4 : 1.2;
        last = clock.Elapsed.TotalSeconds;
        for (int i=0; i<SkinNames.Length; i++)
            ((Forms.ToolStripMenuItem)skinMenu.DropDownItems[i]).Checked = i == index;
        tray.Text = "Mintu — "+SkinNames[index];
        if (!startup) {
            StartPet();
            Schedule();
        }
        try { Registry.SetValue(Key,"Color",index); }
        catch (Exception ex) { Log(ex.ToString()); }
    }

    // Older installations sometimes swapped skin4.png with a standard sheet.
    // Identify the taller sheet from IHDR without decoding all five on startup.
    readonly int[] resourceOrder = MapSheets();
    static int[] MapSheets()
    {
        var order = new int[SkinNames.Length];
        int tall = -1;
        for (int i=0; i<order.Length; i++) {
            order[i] = i;
            using (var stream = typeof(Mintu).Assembly.GetManifestResourceStream("skin"+i+".png")) {
                if (stream == null) continue;
                var header = new byte[24];
                if (stream.Read(header,0,24) != 24) continue;
                int height = (header[20]<<24) | (header[21]<<16) | (header[22]<<8) | header[23];
                if (height == 5472) tall = i;
            }
        }
        if (tall >= 0 && tall != FemmeIndex) {
            order[FemmeIndex] = tall;
            order[tall] = FemmeIndex;
            Log("Femme Soule: skin"+tall+".png <-> skin4.png");
        }
        return order;
    }

    int frameCount;
    void LoadSkin(int index)
    {
        // Validate the entire layout before replacing the working sprite.
        string resource = "skin"+resourceOrder[index]+".png";
        var sheet = new BitmapImage();
        using (var stream = typeof(Mintu).Assembly.GetManifestResourceStream(resource)) {
            if (stream == null) throw new FileNotFoundException("В сборке отсутствует "+resource);
            sheet.BeginInit();
            sheet.CacheOption = BitmapCacheOption.OnLoad;
            sheet.StreamSource = stream;
            sheet.EndInit();
            sheet.Freeze();
        }
        int total = 0;
        for (int i=0; i<Counts.Length; i++) {
            offsets[i] = total;
            total += Counts[i];
        }
        if (index != FemmeIndex) total = offsets[(int)Mode.ExtraA];
        const int side = 144;
        int height = side*((total+Columns-1)/Columns);
        if (sheet.PixelWidth != side*Columns || sheet.PixelHeight != height)
            throw new InvalidDataException(resource+" имеет размер "+sheet.PixelWidth+"×"+sheet.PixelHeight+
                ", ожидался "+(side*Columns)+"×"+height+". Распакуйте весь архив без переименования файлов.");
        BitmapSource source = sheet;
        if (sheet.Format != PixelFormats.Pbgra32) {
            source = new FormatConvertedBitmap(sheet,PixelFormats.Pbgra32,null,0);
            source.Freeze();
        }
        var image = new WriteableBitmap(side,side,96,96,PixelFormats.Pbgra32,null);
        var buffer = new byte[side*side*4];
        var first = new Int32Rect(0,0,side,side);
        source.CopyPixels(first,buffer,side*4,0);
        image.WritePixels(first,buffer,side*4,0);
        pet.Source = image;
        tile = side;
        frameCount = total;
        atlas = source;
        sprite = image;
        pixels = buffer;
        displayed = 0;
    }

    // Reuse one texture and one transfer buffer. No WPF image per pose.
    void DrawFrame(int index)
    {
        if (index == displayed) return;
        var source = new Int32Rect(index%Columns*tile,index/Columns*tile,tile,tile);
        atlas.CopyPixels(source,pixels,tile*4,0);
        sprite.WritePixels(new Int32Rect(0,0,tile,tile),pixels,tile*4,0);
        displayed = index;
    }

    void Rest()
    {
        destination = null;
        following = false;
        if (femme) {
            if (untilExtra == 0) {
                mode = nextExtra;
                nextExtra = mode == Mode.ExtraA ? Mode.ExtraB : Mode.ExtraA;
                untilExtra = random.Next(1,4);
                remaining = 3;
                return;
            }
            untilExtra--;
        }
        int choice = random.Next(12);
        if (choice >= 10) { mode = Mode.Drink; remaining = 8; return; }
        if (choice >= 8) { mode = Mode.Dance; remaining = 4; return; }
        if (choice == 0) { mode = Mode.Sleep; remaining = 8 + random.NextDouble()*7; }
        else if (choice <= 6) { mode = Mode.Sit; remaining = 4 + random.NextDouble()*6; }
        else { mode = Mode.Idle; remaining = 2 + random.NextDouble()*3; }
    }

    void Tick()
    {
        double now = clock.Elapsed.TotalSeconds;
        if (now-last > .2) CancelChase();
        double dt = Math.Min(.1, now-last);
        last = now;
        if (IsVisible) {
            Advance(dt,CursorPosition());
        }
        Schedule();
        int clip = (int)(mode == Mode.Angry ? Mode.Grabbed : mode);
        double progress;
        switch (mode) {
            case Mode.Grabbed: progress = heldTime % 1; break;
            case Mode.Angry: heldTime += dt; progress = heldTime % 1; break;
            case Mode.Carry:
            case Mode.Run: progress = phase/(2*Math.PI) % 1; break;
            case Mode.Dance: progress = (4-remaining) % 1; break;
            case Mode.ExtraA:
            case Mode.ExtraB: progress = (3-remaining)/3; break;
            case Mode.Drink: progress = (8-remaining)/8; break;
            default: progress = now*(mode == Mode.Sleep ? 2 : 3)/(2*Math.PI) % 1; break;
        }
        int frame = Math.Min(Counts[clip]-1,Math.Max(0,(int)(progress*Counts[clip])));
        DrawFrame(offsets[clip]+frame);
    }

    void Advance(double dt, Point cursor)
    {
        Rect area = SystemParameters.WorkArea;
        double bottom = Math.Max(area.Top,area.Bottom-Height);
        double right = Math.Max(area.Left,area.Right-Width);
        Left = Math.Max(area.Left,Math.Min(right,Left));
        Top = Math.Max(area.Top,Math.Min(bottom,Top));
        if (mode == Mode.Grabbed) {
            heldTime += dt;
            double x = Math.Max(area.Left,Math.Min(right,cursor.X-anchor.X));
            double target = Math.Max(-13,Math.Min(13,(x-Left)/Math.Max(.001,dt)/42));
            sway.Angle += (target-sway.Angle)*(1-Math.Exp(-14*dt));
            Left = x;
            Top = Math.Max(area.Top,Math.Min(bottom,cursor.Y-anchor.Y));
            return;
        }
        if (expectedCursor.HasValue) { Chase(dt,cursor); return; }
        remaining -= dt;
        recentMovement -= dt;
        if (previousCursor.HasValue && (cursor-previousCursor.Value).Length > 2)
            recentMovement = 3;
        previousCursor = cursor;
        if (remaining <= 0) {
            if (intro) { intro = false; mode = Mode.Drink; remaining = 8; return; }
            if (destination.HasValue) { Rest(); return; }
            following = recentMovement > 0 && area.Contains(cursor) && random.Next(3) == 0;
            destination = new Point(area.Left+random.NextDouble()*(right-area.Left),
                                    area.Top+random.NextDouble()*(bottom-area.Top));
            remaining = following ? 4+random.NextDouble()*4 : 6+random.NextDouble()*6;
        }
        if (!destination.HasValue) return;
        Point goal = destination.Value;
        if (following) {
            if (!area.Contains(cursor)) { Rest(); return; }
            goal = new Point(cursor.X-Width/2,cursor.Y-Height/2);
        }
        Vector delta = new Vector(Math.Max(area.Left,Math.Min(right,goal.X))-Left,
                                  Math.Max(area.Top,Math.Min(bottom,goal.Y))-Top);
        double distance = delta.Length;
        double stop = following ? Width*.85 : 0;
        if (distance <= stop + (following && mode == Mode.Sit ? 20 : .5)) {
            if (following) mode = Mode.Sit;
            else Rest();
            return;
        }
        mode = Mode.Run;
        if (Math.Abs(delta.X)>2) facing.ScaleX = Math.Sign(delta.X);
        double step = Math.Min(distance-stop,speed*dt*(following ? 1.25 : 1));
        Left += delta.X/distance*step;
        Top += delta.Y/distance*step;
        phase += step/Width*12;
    }
}
