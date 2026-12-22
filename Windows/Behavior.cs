using System;
using System.IO;
using System.Windows;
using System.Windows.Media;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

sealed partial class Pawsway
{
    // Same order as Reaction in Sources/Behavior.swift.
    enum Reaction { Inspect, Startle, Joy, Sulk, Peek, Stretch, Glide, Leap, Cover, Drop, Listen }
    struct Pose {
        public float Duration, X, Y, Angle, Scale;
    }
    static Pose[,] LoadReactions()
    {
        int count = Enum.GetValues(typeof(Reaction)).Length;
        var poses = new Pose[count,FramesPerClip];
        using (var reader = new BinaryReader(typeof(Pawsway).Assembly.GetManifestResourceStream("Reactions.bin"))) {
            for (int i=0; i<count; i++)
                for (int j=0; j<FramesPerClip; j++)
                    poses[i,j] = new Pose { Duration=reader.ReadSingle(), X=reader.ReadSingle(),
                        Y=reader.ReadSingle(), Angle=reader.ReadSingle(), Scale=reader.ReadSingle() };
            if (reader.BaseStream.Position != reader.BaseStream.Length) throw new InvalidDataException("Reactions.bin");
        }
        return poses;
    }
    readonly Pose[,] poses = LoadReactions();
    readonly ScaleTransform stretch = new ScaleTransform();
    readonly TranslateTransform shift = new TranslateTransform();
    readonly Forms.ToolStripMenuItem stateMenu = new Forms.ToolStripMenuItem("Состояние");
    Reaction? reaction;
    bool manual, edgeTrip, settling, released, night;
    double recoilStart, lift, nextClockCheck;
    double energy = 75, mood = 85, curiosity = 62, boredom = 25, bond = 45;
    double still, socialDelay, scareDelay, grabWindow;
    int grabs, visits, lastEdge = -5;
    readonly Random random = new Random();
    readonly System.Collections.Generic.Queue<Point> recent = new System.Collections.Generic.Queue<Point>();
    Vector dragVelocity;
    double swing, pace, travel, extraDelay;
    bool longHold;

    double Stride(double dt,double distance,double limit)
    {
        double acceleration = limit*4.5;
        double target = Math.Min(limit,Math.Sqrt(2*acceleration*Math.Max(0,distance)));
        pace += Math.Max(-acceleration*dt,Math.Min(acceleration*dt,target-pace));
        return Math.Min(distance,pace*dt);
    }
    Mode? lastExtra;
    string bondKey;
    sealed class Profile {
        public readonly string Name;
        public readonly double Social, Activity, Rhythm;
        public Profile(string name,double social,double activity,double rhythm) {
            Name = name; Social = social; Activity = activity; Rhythm = rhythm;
        }
    }
    static readonly Profile[] profiles = {
        new Profile("Следопыт",0,1,.52), new Profile("Ласковый",12,.87,.44),
        new Profile("Мечтатель",-6,.73,.32), new Profile("Непоседа",4,1.22,.74),
        new Profile("Артистка",7,1.04,.87)
    };
    Profile profile = profiles[0];

    void LoadPersonality()
    {
        string key = "Bond."+SkinKey;
        if (key==bondKey) return;
        SaveBond();
        object legacy = bondKey==null ? Registry.GetValue(Key,"Bond",null) : null;
        bondKey = key;
        object stored = Registry.GetValue(Key,key,legacy ?? 45000);
        bond = stored is int ? Math.Max(0,Math.Min(100,(int)stored/1000.0)) : 45;
        if (legacy!=null) {
            SaveBond();
            Registry.SetValue(Key,"Bond",45000);
        }
        int id = currentSkin;
        if (currentFile!=null) {
            id = 0;
            foreach (byte b in System.Text.Encoding.UTF8.GetBytes(Path.GetFileName(currentFile)))
                id = (id*31+b)%profiles.Length;
        }
        profile = profiles[id];
        energy = 75; mood = 85; curiosity = 62; boredom = 25;
        still = socialDelay = scareDelay = grabWindow = extraDelay = 0;
        grabs = visits = stayed = 0;
        lastEdge = -5;
        previousWindow = IntPtr.Zero;
        lastExtra = null;
        recent.Clear();
        delay = 6;
    }
    double Slow { get { return .48+.52*Math.Min(1,energy/55); } }
    bool Tired { get { return energy < (night ? 42 : 24); } }
    bool Interested { get { return socialDelay <= 0 && curiosity+bond*.5+profile.Social >= (still >= 1 ? 70 : 88); } }

