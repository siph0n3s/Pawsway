using System;
using System.Windows.Media;
using System.Windows.Media.Effects;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

sealed partial class Pawsway
{
    struct Look {
        public int Size, Width, Effect, Strength;
        public Look(int size,int width,int effect,int strength) {
            Size = Math.Max(60,Math.Min(220,size));
            Width = Math.Max(85,Math.Min(120,width));
            Effect = effect>=0 && effect<=2 ? effect : 0;
            Strength = Math.Max(0,Math.Min(100,strength));
        }
        public static Look Read(object saved,object legacy) {
            string[] parts = (saved as string ?? "").Split(',');
            int a,b,c,d;
            if (parts.Length==4 && int.TryParse(parts[0],out a) && int.TryParse(parts[1],out b)
                && int.TryParse(parts[2],out c) && int.TryParse(parts[3],out d))
                return new Look(a,b,c,d);
            return new Look(Object.Equals(legacy,0) ? 70 : Object.Equals(legacy,2) ? 140 : 100,100,0,70);
        }
        public override string ToString() { return Size+","+Width+","+Effect+","+Strength; }
    }

    static void CheckLooks()
    {
        if (Look.Read(null,0).Size!=70 || Look.Read(null,1).Size!=100 || Look.Read(null,2).Size!=140 ||
            Look.Read("900,50,9,-1",1).ToString()!="220,85,0,0" || Look.Read("1,2",1).Size!=100 ||
            Look.Read(new Look(130,110,1,70).ToString(),0).ToString()!="130,110,1,70")
            throw new InvalidOperationException("Appearance settings");
    }

    Look look;
    Forms.Form editor;
    string SkinKey { get { return currentFile==null ? "Builtin."+SkinNames[currentSkin] :
        "Custom."+System.IO.Path.GetFileName(currentFile); } }
    string LookKey { get { return "Look."+SkinKey; } }

    void LoadLook()
    {
        ApplyLook(Look.Read(Registry.GetValue(Key,LookKey,null),Registry.GetValue(Key,"Size",1)));
    }

    void ApplyLook(Look value)
    {
        look = value;
        double height = value.Size*1.2, width = height*value.Width/100;
        if (Height!=height || Width!=width) {
            CancelChase();
            ReleasePet();
            nextRead = 0;
            // Physics uses a square centered on the wider or narrower artwork.
            if (!double.IsNaN(Height)) {
                double delta = (Height-height)*dpi;
                var offset = new System.Windows.Vector(delta/2,delta);
                tripStart += offset;
                tripTarget += offset;
                px += offset.X;
                py += offset.Y;
            }
            Width = width;
            Height = height;
            lastScale = 0;
        }
        if (value.Effect==0 || value.Strength==0) pet.Effect = null;
        else {
            bool glow = value.Effect==2;
            var effect = new DropShadowEffect {
                Color=glow ? Colors.White : Colors.Black, Direction=270,
                ShadowDepth=glow ? 0 : 2, BlurRadius=glow ? 4 : 5, Opacity=value.Strength/100.0
            };
            effect.Freeze();
            pet.Effect = effect;
        }
    }

    void EditLook()
    {
        if (editor!=null) { editor.Activate(); return; }
        string key = LookKey;
        var form = new Forms.Form {
            Text="Внешний вид · "+(currentFile==null ? SkinNames[currentSkin] : System.IO.Path.GetFileName(currentFile)),
            ClientSize=new System.Drawing.Size(454,239),TopMost=true,
            StartPosition=Forms.FormStartPosition.CenterScreen,FormBorderStyle=Forms.FormBorderStyle.FixedDialog,
            MinimizeBox=false,MaximizeBox=false
        };
        form.SuspendLayout();
        editor = form;
        var bars = new Forms.TrackBar[3];
        var numbers = new Forms.NumericUpDown[3];
        var effect = new Forms.ComboBox { Left=138,Top=101,Width=286,DropDownStyle=Forms.ComboBoxStyle.DropDownList };
        effect.Items.AddRange(new object[]{"Нет","Тень","Свечение"});
        form.Controls.Add(effect);
        bool updating = false;
        Action<Look> display = delegate(Look value) {
            updating = true;
            effect.SelectedIndex = value.Effect;
            int[] values = {value.Size,value.Width,value.Strength};
            for (int i=0; i<3; i++) {
                bars[i].Value = values[i];
                numbers[i].Value = values[i];
            }
            bars[2].Enabled = numbers[2].Enabled = value.Effect!=0;
            updating = false;
        };
        Action<Look> change = delegate(Look value) {
            display(value);
            ApplyLook(value);
        };
        Action update = delegate {
            change(new Look(bars[0].Value,bars[1].Value,effect.SelectedIndex,bars[2].Value));
        };
        string[] titles = {"Размер","Ширина","Эффект","Сила эффекта"};
        for (int row=0; row<4; row++) {
            int y = 19+row*42;
            form.Controls.Add(new Forms.Label { Text=titles[row],Left=18,Top=y+3,AutoSize=true });
            if (row==2) continue;
            int index = row==3 ? 2 : row;
            int min = new[]{60,85,0}[index], max = new[]{220,120,100}[index];
            var bar = new Forms.TrackBar { Left=128,Top=y,Width=208,Maximum=max,Minimum=min,
                TickStyle=Forms.TickStyle.None,AutoSize=false,Height=30,AccessibleName=titles[row] };
            var number = new Forms.NumericUpDown { Left=345,Top=y,Width=64,Maximum=max,Minimum=min,AccessibleName=titles[row] };
            bars[index] = bar;
            numbers[index] = number;
            form.Controls.Add(bar);
            form.Controls.Add(number);
            form.Controls.Add(new Forms.Label { Text="%",Left=413,Top=y+3,AutoSize=true });
            bar.ValueChanged += delegate { if (!updating) update(); };
            number.ValueChanged += delegate {
                if (!updating) bar.Value = (int)number.Value;
            };
        }
        effect.SelectedIndexChanged += delegate { if (!updating) update(); };
        display(look);
        var reset = new Forms.Button { Text="Сбросить",Left=18,Top=191,Width=110,Height=30 };
        var preset = new Forms.Button { Text="Для Фамм",Left=138,Top=191,Width=110,Height=30,Visible=femme };
        var done = new Forms.Button { Text="Готово",Left=326,Top=191,Width=110,Height=30 };
        reset.Click += delegate { change(new Look(100,100,0,70)); };
        preset.Click += delegate { change(new Look(130,110,1,70)); };
        done.Click += delegate { form.Close(); };
        form.Controls.AddRange(new Forms.Control[]{reset,preset,done});
        form.AcceptButton = done;
        form.FormClosed += delegate {
            editor = null;
            try { Registry.SetValue(Key,key,look.ToString()); }
            catch (Exception ex) { Log(ex.Message); }
        };
        form.AutoScaleDimensions = new System.Drawing.SizeF(96,96);
        form.AutoScaleMode = Forms.AutoScaleMode.Dpi;
        form.ResumeLayout(true);
        form.Show();
    }
}
