using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Runtime.InteropServices;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8")]

sealed partial class Pawsway : Window
{
    enum Mode { Idle, Run, Sleep, Sit, Dance, Drink, Grabbed, Carry, ExtraA, ExtraB, Climb, Jump, Fall, Land, Stretch, Wave, SitDown, Rise, Startle, Sulk, Listen, Angry, Dangle }
    const string Key = @"HKEY_CURRENT_USER\Software\Mintuuu";
    readonly Image pet = new Image();
    readonly ScaleTransform facing = new ScaleTransform();
    // Same order as animationClips in Sources/Export.swift.
    static readonly int[] LegacyCounts = {24,48,24,24,60,192,120,48};
    const int FramesPerClip = 144, PageColumns = 12, Side = 144;
    const int ClipCount = (int)Mode.Angry;
    double DrinkDuration { get { return femme ? 4.8 : 8; } }
    int page, previousPage = -1;
    BitmapSource previousAtlas;
    static readonly string[] SkinNames = { "Mint", "Peach", "Lilac", "Frost", "Femme Soule" };
    static readonly string[] SkinFolders = { "Mint", "Peach", "Lilac", "Frost", "FemmeSoule" };
    const int FemmeIndex = 4;
    const int LastShortcut = 13;
    readonly Forms.ToolStripMenuItem skinMenu = new Forms.ToolStripMenuItem("Персонаж");
    static readonly string SkinFolder = Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"Skins");
    string currentFile;
    int currentSkin = -1;
    bool femme;
    const int Columns = 18;
    readonly int[] offsets = new int[ClipCount];
    BitmapSource atlas;
    WriteableBitmap sprite;
    byte[] pixels;
    int tile, displayed = -1;
    bool active, synced;
    TimeSpan previousRender = TimeSpan.MinValue;
    readonly Forms.NotifyIcon tray = new Forms.NotifyIcon();
    readonly DispatcherTimer timer = new DispatcherTimer();
    readonly Stopwatch clock = Stopwatch.StartNew();
    readonly double[] speeds = {70,140,240};
    readonly RotateTransform sway = new RotateTransform();
    Point anchor;
    double heldTime;
    Mode mode;
    double speed, remaining = 1.2, phase, last;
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
        if (!ok) MessageBox.Show("Не все сочетания доступны. Используйте значок Pawsway в трее.");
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

    double HandX { get { return .5+(femme ? .20 : .23)*look.Width/100; } }
    double HandY { get { return femme ? .475 : .64; } }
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
        ResetPlan();
        manual = true;
        intro = false;
        switch (id) {
            case 4: mode = Mode.Dance; remaining = 4; break;
            case 5: mode = Mode.Drink; remaining = DrinkDuration; break;
            case 6:
                Rect area = WorkArea();
                Point p = CursorPosition();
                if (!area.Contains(p)) { mode = Mode.Sit; remaining = 2; break; }
                origin = new Point(px,py);
                bool rightward = p.X < area.Left+area.Width/2;
                facing.ScaleX = rightward ? 1 : -1;
                pickup = new Point(Math.Max(area.Left,Math.Min(area.Right-Span,p.X-Span*(rightward ? HandX : 1-HandX))),
                                   Math.Max(area.Top,Math.Min(area.Bottom-Span,p.Y-Span*HandY)));
                escapePoint = new Point(rightward ? area.Right-Span : area.Left,
                    area.Top+area.Height*(p.Y < area.Top+area.Height/2 ? .6 : .4)-Span/2);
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
        px = a.X+(b.X-a.X)*k;
        Rect area = WorkArea();
        py = Math.Max(area.Top,Math.Min(area.Bottom-Span,a.Y+(b.Y-a.Y)*k-
            (carry ? Span*.25*Math.Sin(2*Math.PI*u) : 0)));
        phase += dt*22;
        if (!carry) return;
        mode = Mode.Carry;
        Point hand = new Point(px+Span*(facing.ScaleX>0 ? HandX : 1-HandX),
                               py+Span*(HandY-.035*Math.Abs(Math.Sin(phase))));
        expectedCursor = hand;
        Point pixel = hand;
        Forms.Cursor.Position = new System.Drawing.Point((int)Math.Round(pixel.X),(int)Math.Round(pixel.Y));
    }

    void ReleasePet(bool allowThrow = false)
    {
        if (mode != Mode.Grabbed) return;
        dropped = true;
        released = true;
        if (allowThrow && travel>.22 && dragVelocity.Length>660*dpi) {
            mode = Mode.Idle;
            released = dropped = false;
            userTrip = true;
            velocity = dragVelocity;
            BeginTrip(Trip.Fall,1);
            if (IsMouseCaptured) ReleaseMouseCapture();
            return;
        }
        longHold = heldTime>2;
        bool tap = heldTime<.32 && travel<.18;
        mode = tap ? Mode.Idle : Mode.Sit;
        remaining = tap ? .22 : longHold ? 2.8+random.NextDouble()*1.4 : 1.3+random.NextDouble()*.8;
        sitTime = 0;
        sway.Angle = 0;
        if (IsMouseCaptured) ReleaseMouseCapture();
    }

    Point CursorPosition()
    {
        var pos = Forms.Cursor.Position;
        return new Point(pos.X,pos.Y);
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
        bool resting = !SittingDown && !Rising && (trip == Trip.None || (trip == Trip.Ground && elapsed>=LandTime)) && !reaction.HasValue && !following && (mode == Mode.Idle || mode == Mode.Sleep || mode == Mode.Sit);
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

    void StopPet()
    {
        eventTimer.Stop();
        ResetEvents();
        autoHidden = false;
        Respond(Cue.None);
        HidePet();
    }
    void HidePet() { CancelChase(); ReleasePet(); StopClock(); Hide(); }
    void StartPet()
    {
        eventTimer.Start();
        if (active || autoHidden) return;
        last = clock.Elapsed.TotalSeconds;
        previousCursor = null;
        nextRead = nextClockCheck = 0;
        Show();
        active = true;
        RaisePet();
        Tick();
    }

    static string Log(string text)
    {
        try {
            string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Pawsway");
            Directory.CreateDirectory(folder);
            string file = Path.Combine(folder,"Pawsway.log");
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
            var window = new Pawsway(check);
            if (check) {
                for (int i=0; i<SkinNames.Length; i++) {
                    window.LoadSkin(i);
                    window.DrawFrame((int)Mode.Dangle,FramesPerClip-1);
                    for (int k=0; k<ClipCount; k++)
                        window.DrawFrame(k,FramesPerClip-1);
                }
                window.CheckSkinMenu();
                window.CheckBehavior();
                window.CheckDesktop();
                window.CheckPhysics();
                window.CheckMusic();
                CheckEvents();
                CheckLooks();
                window.Close();
                return 0;
            }
            EventHandler ready = null;
            ready = delegate {
                window.ContentRendered -= ready;
                string signal = Environment.GetEnvironmentVariable("PAWSWAY_READY");
                if (args.Length == 1 && args[0] == "--start" && !String.IsNullOrEmpty(signal)) {
                    try { File.WriteAllText(signal,"OK"); }
                    catch (IOException ex) { Log(ex.ToString()); }
                }
            };
            window.ContentRendered += ready;
            return app.Run(window);
        } catch (Exception ex) {
            string info = Log(ex.ToString());
            MessageBox.Show("Ошибка Pawsway: "+ex.GetBaseException().Message+info,
                "Pawsway",MessageBoxButton.OK,MessageBoxImage.Error);
            return 1;
        }
    }

    Pawsway(bool check)
    {
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = null;
        Topmost = true;
        ShowInTaskbar = false;
        ShowActivated = false;
        ResizeMode = ResizeMode.NoResize;
        pet.Stretch = accessory.Stretch = Stretch.Fill;
        pet.RenderTransformOrigin = new Point(.5,.5);
        var transforms = new TransformGroup();
        transforms.Children.Add(facing);
        transforms.Children.Add(stretch);
        transforms.Children.Add(sway);
        transforms.Children.Add(shift);
        pet.RenderTransform = transforms;
        MouseLeftButtonDown += (sender,e) => {
            anchor = e.GetPosition(this);
            anchor.X -= (Width-Height)/2;
            if (!CaptureMouse()) return;
            CancelChase();
            ResetPlan();
            lift = 0;
            Contact();
            dragVelocity = new Vector();
            travel = swing = 0;
            mode = Mode.Grabbed;
            destination = previousCursor = null;
            intro = following = false;
            heldTime = 0;
            last = clock.Elapsed.TotalSeconds;
            Schedule();
            e.Handled = true;
        };
        MouseLeftButtonUp += delegate {
            if (mode == Mode.Grabbed) Advance(0,CursorPosition());
            ReleasePet(true);
        };
        LostMouseCapture += delegate { ReleasePet(); };
        viewport.Children.Add(pet);
        LoadAccessories();
        Content = viewport;
        if (check) return;

        menu.Items.Add(skinMenu);
        menu.Items.Add(stateMenu);
        DesktopMenu();
        EventMenu();
        menu.Opening += delegate { CancelChase(); };
        stateMenu.DropDownOpening += delegate { ShowState(); };
        ShowState();
        InitializeSkinMenu();
        ContentRendered += delegate { RaisePet(); RefreshSkins(); };
        skinMenu.DropDownOpening += delegate { RefreshSkins(); };
        menu.Items.Add("Открыть папку Skins…",null,delegate {
            try {
                Directory.CreateDirectory(SkinFolder);
                Process.Start(new ProcessStartInfo(SkinFolder) { UseShellExecute = true });
            } catch (Exception ex) { MessageBox.Show(ex.Message); }
        });
        menu.Items.Add("Предыдущий    Alt+Shift+←",null,delegate { CycleSkin(-1); });
        menu.Items.Add("Следующий    Alt+Shift+→",null,delegate { CycleSkin(1); });
        string savedFile = Registry.GetValue(Key,"Sheet","") as string;
        foreach (string file in SkinFiles())
            if (String.Equals(Path.GetFileName(file),savedFile,StringComparison.OrdinalIgnoreCase))
                SelectSkin(SkinNames.Length,true,file);
        object savedSkin = Registry.GetValue(Key,"Color",0);
        int preferred = savedSkin is int ? (int)savedSkin : 0;
        if (preferred < 0 || preferred >= SkinNames.Length) preferred = 0;
        for (int i=0; i<SkinNames.Length && currentSkin<0; i++)
            SelectSkin((preferred+i)%SkinNames.Length,true);
        if (currentSkin<0) throw new InvalidOperationException("Не удалось загрузить ни одного персонажа. Распакуйте новый архив целиком и запустите Start.cmd.");
        if (currentFile == null && preferred != currentSkin)
            MessageBox.Show("Не удалось открыть "+SkinNames[preferred]+". Временно выбран персонаж "+SkinNames[currentSkin]+@". Проверьте журнал %LOCALAPPDATA%\Pawsway\Pawsway.log.");
        menu.Items.Add("Внешний вид…",null,delegate { EditLook(); });
        Choice(menu,"Скорость","Speed",new[]{"Медленно","Обычно","Быстро"},1,
            i => speed = speeds[i]);
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("Запустить    Alt+Shift+1",null,delegate { StartPet(); });
        menu.Items.Add("Выключить    Alt+Shift+2",null,delegate { StopPet(); });
        menu.Items.Add("Выйти из Pawsway",null,delegate { Close(); });
        tray.Icon = System.Drawing.SystemIcons.Application;
        tray.ContextMenuStrip = menu;
        tray.Visible = true;
        Closing += delegate {
            if (editor!=null) editor.Close();
            eventTimer.Stop();
            ResetEvents();
            SaveBond();
            for (int i=1; i<=LastShortcut; i++) UnregisterHotKey(handle,i);
        };
        Closed += delegate { StopClock(); tray.Dispose(); DisposeSkinMenu(); menu.Dispose(); };

        Rect area = WorkRect(Forms.Screen.PrimaryScreen);
        px = area.Left + (area.Width - Span)/2;
        py = area.Bottom - Height;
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

    static string[] SkinFiles()
    {
        try {
            if (Directory.Exists(SkinFolder)) {
                var files = Array.FindAll(Directory.GetFileSystemEntries(SkinFolder), f =>
                    Directory.Exists(f)
                        ? !Array.Exists(SkinFolders, name => String.Equals(name,Path.GetFileName(f),StringComparison.OrdinalIgnoreCase))
                        : String.Equals(Path.GetExtension(f),".png",StringComparison.OrdinalIgnoreCase));
                Array.Sort(files,StringComparer.OrdinalIgnoreCase);
                return files;
            }
        } catch (Exception ex) { Log(ex.ToString()); }
        return new string[0];
    }

    bool HasClip(Mode action)
    {
        return currentFile==null || (customPages!=null && customPages[(int)action]!=null);
    }

    static Stream OpenSheet(int index,int clip,string file)
    {
        string name = ((Mode)clip).ToString()+".png";
        if (file != null) return File.OpenRead(Directory.Exists(file) ? Path.Combine(file,name) : file);
        string resource = SkinFolders[index]+"."+name;
        var stream = typeof(Pawsway).Assembly.GetManifestResourceStream(resource);
        if (stream == null) throw new FileNotFoundException(resource);
        return stream;
    }

    static void ValidateSheet(BitmapSource sheet,int clip,string file)
    {
        bool legacy = file != null && !Directory.Exists(file);
        int width = (legacy ? Columns : PageColumns)*Side;
        int height = (legacy ? 30 : FramesPerClip/PageColumns)*Side;
        bool oldPage = file!=null && !legacy && clip<LegacyCounts.Length &&
            sheet.PixelHeight==(LegacyCounts[clip]+PageColumns-1)/PageColumns*Side;
        if (sheet.PixelWidth != width || (sheet.PixelHeight != height && !oldPage))
            throw new InvalidDataException(((Mode)clip)+": PNG "+width+" × "+height);
    }

    // Only copy the first tile. The menu must not retain a full atlas or lock a file.
    static System.Drawing.Bitmap Preview(int index, string file)
    {
        using (var stream = OpenSheet(index,0,file)) {
            var frame = new PngBitmapDecoder(stream,BitmapCreateOptions.None,BitmapCacheOption.OnDemand).Frames[0];
            ValidateSheet(frame,0,file);
            var crop = new CroppedBitmap(frame,new Int32Rect(0,0,Side,Side));
            var source = new FormatConvertedBitmap(crop,PixelFormats.Pbgra32,null,0);
            var format = System.Drawing.Imaging.PixelFormat.Format32bppPArgb;
            using (var tileImage = new System.Drawing.Bitmap(Side,Side,format)) {
                var data = tileImage.LockBits(new System.Drawing.Rectangle(0,0,Side,Side),
                    System.Drawing.Imaging.ImageLockMode.WriteOnly,format);
                try { source.CopyPixels(Int32Rect.Empty,data.Scan0,data.Stride*Side,data.Stride); }
                finally { tileImage.UnlockBits(data); }
                return new System.Drawing.Bitmap(tileImage,48,48);
            }
        }
    }

    // Built-in rows stay in the menu for the lifetime of the app. Custom rows
    // are keyed by their full path. Only the UI thread owns the menu controls.
    readonly List<Forms.ToolStripMenuItem> builtins = new List<Forms.ToolStripMenuItem>();
    readonly Dictionary<string,Forms.ToolStripMenuItem> customRows =
        new Dictionary<string,Forms.ToolStripMenuItem>();
    bool refreshing, refreshAgain, previewsReady, menuClosed;

    Forms.ToolStripMenuItem SkinItem(int index, string file)
    {
        string title = file == null ? SkinNames[index] : Path.GetFileName(file);
        var item = new Forms.ToolStripMenuItem(title.Replace("&","&&"));
        item.ImageScaling = Forms.ToolStripItemImageScaling.None;
        item.Checked = currentSkin == index && currentFile == file;
        item.Click += delegate { SelectSkin(index,false,file); };
        return item;
    }

    void InitializeSkinMenu()
    {
        skinMenu.DropDown.ImageScalingSize = new System.Drawing.Size(48,48);
        for (int i=0; i<SkinNames.Length; i++) {
            var row = SkinItem(i,null);
            builtins.Add(row);
            skinMenu.DropDownItems.Add(row);
        }
    }

    void MarkSkin(int index,string file,bool selected)
    {
        Forms.ToolStripMenuItem row;
        if (file != null) {
            if (customRows.TryGetValue(file,out row)) row.Checked = selected;
        } else if (index >= 0 && index < builtins.Count) builtins[index].Checked = selected;
    }

    // Only Idle.png (or the legacy single sheet) affects the thumbnail.
    struct FileStamp {
        public long Modified, Length;
        public static FileStamp Read(string path)
        {
            try {
                var info = new FileInfo(Directory.Exists(path) ? Path.Combine(path,"Idle.png") : path);
                return new FileStamp { Modified=info.LastWriteTimeUtc.Ticks, Length=info.Length };
            } catch (IOException) { return new FileStamp(); }
            catch (UnauthorizedAccessException) { return new FileStamp(); }
        }
    }

    sealed class PreviewBatch {
        public readonly Dictionary<string,FileStamp> Stamps = new Dictionary<string,FileStamp>();
        public readonly Dictionary<string,System.Drawing.Bitmap> Changed = new Dictionary<string,System.Drawing.Bitmap>();
        public string[] Files;

        public void Decode(int index,string file)
        {
            string key = file ?? SkinFolders[index];
            try { Changed[key] = Preview(index,file); }
            catch (Exception) { Changed[key] = null; }
        }

        public void Apply(Forms.ToolStripMenuItem row,string key,string title)
        {
            System.Drawing.Bitmap image;
            if (!Changed.TryGetValue(key,out image)) return;
            var old = row.Image;
            row.Image = image;
            if (old != null) old.Dispose();
            row.Enabled = image != null;
            row.Text = title.Replace("&","&&")+(image == null ? "  ·  неверный PNG" : "");
        }
    }

    Dictionary<string,FileStamp> stamps = new Dictionary<string,FileStamp>();
    static PreviewBatch ReadPreviews(string[] files, bool includeBuiltins, Dictionary<string,FileStamp> previous)
    {
        var batch = new PreviewBatch { Files=files };
        if (includeBuiltins)
            for (int i=0; i<SkinNames.Length; i++) batch.Decode(i,null);
        foreach (string file in files) {
            FileStamp old, stamp = FileStamp.Read(file);
            batch.Stamps[file] = stamp;
            if (!previous.TryGetValue(file,out old) || old.Modified != stamp.Modified || old.Length != stamp.Length)
                batch.Decode(SkinNames.Length,file);
        }
        return batch;
    }

    async void RefreshSkins()
    {
        if (refreshing) { refreshAgain = true; return; }
        refreshing = true;
        try {
            do {
                refreshAgain = false;
                var previous = stamps;
                bool includeBuiltins = !previewsReady;
                var batch = await Task.Run(() => ReadPreviews(SkinFiles(),includeBuiltins,previous));
                if (menuClosed) {
                    foreach (var image in batch.Changed.Values) if (image != null) image.Dispose();
                    return;
                }
                ApplyPreviews(batch);
            } while (refreshAgain);
        } catch (Exception ex) { Log(ex.ToString()); }
        finally { refreshing = false; }
    }

    void ApplyPreviews(PreviewBatch batch)
    {
        if (batch.Changed.Count == 0 && stamps.Count == batch.Files.Length) return;
        var items = skinMenu.DropDownItems;
        skinMenu.DropDown.SuspendLayout();
        try {
            if (!previewsReady) {
                for (int i=0; i<builtins.Count; i++)
                    batch.Apply(builtins[i],SkinFolders[i],SkinNames[i]);
                previewsReady = true;
            }
            foreach (string path in stamps.Keys) {
                if (batch.Stamps.ContainsKey(path)) continue;
                var row = customRows[path];
                customRows.Remove(path);
                items.Remove(row);
                if (row.Image != null) row.Image.Dispose();
                row.Dispose();
            }
            if (batch.Files.Length == 0 && items.Count > builtins.Count) {
                var separator = items[builtins.Count];
                items.Remove(separator);
                separator.Dispose();
            }
            if (batch.Files.Length > 0 && items.Count == builtins.Count)
                items.Add(new Forms.ToolStripSeparator());
            int position = builtins.Count+1;
            foreach (string file in batch.Files) {
                Forms.ToolStripMenuItem row;
                if (!customRows.TryGetValue(file,out row)) {
                    row = SkinItem(SkinNames.Length,file);
                    customRows.Add(file,row);
                    items.Insert(position,row);
                }
                batch.Apply(row,file,Path.GetFileName(file));
                position++;
            }
            stamps = batch.Stamps;
        } finally { skinMenu.DropDown.ResumeLayout(); }
    }

    void DisposeSkinMenu()
    {
        menuClosed = true;
        foreach (Forms.ToolStripItem row in skinMenu.DropDownItems)
            if (row.Image != null) row.Image.Dispose();
    }

    void CheckSkinMenu()
    {
        InitializeSkinMenu();
        // Exercise the worker decoder and UI handoff without touching personal skins.
        var files = new string[0];
        var initial = Task.Run(() => ReadPreviews(files,true,stamps)).GetAwaiter().GetResult();
        ApplyPreviews(initial);
        foreach (var item in builtins)
            if (item.Image == null || item.Image.Width != 48) throw new InvalidDataException(item.Text);
        var first = builtins[0].Image;
        MarkSkin(0,null,true);
        MarkSkin(0,null,false);
        MarkSkin(FemmeIndex,null,true);
        var repeat = ReadPreviews(files,!previewsReady,stamps);
        if (repeat.Changed.Count != 0) throw new InvalidOperationException("Unexpected preview reload");
        ApplyPreviews(repeat);
        if (builtins[0].Image != first || builtins[0].Checked || !builtins[FemmeIndex].Checked)
            throw new InvalidOperationException("Skin menu state");
        DisposeSkinMenu();
        skinMenu.Dispose();
    }

    void CycleSkin(int step)
    {
        string[] files = SkinFiles();
        int builtins = SkinNames.Length, n = builtins + files.Length;
        int current = currentFile == null ? currentSkin : builtins + Array.IndexOf(files,currentFile);
        for (int k=1; k<=n; k++) {
            int i = (current+step*k+n)%n;
            if (i < builtins) { SelectSkin(i); return; }
            if (SelectSkin(builtins,false,files[i-builtins],true)) return;
        }
    }

    bool SelectSkin(int index, bool startup = false, string file = null, bool skipInvalid = false)
    {
        string title = file == null ? SkinNames[index] : Path.GetFileName(file);
        try {
            if (file != null || index != currentSkin) LoadSkin(index,file);
        } catch (Exception ex) {
            string info = Log(title+": "+ex);
            if (!startup && !skipInvalid) MessageBox.Show("Не удалось открыть "+title+". "+ex.Message+info);
            return false;
        }
        if (editor!=null) editor.Close();
        MarkSkin(currentSkin,currentFile,false);
        currentFile = file;
        ReleasePet();
        CancelChase();
        ResetPlan();
        currentSkin = index;
        LoadLook();
        MarkSkin(index,file,true);
        femme = index == FemmeIndex;
        LoadPersonality();
        ShowState();
        destination = previousCursor = null;
        following = false;
        intro = !startup && index == 3;
        manual = intro;
        mode = intro ? Mode.Dance : Mode.Idle;
        remaining = intro ? 4 : 1.2;
        last = clock.Elapsed.TotalSeconds;
        tray.Text = "Pawsway — "+(title.Length > 50 ? title.Substring(0,49)+"…" : title);
        if (!startup) {
            StartPet();
            Schedule();
            try {
                Registry.SetValue(Key,"Sheet",file == null ? "" : title);
                if (file == null) Registry.SetValue(Key,"Color",index);
            } catch (Exception ex) { Log(ex.ToString()); }
        }
        return true;
    }

    // Built-ins stream from the executable. Keep custom pages in memory so
    // replacing a folder during playback cannot interrupt the active skin.
    byte[][] customPages;
    int[] customCounts;
    int atlasSkin;
    bool paged;
    BitmapSource ReadSheet(int index,int clip,string file = null,byte[] bytes = null)
    {
        BitmapSource sheet;
        using (var stream = bytes==null ? OpenSheet(index,clip,file) : new MemoryStream(bytes,false)) {
            var decoder = new PngBitmapDecoder(stream,BitmapCreateOptions.None,BitmapCacheOption.OnLoad);
            sheet = decoder.Frames[0];
            ValidateSheet(sheet,clip,file);
            sheet.Freeze();
        }
        BitmapSource source = sheet;
        if (sheet.Format != PixelFormats.Pbgra32) {
            source = new FormatConvertedBitmap(sheet,PixelFormats.Pbgra32,null,0);
            source.Freeze();
        }
        return source;
    }

    void LoadSkin(int index,string file = null)
    {
        const int side = Side;
        var source = ReadSheet(index,0,file);
        byte[][] pages = null;
        int[] counts = null;
        if (file != null && Directory.Exists(file)) {
            // Retain compressed custom sheets. Only the two active atlases are decoded.
            pages = new byte[(int)Mode.Dangle+1][];
            counts = new int[pages.Length];
            for (int i=0; i<pages.Length; i++) {
                if (i==(int)Mode.Angry) continue;
                string path = Path.Combine(file,((Mode)i)+".png");
                if (i>=LegacyCounts.Length && !File.Exists(path)) continue;
                pages[i] = File.ReadAllBytes(path);
                using (var stream = new MemoryStream(pages[i],false)) {
                    var pageInfo = new PngBitmapDecoder(stream,BitmapCreateOptions.None,BitmapCacheOption.OnDemand).Frames[0];
                    ValidateSheet(pageInfo,i,file);
                    counts[i] = pageInfo.PixelHeight==Side*PageColumns ? FramesPerClip : LegacyCounts[i];
                }
            }
        }
        var image = new WriteableBitmap(side,side,96,96,PixelFormats.Pbgra32,null);
        var buffer = new byte[side*side*4];
        var first = new Int32Rect(0,0,side,side);
        source.CopyPixels(first,buffer,side*4,0);
        image.WritePixels(first,buffer,side*4,0);
        pet.Source = image;
        tile = side;
        atlasSkin = index;
        customPages = pages;
        customCounts = counts;
        paged = file == null || pages != null;
        for (int i=1; i<LegacyCounts.Length; i++)
            offsets[i] = offsets[i-1]+LegacyCounts[i-1];
        previousPage = -1;
        previousAtlas = null;
        page = 0;
        atlas = source;
        sprite = image;
        pixels = buffer;
        displayed = 0;
    }

    // Reuse one texture and one transfer buffer. No WPF image per pose.
    void DrawFrame(int clip,int frame)
    {
        int slot = paged ? frame : offsets[clip]+frame;
        if (slot == displayed && (!paged || page == clip)) return;
        int columns = paged ? PageColumns : Columns;
        if (paged && page != clip) {
            var nextAtlas = clip == previousPage ? previousAtlas :
                ReadSheet(atlasSkin,clip,currentFile,customPages==null ? null : customPages[clip]);
            previousAtlas = atlas;
            previousPage = page;
            atlas = nextAtlas;
            page = clip;
        }
        var source = new Int32Rect(slot%columns*tile,slot/columns*tile,tile,tile);
        atlas.CopyPixels(source,pixels,tile*4,0);
        sprite.WritePixels(new Int32Rect(0,0,tile,tile),pixels,tile*4,0);
        displayed = slot;
    }

    void Rest()
    {
        ResetPlan();
        if (Tired) {
            settling = true;
            mode = Mode.Sit;
            remaining = 3;
            return;
        }
        if (HasClip(Mode.ExtraA) && HasClip(Mode.ExtraB) && extraDelay<=0 && energy>32 && random.NextDouble()<.18+boredom/190+curiosity/420) {
            double playful = (mood-60)/85+bond/300+(still>3 ? .15 : 0);
            double bias = lastExtra==Mode.ExtraA ? -.26 : lastExtra==Mode.ExtraB ? .26 : 0;
            mode = random.NextDouble()<Math.Max(.06,Math.Min(.94,playful+bias)) ? Mode.ExtraA : Mode.ExtraB;
            lastExtra = mode;
            extraDelay = 9+random.NextDouble()*15;
            remaining = 3;
            boredom = Math.Max(0,boredom-25);
            return;
        }
        if (boredom >= 55) {
            boredom = 5;
            mode = mood > 72 && energy > 50 ? Mode.Dance : Mode.Drink;
            remaining = mode == Mode.Dance ? 4 : DrinkDuration;
        } else if (energy < 65 && boredom > 28 && random.Next(2)==0) {
            mode = Mode.Drink;
            remaining = DrinkDuration;
        } else {
            mode = random.NextDouble()<(120-energy)/100 ? Mode.Sit : Mode.Idle;
            remaining = (2.2+random.NextDouble()*2.3+(100-energy)*.045)/profile.Activity;
        }
    }

    double sitTime;
    bool SittingDown { get { return HasClip(Mode.SitDown) && mode == Mode.Sit && !following && !reaction.HasValue &&
        trip == Trip.None && sitTime < .64; } }
    double ChairTimeLeft { get { return trip == Trip.Ground ? duration-elapsed : remaining; } }
    bool Rising { get { return HasClip(Mode.Rise) && mode == Mode.Sit && !following && !reaction.HasValue &&
        (trip == Trip.None || trip == Trip.Ground) && !settling && !(released && grabs >= 3) && ChairTimeLeft < .56; } }
    bool Landing { get { return HasClip(Mode.Land) && trip == Trip.Ground && elapsed < LandTime; } }

    bool DrawPerformance()
    {
        Mode action;
        int frame;
        if (trip == Trip.Climb || trip == Trip.Cling) { action = Mode.Climb; frame = TripFrame; }
        else if (trip == Trip.Jump) { action = Mode.Jump; frame = TripFrame; }
        else if (trip == Trip.Fall) { action = Mode.Fall; frame = TripFrame; }
        else if (Landing) { action = Mode.Land; frame = (int)(elapsed/LandTime*FramesPerClip); }
        else if (SittingDown) { action = Mode.SitDown; frame = (int)(sitTime/.64*FramesPerClip); }
        else if (Rising) { action = Mode.Rise; frame = (int)((1-ChairTimeLeft/.56)*FramesPerClip); }
        else if (reaction == Reaction.Stretch || reaction == Reaction.Inspect || reaction == Reaction.Joy ||
                 reaction == Reaction.Startle || reaction == Reaction.Sulk || reaction == Reaction.Listen) {
            action = reaction == Reaction.Stretch ? Mode.Stretch : reaction == Reaction.Inspect ? Mode.Wave :
                reaction == Reaction.Startle ? Mode.Startle : reaction == Reaction.Sulk ? Mode.Sulk :
                reaction == Reaction.Listen ? Mode.Listen : Mode.Jump;
            double t = 1-remaining/poses[(int)reaction.Value,0].Duration;
            frame = (int)(t*FramesPerClip);
        } else return false;
        if (!HasClip(action)) return false;
        // These poses already include the lean, reach and weight shift.
        if (trip!=Trip.Ground) sway.Angle = 0;
        shift.Y = 0;
        stretch.ScaleX = stretch.ScaleY = 1;
        DrawFrame((int)action,Math.Max(0,Math.Min(FramesPerClip-1,frame)));
        return true;
    }

    int lastX,lastY;
    double lastScale;
    void Tick()
    {
        double now = clock.Elapsed.TotalSeconds;
        if (now-last > .2) { CancelChase(); previousCursor = null; }
        double dt = Math.Min(.1, now-last);
        last = now;
        if (IsVisible) {
            dpi = PresentationSource.FromVisual(this).CompositionTarget.TransformToDevice.M11;
            if ((support != IntPtr.Zero || trip==Trip.Fall) && nextRead-now > .05) nextRead = now;
            if (useWindows && cue==Cue.None && (now >= nextRead || dropped)) {
                ScanDesktop();
                nextRead = now+(support != IntPtr.Zero || trip==Trip.Fall || mode == Mode.Grabbed ? .05 : 1);
            }
            sitTime = mode == Mode.Sit ? sitTime+dt : 0;
            Advance(dt,CursorPosition());
            int x = (int)Math.Round(px+(Height-Width)*dpi/2), y = (int)Math.Round(py);
            if (x != lastX || y != lastY || dpi != lastScale) {
                // No activation or changes to other windows' z-order.
                int side = (int)Math.Round(Span);
                if (SetWindowPos(handle,IntPtr.Zero,x,y,(int)Math.Round(Width*dpi),side,0x14)) {
                    lastX = x; lastY = y; lastScale = dpi;
                }
            }
        }
        Schedule();
        if (DrawPerformance()) return;
        if (trip == Trip.Perch && HasClip(Mode.Dangle)) {
            DrawFrame((int)Mode.Dangle,TripFrame);
            return;
        }
        int clip = (int)(mode == Mode.Angry ? Mode.Grabbed : mode);
        double progress;
        switch (mode) {
            case Mode.Grabbed: progress = heldTime % 1; break;
            case Mode.Angry: heldTime += dt; progress = heldTime % 1; break;
            case Mode.Carry:
            case Mode.Run: progress = phase/(2*Math.PI) % 1; break;
            case Mode.Dance: progress = (12-remaining)/(femme ? 2 : 1) % 1; break;
            case Mode.ExtraA:
            case Mode.ExtraB: progress = (3-remaining)/3; break;
            case Mode.Drink: progress = (DrinkDuration-remaining)/DrinkDuration; break;
            default: progress = now*(mode == Mode.Sleep ? 2 : 3)/(2*Math.PI) % 1; break;
        }
        int count = customCounts!=null ? customCounts[clip] : paged ? FramesPerClip : LegacyCounts[clip];
        int frame = Math.Min(count-1,Math.Max(0,(int)(progress*count)));
        DrawFrame(clip,frame);
    }

    void Advance(double dt, Point cursor)
    {
        Rect area = WorkArea();
        double bottom = Math.Max(area.Top,area.Bottom-Span);
        double right = Math.Max(area.Left,area.Right-Span);
        if (trip == Trip.None) {
            px = Math.Max(area.Left,Math.Min(right,px));
            py = Math.Max(area.Top,Math.Min(bottom,py+lift));
        }
        lift = 0;
        Point center = new Point(px+Span/2,py+Span/2);
        Vector mouse = cursor-center;
        bool moved = previousCursor.HasValue && (cursor-previousCursor.Value).Length > 2;
        UpdateMind(dt,moved,mouse.Length < Span*1.6 && mode != Mode.Grabbed);
        if (mode == Mode.Grabbed) {
            heldTime += dt;
            double x = Math.Max(area.Left,Math.Min(right,cursor.X-anchor.X*dpi));
            double y = Math.Max(area.Top,Math.Min(bottom,cursor.Y-anchor.Y*dpi));
            if (dt>0) {
                Vector deltaGrab = new Vector(x-px,y-py);
                travel += deltaGrab.Length/Span;
                double k = Math.Min(1/dt,2100*dpi/Math.Max(.001,deltaGrab.Length));
                dragVelocity += (deltaGrab*k-dragVelocity)*(1-Math.Exp(-dt*23));
                double target = Math.Max(-13,Math.Min(13,dragVelocity.X/(49*dpi)));
                int n = Math.Max(1,(int)Math.Ceiling(dt*120));
                for (int j=0; j<n; j++) {
                    swing += ((target-sway.Angle)*420-26*swing)*dt/n;
                    sway.Angle = Math.Max(-13,Math.Min(13,sway.Angle+swing*dt/n));
                }
            }
            px = x;
            py = y;
            return;
        }
        if (expectedCursor.HasValue) { Chase(dt,cursor); return; }
        if (cue!=Cue.None) { AdvanceEvent(dt,area,right,bottom,cursor); return; }
        if (AdvanceTrip(dt,area)) { previousCursor = cursor; return; }
        remaining -= dt;
        Point? previous = previousCursor;
        previousCursor = cursor;
        if ((!reaction.HasValue || reaction == Reaction.Inspect) && !manual && !released && !settling && scareDelay <= 0 && dt > 0 &&
            (mode == Mode.Idle || mode == Mode.Run || mode == Mode.Sit) &&
            previous.HasValue && area.Contains(cursor) && mouse.Length < Span*1.15 &&
            (previous.Value-center).Length-mouse.Length > dpi*Math.Max(7,dt*850)) {
            facing.ScaleX = mouse.X > 0 ? -1 : 1;
            double landing = px+facing.ScaleX*Span*.5;
            if (landing < area.Left || landing > right) facing.ScaleX *= -1;
            scareDelay = 8;
            socialDelay = 12;
            mood = Math.Max(0,mood-7);
            React(Reaction.Startle);
            return;
        }
        if (reaction.HasValue) { AnimateReaction(area,right); return; }
        if (remaining <= 0) Decide(area,right,bottom,cursor,mouse);
        if (!destination.HasValue) return;
        Point goal = destination.Value;
        if (following) {
            if (!area.Contains(cursor)) { Rest(); return; }
            goal = new Point(cursor.X-Span/2,cursor.Y-Span/2);
        }
        Vector delta = new Vector(Math.Max(area.Left,Math.Min(right,goal.X))-px,
                                  Math.Max(area.Top,Math.Min(bottom,goal.Y))-py);
        double distance = delta.Length;
        double stop = following ? Span*.85 : 0;
        if (distance <= stop + (following && mode == Mode.Sit ? 20 : .001)) {
            pace = 0;
            if (following) {
                mode = Mode.Sit;
                if (!manual && still > 1) {
                    facing.ScaleX = mouse.X >= 0 ? 1 : -1;
                    React(Reaction.Inspect);
                }
            } else if (edgeTrip) {
                facing.ScaleX = px < area.Left+area.Width/2 ? 1 : -1;
                React(Reaction.Peek);
            } else Rest();
            return;
        }
        mode = Mode.Run;
        if (Math.Abs(delta.X)>2) facing.ScaleX = Math.Sign(delta.X);
        double step = Stride(dt,distance-stop,TravelSpeed*(manual ? 1 : Slow)*(following ? 1.25 : 1));
        px = Math.Max(area.Left,Math.Min(right,px+delta.X/distance*step));
        py = Math.Max(area.Top,Math.Min(bottom,py+delta.Y/distance*step));
        phase += step/Span*12;
    }
}