    void ShowState()
    {
        stateMenu.Text = "Состояние · "+profile.Name;
        string[] labels = { "Энергия","Настроение","Любопытство","Скука","Привязанность" };
        double[] values = { energy,mood,curiosity,boredom,bond };
        for (int i=0; i<values.Length; i++) {
            if (stateMenu.DropDownItems.Count <= i) stateMenu.DropDownItems.Add("").Enabled = false;
            stateMenu.DropDownItems[i].Text = labels[i]+"    "+Math.Round(values[i])+"%";
        }
    }

    void SaveBond()
    {
        if (bondKey==null) return;
        try { Registry.SetValue(Key,bondKey,(int)Math.Round(bond*1000)); }
        catch (Exception ex) { Log(ex.ToString()); }
    }

    void UpdateMind(double dt, bool moved, bool near)
    {
        if (last >= nextClockCheck) {
            SaveBond();
            nextClockCheck = last+60;
        }
        still = moved ? 0 : still+dt;
        extraDelay -= dt;
        socialDelay -= dt;
        scareDelay -= dt;
        grabWindow -= dt;
        bool sleeping = mode == Mode.Sleep;
        bool moving = mode == Mode.Run || mode == Mode.Dance || mode == Mode.Grabbed || mode == Mode.Carry;
        double drain = (moving ? .43 : .09)*(night ? 1.8 : 1);
        energy = Math.Min(100,Math.Max(0,energy+dt*(sleeping ? 3.4 : -drain)));
        mood += ((night ? 68 : 82)-mood)*dt/55;
        curiosity = Math.Min(100,curiosity+dt*profile.Activity*(moved ? 2.6 : .8));
        boredom = Math.Min(100,Math.Max(0,boredom+dt*(sleeping ? -3 : moving ? .55 : 1.6*profile.Activity)));
        if (near && !sleeping && grabs < 3) bond = Math.Min(100,bond+dt*.014);
        if (grabWindow <= 0) grabs = 0;
    }

    void Contact()
    {
        grabs++;
        grabWindow = 12;
        scareDelay = 5;
        boredom = 0;
        if (grabs == 1) {
            mood = Math.Min(100,mood+9);
            bond = Math.Min(100,bond+.6);
        } else {
            mood = Math.Max(0,mood-14);
            socialDelay = 15;
        }
    }

    void ResetPlan()
    {
        if (cue == Cue.Writing) ClickThrough(false);
        pace = 0;
        cue = Cue.None;
        quietLeft = null;
        accessory.Source = null;
        CancelTrip();
        sitTime = 0;
        reaction = null;
        edgeTrip = manual = settling = released = following = false;
        destination = null;
        stretch.ScaleX = stretch.ScaleY = 1;
        shift.X = shift.Y = sway.Angle = 0;
    }

    void React(Reaction kind)
    {
        ResetPlan();
        reaction = kind;
        recoilStart = px;
        mode = kind == Reaction.Inspect || kind == Reaction.Sulk ? Mode.Sit : Mode.Idle;
        remaining = poses[(int)kind,0].Duration;
    }

    void AnimateReaction(Rect area,double right)
    {
        Reaction kind = reaction.Value;
        if (remaining <= 0) {
            ResetPlan();
            if (kind == Reaction.Joy) { mode = Mode.Dance; remaining = 4; }
            else { mode = Mode.Idle; remaining = 1.5; }
            return;
        }
        double t = 1-remaining/poses[(int)kind,0].Duration;
        Pose pose = poses[(int)kind,Math.Min(FramesPerClip-1,(int)(t*FramesPerClip))];
        if (kind == Reaction.Startle)
            px = Math.Min(right,Math.Max(area.Left,recoilStart+facing.ScaleX*Span*.85*pose.X));
        lift = Math.Min(Math.Max(0,py-area.Top),Span*pose.Y);
        py -= lift;
        stretch.ScaleX = 1/Math.Sqrt(pose.Scale);
        stretch.ScaleY = pose.Scale;
        sway.Angle = -pose.Angle*facing.ScaleX*180/Math.PI;
        shift.X = kind == Reaction.Peek ? pose.X*Width*facing.ScaleX : 0;
        shift.Y = Height*.42*(1-pose.Scale);
    }

