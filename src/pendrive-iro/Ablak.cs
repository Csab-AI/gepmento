// Gépmentő pendrive-író – a felület (WinForms, .NET Framework 4.8, Windows 10/11).
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows.Forms;

namespace Gepmento
{
    public class Ablak : Form, IJelzo
    {
        readonly Manifest lista;
        readonly string listaForras;
        readonly ComboBox lemezek = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Dock = DockStyle.Fill };
        readonly Button frissit = new Button { Text = "Frissítés", AutoSize = true };
        readonly Label lemezInfo = new Label { AutoSize = true, MaximumSize = new Size(760, 0) };
        readonly RadioButton modFrissit = new RadioButton { Text = "Frissítés: a Ventoy és a Gépmentő fájljai frissülnek, a pendrive többi tartalma megmarad", AutoSize = true };
        readonly RadioButton modUj = new RadioButton { Text = "Teljes újraírás: a pendrive-on MINDEN törlődik", AutoSize = true };
        readonly CheckedListBox elemek = new CheckedListBox { CheckOnClick = true, Dock = DockStyle.Fill, Height = 150, IntegralHeight = false };
        readonly Label meret = new Label { AutoSize = true };
        readonly Button indit = new Button { Text = "Pendrive elkészítése", AutoSize = true, Padding = new Padding(10, 4, 10, 4) };
        readonly Button megszakit = new Button { Text = "Megszakítás", AutoSize = true, Enabled = false };
        readonly Label lepes = new Label { AutoSize = true, Font = new Font("Segoe UI", 10f, FontStyle.Bold) };
        readonly ProgressBar sav = new ProgressBar { Dock = DockStyle.Fill, Height = 22, Maximum = 1000 };
        readonly Label reszlet = new Label { AutoSize = true };
        readonly TextBox naplo = new TextBox { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, Dock = DockStyle.Fill, Height = 150, Font = new Font("Consolas", 9f) };
        CancellationTokenSource stop;
        Thread szal;
        List<UsbLemez> talalt = new List<UsbLemez>();

        public Ablak(Manifest m, string forras)
        {
            lista = m; listaForras = forras;
            Text = "Gépmentő – pendrive-író";
            Font = new Font("Segoe UI", 9.5f);
            AutoScaleMode = AutoScaleMode.Dpi;
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(820, 760);
            MinimumSize = new Size(700, 640);

            var t = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, Padding = new Padding(16), AutoScroll = true };
            Controls.Add(t);
            Action<Control> sor = c => { t.RowStyles.Add(new RowStyle(SizeType.AutoSize)); t.Controls.Add(c); };
            sor(new Label { Text = "Gépmentő – pendrive-író", AutoSize = true, Font = new Font("Segoe UI", 16f, FontStyle.Bold) });
            sor(new Label
            {
                AutoSize = true, MaximumSize = new Size(780, 0), Margin = new Padding(3, 4, 3, 10),
                Text = "Elkészíti a Gépmentő pendrive-ot: Ventoy, Linux Mint és antiX rendszerek, helyi AI-modellek és a Gépmentő telepítője. "
                     + "Minden a hivatalos forrásból töltődik le, és ellenőrzőösszeggel ellenőrizve kerül a pendrive-ra. Legalább 32 GB-os pendrive kell a teljes készlethez."
            });

