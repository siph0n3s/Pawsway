using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

sealed partial class Pawsway
{
    // Keep the global simulation in physical pixels even when the WPF scale changes.
    double px, py, dpi = 1;
    double Span { get { return Height*dpi; } }
    double TravelSpeed { get { return speed*dpi; } }
    readonly Grid viewport = new Grid();
    struct Box { public int Left, Top, Right, Bottom; }
    delegate bool WindowVisitor(IntPtr hwnd, IntPtr arg);
    [DllImport("user32.dll")] static extern bool EnumWindows(WindowVisitor visitor,IntPtr arg);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd,IntPtr after,int x,int y,int w,int h,uint flags);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr hwnd,int attribute,out Box box,int bytes);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr hwnd,int attribute,out int value,int bytes);

    Rect WorkArea()
    {
        var point = mode == Mode.Grabbed ? Forms.Cursor.Position :
            new System.Drawing.Point((int)(px+Span/2),(int)(py+Span/2));
        return WorkRect(Forms.Screen.FromPoint(point));
    }
    static Rect WorkRect(Forms.Screen screen)
    {
        var a = screen.WorkingArea;
        return new Rect(a.Left,a.Top,a.Width,a.Height);
    }

    class Ledge {
        public IntPtr Id;
        public Rect Frame, Area;
        public double Left, Right;
    }
    readonly List<Ledge> ledges = new List<Ledge>();
    readonly List<Rect> areas = new List<Rect>();
    double nextRead;
    bool useWindows = true, requested, dropped, userTrip;
    bool alwaysOnTop;

    void ScanDesktop()
    {
        areas.Clear();
        ledges.Clear();
        foreach (var screen in Forms.Screen.AllScreens) areas.Add(WorkRect(screen));
        var above = new List<Rect>();
        var shell = GetShellWindow();
        double s = Span;
        EnumWindows(delegate(IntPtr h, IntPtr arg) {
            if (h == handle || h == shell || !IsWindowVisible(h) || IsIconic(h) ||
                (GetWindowLong(h,-20) & 0x80) != 0) return true;
            int cloaked;
            Box box;
            if (DwmGetWindowAttribute(h,14,out cloaked,4) != 0 || cloaked != 0 ||
                DwmGetWindowAttribute(h,9,out box,16) != 0 || box.Right<=box.Left || box.Bottom<=box.Top) return true;
            var r = new Rect(box.Left,box.Top,box.Right-box.Left,box.Bottom-box.Top);
            Ledge best = null;
            foreach (Rect a in areas) {
                if (r.Width<s || r.Height<s*.65 || r.Top<a.Top+s*.94 || r.Top>=a.Bottom-s*.25) continue;
                double l = Math.Max(a.Left,r.Left), end = Math.Min(a.Right,r.Right);
                if (end-l<s) continue;
                var spans = new List<Rect> { new Rect(l,0,end-l,1) };
                foreach (Rect b in above) {
                    if (b.Bottom<=r.Top-s*.75 || b.Top>r.Top+2) continue;
                    for (int i=spans.Count-1; i>=0; i--) {
                        Rect segment = spans[i];
                        if (segment.Left>=b.Right || segment.Right<=b.Left) continue;
                        spans.RemoveAt(i);
                        if (b.Left-segment.Left>=s) spans.Add(new Rect(segment.Left,0,b.Left-segment.Left,1));
                        if (segment.Right-b.Right>=s) spans.Add(new Rect(b.Right,0,segment.Right-b.Right,1));
                    }
                }
                foreach (Rect segment in spans)
                    if (best == null || segment.Width>best.Right-best.Left)
                        best = new Ledge { Id=h, Frame=r, Area=a, Left=segment.Left, Right=segment.Right };
            }
            above.Add(r);
            if (best!=null) ledges.Add(best);
            return true;
        },IntPtr.Zero);
    }

    void DesktopMenu()
    {
        useWindows = !Object.Equals(Registry.GetValue(Key,"IgnoreWindows",0),1);
        var toggle = new Forms.ToolStripMenuItem("Играть с окнами") { Checked=useWindows,CheckOnClick=true };
        menu.Items.Add(toggle);
        var visit = menu.Items.Add("Прогуляться по окнам сейчас",null,delegate {
            if (mode == Mode.Grabbed) return;
            CancelChase();
            ResetPlan();
            intro = false;
            requested = true;
            nextRead = 0;
            StartPet();
        });
        visit.Enabled = useWindows;
        toggle.CheckedChanged += delegate {
            useWindows = visit.Enabled = toggle.Checked;
            CancelTrip();
            nextRead = 0;
            ledges.Clear();
            try { Registry.SetValue(Key,"IgnoreWindows",useWindows ? 0 : 1); }
            catch (Exception ex) { Log(ex.ToString()); }
        };
    }

    enum Trip { None, Approach, Climb, Walk, Perch, Runup, Jump, HideBehind, Fall, Ground, Cross, Cling }
    Trip trip;
    Vector velocity;
    Point? previousTop;
    IntPtr nextWindow, departed;
    bool caught;
    double skid, lean, impact;
    double LandTime { get { return .42+.36*impact; } }
    double Sole { get { return femme ? .95 : .93; } }
    double Grip { get { return .5+(femme ? .225 : .41)*Width/Height; } }
    bool fromLeft, jumped, switchingScreen;
    Point tripStart, tripTarget;
    IntPtr support;
    int stayed;
    IntPtr previousWindow;
    double delay = 6, duration, elapsed, fraction;
    int TripFrame { get { return Math.Min(FramesPerClip-1,(int)(elapsed/duration*FramesPerClip)); } }
    void CancelTrip()
    {
        if (trip != Trip.None) { delay = 14+random.NextDouble()*9; sway.Angle = 0; }
        skid = impact = lean = 0;
        departed = IntPtr.Zero;
        velocity = new Vector();
        trip = Trip.None;
        requested = dropped = userTrip = false;
        support = IntPtr.Zero;
        viewport.Clip = null;
    }
    void BeginTrip(Trip next,double seconds)
    {
        if (next!=Trip.Runup) nextWindow = IntPtr.Zero;
        if (next!=Trip.Climb) caught = false;
        if (next!=Trip.Perch && next!=Trip.Ground && next!=Trip.Walk) skid = 0;
        previousTop = null;
        lean = 0;
        trip = next;
        tripStart = new Point(px,py);
        duration = seconds;
        elapsed = 0;
        sway.Angle = 0;
        viewport.Clip = null;
    }
    void Fall(double dx=0)
    {
        departed = support;
        velocity = new Vector(dx,0);
        support = IntPtr.Zero;
        BeginTrip(Trip.Fall,1);
    }
    // Integrate in small steps even when a frame is late. Coordinates are physical pixels.
    void Fly(double dt,Rect area)
    {
        int count = Math.Max(1,(int)Math.Ceiling(dt*120));
        double h = dt/count, s = Span;
        for (int i=0; i<count; i++) {
            double oldY = py;
            px += velocity.X*h;
            py += velocity.Y*h+850*dpi*h*h;
            velocity.Y += 1700*dpi*h;
            if (Math.Abs(velocity.X)>1) facing.ScaleX = Math.Sign(velocity.X);
            if (px<area.Left || px>area.Right-s) {
                px = Math.Max(area.Left,Math.Min(area.Right-s,px));
                velocity.X = 0;
            }
            if (py<area.Top) { py = area.Top; velocity.Y = Math.Max(0,velocity.Y); }
            if (velocity.Y<0) continue;
            double center = px+s/2;
            if (useWindows) foreach (Ledge w in ledges) {
                if (w.Area!=area || w.Id==departed) continue;
                double feet = w.Frame.Top-s*Sole, hands = w.Frame.Top-s*.30;
                if (oldY<=feet && py>=feet && center>=w.Left && center<=w.Right) {
                    support = w.Id;
                    fraction = Math.Max(0,Math.Min(1,(px-w.Left)/Math.Max(1,w.Right-w.Left-s)));
                    py = feet;
                    jumped = true;
                    impact = Math.Min(1,velocity.Y/(1450*dpi));
                    skid = velocity.X*.055;
                    BeginTrip(Trip.Perch,3+impact*2);
                    return;
                }
                bool left = center<w.Left;
                double gap = left ? w.Left-center : center-w.Right;
                if (oldY<=hands && py>=hands && gap>=0 && gap<=(Grip-.5)*s &&
                    (left ? w.Left==w.Frame.Left : w.Right==w.Frame.Right)) {
                    support = w.Id;
                    fromLeft = left;
                    fraction = left ? 0 : 1;
                    facing.ScaleX = left ? 1 : -1;
                    px = left ? w.Left-s*Grip : w.Right-s*(1-Grip);
                    py = hands;
                    caught = jumped = true;
                    BeginTrip(Trip.Climb,1.15);
                    return;
                }
            }
            if (py>=area.Bottom-s) {
                py = area.Bottom-s;
                impact = Math.Min(1,velocity.Y/(1450*dpi));
                skid = velocity.X*.085;
                BeginTrip(Trip.Ground,1.5+3*impact);
                return;
            }
        }
    }

    bool StartTrip(Rect area,bool drop)
    {
        double s = Span;
        Ledge near = drop ? ledges.Find(w => px+s/2 >= w.Left && px+s/2 <= w.Right &&
            Math.Abs(py+s*Sole-w.Frame.Top)<s*.26) : null;
        if (near != null) {
            support = near.Id;
            fraction = Math.Max(0,Math.Min(1,(px-near.Left)/Math.Max(1,near.Right-near.Left-s)));
            jumped = true;
            BeginTrip(Trip.Perch,5);
        } else {
            if (!requested && (delay>0 || manual || released || settling || reaction.HasValue || following || Tired ||
                (mode!=Mode.Run && mode!=Mode.Idle && mode!=Mode.Sit))) return false;
            var choices = ledges.FindAll(w => w.Area == area);
            var others = areas.FindAll(a => a != area);
            jumped = false;
            switchingScreen = !requested && others.Count>0 && (stayed>=2 || (stayed>0 && random.Next(2)==0));
            stayed = switchingScreen ? 0 : stayed+1;
            if (switchingScreen) {
                Rect a = others[random.Next(others.Count)];
                tripTarget = new Point(a.Left+(a.Width-s)/2,a.Bottom-s);
                BeginTrip(Trip.Cross,Math.Min(8,Math.Max(1,(tripTarget-new Point(px,py)).Length/(2*TravelSpeed))));
            } else if (choices.Count>0 && (requested || random.Next(5)!=0)) {
                var fresh = choices.FindAll(l => l.Id!=previousWindow);
                Ledge w = fresh.Count>0 ? fresh[random.Next(fresh.Count)] : choices[0];
                if (requested) {
                    foreach (var item in choices)
                        if (Math.Abs(item.Frame.Left+item.Frame.Width/2-px)<Math.Abs(w.Frame.Left+w.Frame.Width/2-px)) w = item;
                }
                previousWindow = w.Id;
                support = w.Id;
                bool left = w.Left == w.Frame.Left && w.Left-s>=area.Left;
                bool right = w.Right == w.Frame.Right && w.Right+s<=area.Right;
                fromLeft = left && (!right || px < w.Frame.Left+w.Frame.Width/2);
                fraction = fromLeft ? 0 : 1;
                if (left || right) BeginTrip(Trip.Approach,Math.Min(5,Math.Max(.8,Math.Abs(px-(fromLeft?w.Left:w.Right))/TravelSpeed)));
                else { nextWindow = w.Id; BeginTrip(Trip.Runup,.48); }
            } else {
                fromLeft = random.Next(2)==0;
                tripTarget = new Point(fromLeft ? area.Left : area.Right-s,area.Top+(area.Height-s)/2);
                BeginTrip(Trip.Cross,Math.Min(5,Math.Max(1,Math.Abs(tripTarget.X-px)/TravelSpeed)));
            }
        }
        userTrip = requested || near != null;
        requested = released = following = manual = false;
        destination = null;
        boredom = Math.Max(0,boredom-20);
        return true;
    }

    bool AdvanceTrip(double dt,Rect area)
    {
        if (!useWindows && trip==Trip.None) return false;
        delay -= dt;
        bool drop = dropped;
        dropped = false;
        if (trip == Trip.None && !StartTrip(area,drop)) return false;
        if (alwaysOnTop && trip==Trip.HideBehind) Fall();
        var w = ledges.Find(item => item.Id == support);
        if (support != IntPtr.Zero && w == null) Fall();
        if (trip==Trip.Fall && elapsed==0) {
            double v = velocity.Y, gravity = 1700*dpi;
            double dropHeight = Math.Max(0,area.Bottom-Span-py);
            duration = Math.Max(.12,(Math.Sqrt(v*v+2*gravity*dropHeight)-v)/gravity);
        }
        elapsed += dt;
        bool done = elapsed >= duration;
        double sample = Math.Min(1,elapsed/duration)*(FramesPerClip-1);
        int index = (int)sample;
        Pose glide = poses[(int)Reaction.Glide,index];
        Pose nextSample = poses[(int)Reaction.Glide,Math.Min(index+1,FramesPerClip-1)];
        double t = glide.X+(nextSample.X-glide.X)*(sample-index), s = Span;
        Point previousPosition = new Point(px,py);
        mode = Mode.Run;
        double slide = 1-Math.Pow(Math.Max(0,1-elapsed/.32),2);
        if (w != null) {
            double top = w.Frame.Top, edge = top-s*Sole;
            double grip = Grip;
            double side = fromLeft ? w.Left-s*grip : w.Right-s*(1-grip);
            double baseY = caught ? top-s*.30 : Math.Min(w.Area.Bottom-s,top+Math.Min(s*1.4,w.Frame.Height*.5)-s/2);
            double length = Math.Max(0,w.Right-w.Left-s), x = w.Left+length*fraction;
            if (trip==Trip.Walk || trip==Trip.Perch || trip==Trip.Runup) {
                lean *= Math.Exp(-6*dt);
                if (previousTop.HasValue) {
                    Vector delta = w.Frame.TopLeft-previousTop.Value;
                    lean = Math.Max(-.32,Math.Min(.32,lean+delta.X/s*.48));
                    if (delta.Length>s*1.15) {
                        Fall(Math.Max(-650*dpi,Math.Min(650*dpi,delta.X*2)));
                        mode = Mode.Idle;
                        return true;
                    }
                }
                previousTop = w.Frame.TopLeft;
                sway.Angle = -lean*180/Math.PI;
            }
            switch (trip) {
                case Trip.Approach:
                    facing.ScaleX = side >= tripStart.X ? 1 : -1;
                    px = tripStart.X+(side-tripStart.X)*t;
                    py = tripStart.Y+(baseY-tripStart.Y)*t;
                    if (done) BeginTrip(Trip.Climb,1.65);
                    break;
                case Trip.Climb:
                    facing.ScaleX = fromLeft ? 1 : -1;
                    px = side+(x-side)*Math.Max(0,(t-.68)/.32);
                    py = baseY+(edge-baseY)*Math.Min(1,t*1.25);
                    sway.Angle = -facing.ScaleX*glide.Y*180/Math.PI;
                    if (done) BeginTrip(Trip.Walk,Math.Max(1.2,Math.Min(7,length/TravelSpeed)));
                    break;
                case Trip.Runup:
                    Ledge dest = ledges.Find(l => l.Id==nextWindow);
                    if (dest==null) { Fall(); mode = Mode.Idle; return true; }
                    double sign = dest.Frame.Left+dest.Frame.Width/2>=tripStart.X ? 1 : -1;
                    facing.ScaleX = sign;
                    bool onLedge = dest.Id!=w.Id;
                    double originX = onLedge ? x : tripStart.X;
                    double progress = Math.Min(1,elapsed/duration);
                    double push = progress<.4 ? -Math.Sin(progress/.4*Math.PI/2) : Math.Pow((progress-.4)/.6,2)-1;
                    double low = onLedge ? w.Left : area.Left;
                    double high = (onLedge ? w.Right : area.Right)-s;
                    double room = sign>0 ? originX-low : high-originX;
                    double advance = Math.Max(0,.46*s-room)*progress*progress;
                    px = Math.Min(high,Math.Max(low,originX+sign*(Math.Min(.46*s,room)*push+advance)));
                    if (onLedge) py = edge;
                    if (done) {
                        support = dest.Id;
                        fromLeft = sign>0;
                        fraction = fromLeft ? 0 : 1;
                        BeginTrip(Trip.Jump,1.25);
                    }
                    break;
                case Trip.Jump:
                    Pose jump = poses[(int)Reaction.Leap,TripFrame];
                    facing.ScaleX = x >= tripStart.X ? 1 : -1;
                    px = tripStart.X+(x-tripStart.X)*jump.X;
                    double headroom = Math.Max(0,Math.Min(tripStart.Y,edge)-w.Area.Top);
                    double height = Math.Min(s,headroom/.85);
                    py = tripStart.Y+(edge-tripStart.Y)*jump.X-height*jump.Y;
                    sway.Angle = -facing.ScaleX*jump.Angle*180/Math.PI;
                    if (done) {
                        skid = Math.Min(length*.55,Math.Abs(x-tripStart.X)*.1);
                        BeginTrip(Trip.Walk,Math.Max(1.2,Math.Min(7,length/TravelSpeed)));
                    }
                    break;
                case Trip.Walk:
                    if (length < 2*dpi) mode = Mode.Idle;
                    facing.ScaleX = fromLeft ? 1 : -1;
                    double walked = (length-Math.Min(length,skid))*t+Math.Min(length,skid)*slide;
                    px = w.Left+(fromLeft ? walked : length-walked);
                    py = edge;
                    if (done) { skid = 0; fraction = fromLeft ? 1 : 0; BeginTrip(Trip.Perch,4.8); }
                    break;
                case Trip.Perch:
                    mode = Mode.Sit;
                    px = Math.Min(w.Right-s,Math.Max(w.Left,x+skid*slide));
                    double u = (double)TripFrame/(FramesPerClip-1);
                    double weight = Math.Min(1,Math.Min(u,1-u)/.12);
                    py = edge+s*(femme ? .26*weight*weight*(3-2*weight) : .14);
                    if (slide>=1 && skid!=0) {
                        fraction = Math.Max(0,Math.Min(1,(px-w.Left)/Math.Max(1,length)));
                        skid = 0;
                    }
                    if (done) {
                        Ledge next = null;
                        foreach (var candidate in ledges)
                            if (candidate.Id != w.Id && candidate.Area == w.Area &&
                                (next==null || Math.Abs(candidate.Left-x)<Math.Abs(next.Left-x))) next = candidate;
                        if (!jumped && next != null) {
                            jumped = true;
                            nextWindow = next.Id;
                            fraction = Math.Max(0,Math.Min(1,(px-w.Left)/Math.Max(1,length)));
                            BeginTrip(Trip.Runup,.48);
                        } else if (alwaysOnTop) { mode = Mode.Idle; Fall(); }
                        else { mode = Mode.Idle; BeginTrip(Trip.HideBehind,2.8); }
                    }
                    break;
                case Trip.HideBehind:
                    mode = Mode.Idle;
                    px = x;
                    double offset = femme ? .14*(1-sample/(FramesPerClip-1)) : 0;
                    py = edge+s*(poses[(int)Reaction.Cover,TripFrame].Y-offset);
                    py = Math.Min(w.Area.Bottom-s,py);
                    viewport.Clip = new RectangleGeometry(new Rect(0,0,Width,Math.Max(0,(top-py)/dpi)));
                    if (done) Fall();
                    break;
            }
            px = Math.Max(w.Area.Left,Math.Min(w.Area.Right-s,px));
            py = Math.Max(w.Area.Top,Math.Min(w.Area.Bottom-s,py));
        } else {
            switch (trip) {
                case Trip.Fall:
                    mode = Mode.Idle;
                    Pose fall = poses[(int)Reaction.Drop,TripFrame];
                    sway.Angle = -facing.ScaleX*fall.Angle*180/Math.PI;
                    Fly(dt,area);
                    break;
                case Trip.Ground:
                    px = Math.Max(area.Left,Math.Min(area.Right-s,tripStart.X+skid*slide));
                    sway.Angle = -facing.ScaleX*impact*.17*Math.Sin(Math.PI*Math.Min(1,elapsed/LandTime))*180/Math.PI;
                    mode = Mode.Sit;
                    py = area.Bottom-s;
                    if (done) { mode = Mode.Idle; CancelTrip(); }
                    break;
                case Trip.Cross:
                    if (switchingScreen && !areas.Exists(a => a.Contains(tripTarget))) { CancelTrip(); return false; }
                    facing.ScaleX = tripTarget.X >= tripStart.X ? 1 : -1;
                    px = tripStart.X+(tripTarget.X-tripStart.X)*t;
                    py = tripStart.Y+(tripTarget.Y-tripStart.Y)*t;
                    if (done) BeginTrip(switchingScreen ? Trip.Ground : Trip.Cling,switchingScreen ? 4 : 2.2);
                    break;
                case Trip.Cling:
                    mode = Mode.Idle;
                    facing.ScaleX = fromLeft ? -1 : 1;
                    sway.Angle = -facing.ScaleX*glide.Y*180/Math.PI;
                    py = tripStart.Y+s*.25*t;
                    if (done) Fall();
                    break;
            }
        }
        if (mode == Mode.Run) {
            double distance = (new Point(px,py)-previousPosition).Length;
            phase += Math.Min(distance/Span*12,dt*21);
        }
        remaining = 1;
        return true;
    }

    void CheckPhysics()
    {
        var area = new Rect(0,0,1800,1000);
        femme = true;
        foreach (double scale in new[]{1.0,1.5,2.0}) {
            foreach (double ratio in new[]{.85,1,1.2}) {
                CancelTrip();
                dpi = scale;
                Height = 120;
                Width = Height*ratio;
                double s = Span;
                var ledge = new Ledge { Id=new IntPtr(5),Area=area,Frame=new Rect(600,500,700,350),Left=600,Right=1300 };
                ledges.Clear();
                ledges.Add(ledge);
                px = 600-s*.65;
                py = 20;
                Fall();
                for (int i=0; i<100 && trip==Trip.Fall; i++) AdvanceTrip(1.0/60,area);
                if (trip!=Trip.Climb || Math.Abs(px+s*(.5+.225*ratio)-600)>.01) throw new InvalidOperationException("Grip");
                for (int i=0; i<100 && trip==Trip.Climb; i++) AdvanceTrip(1.0/60,area);
                if (trip!=Trip.Walk || Math.Abs(py+s*.95-500)>.01) throw new InvalidOperationException("Sole");
                AdvanceTrip(1.0/60,area);
                ledge.Frame.Offset(s*.52,0);
                AdvanceTrip(1.0/60,area);
                if (Math.Abs(lean)<.1) throw new InvalidOperationException("Balance");
                ledge.Frame.Offset(-s*1.52,0);
                AdvanceTrip(1.0/60,area);
                if (trip!=Trip.Fall) throw new InvalidOperationException("Slip");
            }
        }
        ledges.Clear();
        dpi = 1;
        Width = Height = 120;
        foreach (int hz in new[]{30,60,120,144}) {
            CancelTrip();
            px = 200; py = 480;
            Fall(900);
            for (int i=0; i<hz; i++) AdvanceTrip(1.0/hz,area);
            if (trip!=Trip.Ground || Math.Abs(px-894)>14 || py!=880)
                throw new InvalidOperationException("Throw and slide");
        }
        CancelTrip();
        femme = false;
    }

    void CheckDesktop()
    {
        ResetPlan();
        mode = Mode.Idle;
        energy = 75;
        var area = new Rect(0,0,1300,900);
        areas.Add(area);
        var ledge = new Ledge { Id=new IntPtr(1), Area=area, Frame=new Rect(180,260,420,440), Left=180, Right=600 };
        ledges.Add(ledge);
        ledges.Add(new Ledge { Id=new IntPtr(2), Area=area, Frame=new Rect(750,340,410,340), Left=750, Right=1160 });
        px = 50; py = 740;
        requested = true;
        var seen = new HashSet<Trip>();
        for (int i=0; i<2000; i++) {
            AdvanceTrip(1.0/60,area);
            seen.Add(trip);
        }
        foreach (var phase in new[]{Trip.Climb,Trip.Walk,Trip.Perch,Trip.Runup,Trip.Jump,Trip.HideBehind,Trip.Fall,Trip.Ground})
            if (!seen.Contains(phase)) throw new System.IO.InvalidDataException(phase.ToString());
        foreach (bool switchMidHide in new[]{false,true}) {
            CancelTrip();
            alwaysOnTop = !switchMidHide;
            px = 250; py = 148;
            dropped = true;
            for (int i=0; i<360; i++) {
                AdvanceTrip(1.0/60,area);
                if (alwaysOnTop && (viewport.Clip!=null || trip==Trip.HideBehind))
                    throw new InvalidOperationException("Priority mode masked the pet");
                if (viewport.Clip!=null) alwaysOnTop = true;
            }
            if (!alwaysOnTop || trip!=Trip.Ground) throw new InvalidOperationException("Priority mode landing");
        }
        alwaysOnTop = false;
        CancelTrip();
        px = 250; py = 148;
        dropped = true;
        AdvanceTrip(.01,area);
        double before = px;
        ledge.Left += 40;
        ledge.Right += 40;
        ledge.Frame.Offset(40,0);
        AdvanceTrip(.01,area);
        if (trip != Trip.Perch || Math.Abs(px-before-40)>.01) throw new System.IO.InvalidDataException("Ride");
        ledges.Clear();
        AdvanceTrip(.01,area);
        if (trip != Trip.Fall) throw new System.IO.InvalidDataException("Fall");
    }
}