    Point Explore(Rect area,double right,double bottom,Point cursor)
    {
        double w = right-area.Left, h = bottom-area.Top;
        double length = Math.Max(1,new Vector(w,h).Length);
        double desired = (.18+energy*.004)*profile.Activity;
        edgeTrip = visits-lastEdge>=3 && (visits-lastEdge>=9 || random.NextDouble()<curiosity/280);
        Point start = new Point(px,py), best = start;
        double high = double.NegativeInfinity;
        for (int i=0; i<20; i++) {
            double u = edgeTrip ? random.Next(2) : .04+random.NextDouble()*.92;
            Point point = new Point(area.Left+w*u,area.Top+h*random.NextDouble());
            Point center = point+new Vector(Span/2,Span/2);
            double d = (point-start).Length/length;
            double fresh = 1;
            foreach (Point old in recent) fresh = Math.Min(fresh,(point-old).Length/length);
            double score = 3*Math.Min(.4,fresh)-2*Math.Abs(d-desired)+random.NextDouble()*.24;
            if ((cursor-center).Length<Span*1.35) score -= 2;
            if (d<.13) score -= 1;
            if (useWindows) {
                var tile = new Rect(point,new Size(Span,Span));
                Point mid = start+(center-start)*.5;
                if (ledges.Exists(l => l.Frame.IntersectsWith(tile))) score -= 1.3;
                if (ledges.Exists(l => l.Frame.Contains(mid))) score -= .45;
            }
            if (score>high) { high = score; best = point; }
        }
        if (edgeTrip) lastEdge = visits;
        visits++;
        recent.Enqueue(start);
        if (recent.Count>8) recent.Dequeue();
        return best;
    }

    void Decide(Rect area,double right,double bottom,Point cursor,Vector mouse)
    {
        if (intro) { intro = false; mode = Mode.Drink; remaining = DrinkDuration; return; }
        manual = false;
        if (released) {
            released = false;
            if (grabs >= 3) {
                facing.ScaleX = mouse.X >= 0 ? -1 : 1;
                React(Reaction.Sulk);
                return;
            }
            if (longHold && !Tired) {
                facing.ScaleX = mouse.X>=0 ? 1 : -1;
                React(Reaction.Inspect);
                return;
            }
            if (grabs == 1 && mood > 65 && !Tired) { React(Reaction.Joy); return; }
        }
        if (mode == Mode.Sleep) { React(Reaction.Stretch); return; }
        if (settling) {
            ResetPlan();
            mode = Mode.Sleep;
            remaining = night ? 16 : 12;
            return;
        }
        if (destination.HasValue || Tired) { Rest(); return; }
        following = area.Contains(cursor) && Interested;
        if (following) {
            curiosity = Math.Max(0,curiosity-30);
            socialDelay = 38-.31*bond-profile.Social*.4;
            boredom = Math.Max(0,boredom-12);
            destination = cursor;
            remaining = Math.Max(8,mouse.Length/(TravelSpeed*Slow)+2);
        } else {
            destination = Explore(area,right,bottom,cursor);
            remaining = new Vector(right-area.Left,bottom-area.Top).Length/(TravelSpeed*Slow)+2;
        }
    }

    // Start.cmd runs this before accepting a new build. No settings or cursor writes.
    void CheckBehavior()
    {
        nextClockCheck = double.MaxValue;
        Width = Height = 120;
        px = py = 300;
        speed = 125;
        var area = new Rect(0,0,1000,700);
        var cursor = new Point(620,360);
        var delta = new Vector(260,0);
        for (int i=0; i<150; i++) UpdateMind(1.0/60,false,false);
        Decide(area,880,580,cursor,delta);
        if (!following || curiosity > 50) throw new InvalidDataException("Curiosity");
        ResetPlan();
        Contact();
        released = true;
        Decide(area,880,580,cursor,delta);
        if (reaction != Reaction.Joy) throw new InvalidDataException("Joy");
        Contact();
        Contact();
        released = true;
        Decide(area,880,580,cursor,delta);
        if (reaction != Reaction.Sulk) throw new InvalidDataException("Sulk");
        energy = 20;
        Rest();
        if (!settling) throw new InvalidDataException("Fatigue");
        Decide(area,880,580,cursor,delta);
        if (mode != Mode.Sleep) throw new InvalidDataException("Sleep");
        Decide(area,880,580,cursor,delta);
        if (reaction != Reaction.Stretch) throw new InvalidDataException("Stretch");
    }
}