            sor(Cim("1. Melyik pendrive?"));
            var lsor = new TableLayoutPanel { ColumnCount = 2, Dock = DockStyle.Fill, AutoSize = true };
            lsor.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100)); lsor.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            lsor.Controls.Add(lemezek, 0, 0); lsor.Controls.Add(frissit, 1, 0);
            sor(lsor);
            sor(lemezInfo);
            sor(modFrissit); sor(modUj);

            sor(Cim("2. Mi kerüljön rá?"));
            foreach (var e in lista.Elemek) elemek.Items.Add(new Elem(e), e.Alapbol);
            sor(elemek);
            sor(meret);

            var gombok = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0, 10, 0, 6) };
            gombok.Controls.Add(indit); gombok.Controls.Add(megszakit);
            sor(gombok);
            sor(lepes); sor(sav); sor(reszlet);
            sor(naplo);
            var lab = new LinkLabel { Text = "Nyílt forrás (GPL-3.0): github.com/Csab-AI/gepmento  ·  Darabos Csaba", AutoSize = true };
            lab.LinkClicked += (s, e) => System.Diagnostics.Process.Start("https://github.com/Csab-AI/gepmento");
            sor(lab);

            frissit.Click += (s, e) => LemezekBetolt();
            lemezek.SelectedIndexChanged += (s, e) => LemezValtozott();
            elemek.ItemCheck += (s, e) => BeginInvoke((Action)MeretFrissit);
            modFrissit.CheckedChanged += (s, e) => MeretFrissit();
            indit.Click += (s, e) => Indit();
            megszakit.Click += (s, e) => { if (stop != null) { stop.Cancel(); Naplo("Megszakítás kérve – a futó lépés végén áll meg."); } };
            FormClosing += Bezaras;
            Shown += (s, e) => { Naplo("Letöltési lista: " + listaForras + " (" + lista.VentoyMappa + ")"); LemezekBetolt(); };
        }

        static Label Cim(string s) { return new Label { Text = s, AutoSize = true, Font = new Font("Segoe UI", 11f, FontStyle.Bold), Margin = new Padding(3, 12, 3, 4) }; }

        class Elem
        {
            public readonly Letoltendo E;
            public Elem(Letoltendo e) { E = e; }
            public override string ToString() { return string.Format("{0}  ({1:0.0} GB)", E.Cim, E.Meret / 1e9); }
        }

        UsbLemez Kivalasztott { get { return lemezek.SelectedIndex >= 0 && lemezek.SelectedIndex < talalt.Count ? talalt[lemezek.SelectedIndex] : null; } }
        List<Letoltendo> Valasztott { get { return elemek.CheckedItems.Cast<Elem>().Select(x => x.E).ToList(); } }

        void LemezekBetolt()
        {
            Cursor = Cursors.WaitCursor;
            try
            {
                talalt = Lemezek.Usb();
                lemezek.Items.Clear();
                foreach (var l in talalt) lemezek.Items.Add(l.Felirat());
                if (talalt.Count == 0) lemezInfo.Text = "Nem találok USB-pendrive-ot. Dugd be, és kattints a Frissítés gombra. (Belső lemezt a program nem kínál fel.)";
                else lemezek.SelectedIndex = 0;
            }
            catch (Exception ex) { lemezInfo.Text = "A lemezek lekérdezése nem sikerült: " + ex.Message; }
            finally { Cursor = Cursors.Default; }
            LemezValtozott();
        }

        void LemezValtozott()
        {
            var l = Kivalasztott;
            modFrissit.Enabled = l != null && l.VanVentoy;
            modUj.Enabled = l != null;
            if (l == null) { indit.Enabled = false; MeretFrissit(); return; }
            if (l.VanVentoy)
            {
                modFrissit.Checked = true;
                lemezInfo.Text = l.Efi != null && l.Efi.Rendben
                    ? "Ezen a pendrive-on már van Ventoy. Frissítéskor a meglévő fájlok megmaradnak, csak a hiányzók és a hibásak töltődnek le."
                    : "Ezen a pendrive-on van Ventoy, de az indítópartíciója hibás (" + (l.Efi != null ? l.Efi.Hiba : "") + "). A frissítés ezt is kijavítja.";
            }
            else
            {
                modUj.Checked = true;
                lemezInfo.Text = "Ezen a pendrive-on nincs Ventoy: a program feltelepíti, ezzel a pendrive-on minden törlődik.";
            }
            indit.Enabled = szal == null;
            MeretFrissit();
        }

        void MeretFrissit()
        {
            var l = Kivalasztott;
            long kell = Folyamat.SzuksegesHely(Valasztott, lista);
            string s = string.Format("Letöltendő összesen: kb. {0:0.0} GB", Valasztott.Sum(e => e.Meret) / 1e9);
            if (l != null)
            {
                long van = l.Meret - 64L * 1024 * 1024;
                s += string.Format("  ·  a pendrive: {0:0.0} GB", l.Meret / 1e9);
                bool kevés = !modFrissit.Checked && kell > van;
                meret.ForeColor = kevés ? Color.Firebrick : SystemColors.ControlText;
                if (kevés) s += "  –  NEM FÉR EL, vegyél ki valamit";
                indit.Enabled = szal == null && !kevés && Valasztott.Count > 0;
            }
            meret.Text = s;
        }

        void Indit()
        {
            var l = Kivalasztott;
            if (l == null) return;
            bool frissites = modFrissit.Checked && l.VanVentoy;
            if (!frissites)
            {
                using (var d = new Megerosites(l)) if (d.ShowDialog(this) != DialogResult.OK) return;
            }
            else if (MessageBox.Show(this, "A Ventoy és a Gépmentő fájljai frissülnek a(z) " + l.Felirat() + " pendrive-on.\nA rajta lévő többi fájl megmarad.\n\nIndulhat?",
                "Frissítés", MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK) return;

            var b = new Beallitas
            {
                Lista = lista, Lemez = l, Frissites = frissites, Valasztott = Valasztott,
                Gyorsitotar = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Gepmento", "gyorsitotar"),
                BeepitettMappa = Program.BeepitettMappa()
            };
            stop = new CancellationTokenSource();
            SetFut(true);
            naplo.Clear();
            szal = new Thread(() =>
            {
                string eredmeny; bool siker = false;
                try { new Folyamat(b, this, new WindowsLemez()).Futtat(stop.Token); eredmeny = "Kész! A pendrive elkészült és ellenőrizve van."; siker = true; }
                catch (OperationCanceledException) { eredmeny = "Megszakítva. Újraindításkor frissítés módban onnan folytatja, ahol abbahagyta."; }
                catch (Exception ex) { eredmeny = "Hiba: " + ex.Message; Naplo(ex.ToString()); }
                BeginInvoke((Action)(() =>
                {
                    szal = null; SetFut(false);
                    lepes.Text = siker ? "Kész" : "Nem fejeződött be";
                    MessageBox.Show(this, eredmeny + (siker ? "\n\nKihúzás előtt a tálcán válaszd a „Hardver biztonságos eltávolítása” lehetőséget." : ""),
                        "Gépmentő", MessageBoxButtons.OK, siker ? MessageBoxIcon.Information : MessageBoxIcon.Warning);
                    LemezekBetolt();
                }));
            }) { IsBackground = true };
            szal.Start();
        }

        void SetFut(bool fut)
        {
            indit.Enabled = !fut; megszakit.Enabled = fut; lemezek.Enabled = !fut; frissit.Enabled = !fut;
            elemek.Enabled = !fut; modFrissit.Enabled = !fut && Kivalasztott != null && Kivalasztott.VanVentoy; modUj.Enabled = !fut;
        }

        void Bezaras(object s, FormClosingEventArgs e)
        {
            if (szal == null) return;
            if (MessageBox.Show(this, "A pendrive készítése folyamatban van. Ha most kilépsz, a pendrive félkész marad (később frissítés módban folytatható).\n\nKilépsz?",
                "Gépmentő", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes) { e.Cancel = true; return; }
            stop?.Cancel();
        }

        // IJelzo – a háttérszálról hívják
        public void Lepes(string sz) { Ui(() => { lepes.Text = sz; reszlet.Text = ""; }); Naplo("== " + sz); }
        public void Haladas(double a, string sz)
        {
            Ui(() =>
            {
                if (a < 0) sav.Style = ProgressBarStyle.Marquee;
                else { sav.Style = ProgressBarStyle.Continuous; sav.Value = Math.Max(0, Math.Min(1000, (int)(a * 1000))); }
                reszlet.Text = sz;
            });
        }
        public void Naplo(string sz) { Ui(() => naplo.AppendText(DateTime.Now.ToString("HH:mm:ss") + "  " + sz + Environment.NewLine)); }
        void Ui(Action a) { if (IsDisposed) return; if (InvokeRequired) BeginInvoke(a); else a(); }
    }

    // A teljes újraírás megerősítése: a TORLES szót kell beírni, és látszik, melyik lemezről van szó.
    class Megerosites : Form
    {
        readonly TextBox szo = new TextBox { Width = 200 };
        public Megerosites(UsbLemez l)
        {
            Text = "Teljes újraírás megerősítése";
            Font = new Font("Segoe UI", 10f);
            FormBorderStyle = FormBorderStyle.FixedDialog; MaximizeBox = false; MinimizeBox = false;
            StartPosition = FormStartPosition.CenterParent; AutoSize = true; AutoSizeMode = AutoSizeMode.GrowAndShrink; Padding = new Padding(16);
            var f = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, Dock = DockStyle.Fill };
            Controls.Add(f);
            f.Controls.Add(new Label { AutoSize = true, MaximumSize = new Size(520, 0), Font = new Font("Segoe UI", 10f, FontStyle.Bold), ForeColor = Color.Firebrick, Text = "A kiválasztott pendrive-on MINDEN véglegesen törlődik:" });
            f.Controls.Add(new Label { AutoSize = true, MaximumSize = new Size(520, 0), Text = l.Felirat(), Margin = new Padding(3, 6, 3, 10) });
            f.Controls.Add(new Label { AutoSize = true, Text = "Ha biztos vagy benne, írd be nagybetűvel: TORLES" });
            f.Controls.Add(szo);
            var ok = new Button { Text = "Törlés és készítés", AutoSize = true, Enabled = false, DialogResult = DialogResult.OK };
            var megse = new Button { Text = "Mégse", AutoSize = true, DialogResult = DialogResult.Cancel };
            var g = new FlowLayoutPanel { AutoSize = true }; g.Controls.Add(ok); g.Controls.Add(megse); f.Controls.Add(g);
            szo.TextChanged += (s, e) => ok.Enabled = szo.Text == "TORLES";
            AcceptButton = ok; CancelButton = megse;
        }
    }
}
