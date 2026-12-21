using System;
using System.IO;
using System.Windows;
using System.Windows.Media;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

sealed partial class Pawsway
{
    // Same order as Reaction in Sources/Behavior.swift.
    enum Reaction { Inspect, Startle, Joy, Sulk, Peek, Stretch, Glide, Leap, Cover, Drop }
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
    int grabs, visits;
    double Slow { get { return .48+.52*Math.Min(1,energy/55); } }
    bool Tired { get { return energy < (night ? 42 : 24); } }
    bool Interested { get { return socialDelay <= 0 && curiosity+bond*.5 >= (still >= 1 ? 70 : 88); } }

    void ShowState()
    {
        string[] labels = { "Энергия","Настроение","Любопытство","Скука","Привязанность" };
        double[] values = { energy,mood,curiosity,boredom,bond };
        for (int i=0; i<values.Length; i++) {
            if (stateMenu.DropDownItems.Count <= i) stateMenu.DropDownItems.Add("").Enabled = false;
            stateMenu.DropDownItems[i].Text = labels[i]+"    "+Math.Round(values[i])+"%";
        }
    }

    void SaveBond()
    {
        try { Registry.SetValue(Key,"Bond",(int)Math.Round(bond*1000)); }
        catch (Exception ex) { Log(ex.ToString()); }
    }

    void UpdateMind(double dt, bool moved, bool near)
    {
        if (last >= nextClockCheck) {
            int hour = DateTime.Now.Hour;
            night = hour < 7 || hour >= 22;
            SaveBond();
            nextClockCheck = last+60;
        }
        still = moved ? 0 : still+dt;
        socialDelay -= dt;
        scareDelay -= dt;
        grabWindow -= dt;
        bool sleeping = mode == Mode.Sleep;
        bool moving = mode == Mode.Run || mode == Mode.Dance || mode == Mode.Grabbed || mode == Mode.Carry;
        double drain = (moving ? .43 : .09)*(night ? 1.8 : 1);
        energy = Math.Min(100,Math.Max(0,energy+dt*(sleeping ? 3.4 : -drain)));
        mood += ((night ? 68 : 82)-mood)*dt/55;
        curiosity = Math.Min(100,curiosity+dt*(moved ? 2.6 : .8));
        boredom = Math.Min(100,Math.Max(0,boredom+dt*(sleeping ? -3 : moving ? .55 : 1.6)));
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

    static readonly double[] Regions = { .18,.56,1,.82,.44,0 };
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
            socialDelay = 38-.31*bond;
            boredom = Math.Max(0,boredom-12);
            destination = cursor;
            remaining = Math.Max(8,mouse.Length/(TravelSpeed*Slow)+2);
        } else {
            int i = visits++ % Regions.Length;
            edgeTrip = i%3 == 2;
            destination = new Point(area.Left+(right-area.Left)*Regions[i],
                                    area.Top+(bottom-area.Top)*((i%2 == 0 ? .72 : .28)-.16*Math.Sin(visits*2.4)));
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
