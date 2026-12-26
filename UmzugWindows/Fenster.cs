using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace Umzug
{
    static class Start
    {
        [STAThread]
        static int Main(string[] args)
        {
            // Für die automatischen Tests: „Umzug.exe --holen <Ordner> <Protokoll>“ lädt ohne Fenster.
            if (args.Length > 2 && args[0] == "--holen")
                using (var aus = new StreamWriter(args[2])) return OhneFenster.Holen(args[1], aus);
            var app = new Application();
            return app.Run(new Fenster(args.Length > 1 && args[0] == "--bild" ? args[1] : null));
        }
    }

    /// Farben wie am iPhone, hell oder dunkel je nach Windows-Einstellung.
    static class F
    {
        public static readonly bool Dunkel = Convert.ToInt32(Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1) ?? 1) == 0;
        public static readonly Brush Papier = Zwei("#F2F3F7", "#0B0C10"), Karte = Zwei("#FFFFFF", "#191B22"), Tinte = Zwei("#0C0D11", "#F4F5F8"), Leise = Zwei("#636874", "#A3A8B5"),
            Linie = Zwei("#E4E6EC", "#2C2F39"), Gut = Zwei("#15803F", "#4CD07D"), Warnung = Zwei("#C81E2B", "#FF8585"), Blau = Zwei("#0A6CFF", "#0A6CFF"), Karton = Zwei("#FF9F0A", "#FF9F0A"), Knopf = Zwei("#0A5FE0", "#6BA6FF");
        static Brush Zwei(string hell, string dunkel) { var b = (Brush)new BrushConverter().ConvertFromString(Dunkel ? dunkel : hell); b.Freeze(); return b; }
    }

    class Fenster : Window
    {
        enum Lage { KeinDienst, Keins, AppZu, Bereit, Laedt, Fertig }
        enum Stand { Offen, Laeuft, Da, Fehler }

        Lage lage = Lage.Keins;
        List<Angebot> angebote = new List<Angebot>();
        readonly Dictionary<int, Stand> stand = new Dictionary<int, Stand>();
        readonly Dictionary<int, string> texte = new Dictionary<int, string>();
        double geladen;
        string ziel;
        Empfang empfang;
        CancellationTokenSource stopp;

        readonly StackPanel oben = new StackPanel();
        readonly StackPanel liste = new StackPanel();
        readonly Border listenkarte;
        readonly Grid unten = new Grid();
        readonly Canvas fahrt = new Canvas { Height = 78, Margin = new Thickness(0, 22, 0, 14) };
        readonly TextBlock menge = Text("", 15, F.Leise);
        readonly DispatcherTimer uhr = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.2) };
        static readonly string merker = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Umzug", "ziel.txt");

        public Fenster(string bild)
        {
            Title = "Umzug";
            Width = 540; Height = 680; MinWidth = 460; MinHeight = 520;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Background = F.Papier; Foreground = F.Tinte;
            FontFamily = new FontFamily("Segoe UI Variable Display, Segoe UI");
            UseLayoutRounding = true;
            TextOptions.SetTextFormattingMode(this, TextFormattingMode.Ideal);
            Icon = BitmapFrame.Create(typeof(Fenster).Assembly.GetManifestResourceStream("Umzug.ico"), BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
            try { ziel = File.Exists(merker) ? File.ReadAllText(merker) : null; } catch (IOException) { }
            if (ziel == null || !Directory.Exists(ziel)) ziel = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads");

            listenkarte = new Border { Background = F.Karte, CornerRadius = new CornerRadius(16), Padding = new Thickness(16, 4, 16, 4), VerticalAlignment = VerticalAlignment.Top,
                Child = new ScrollViewer { Content = liste, VerticalScrollBarVisibility = ScrollBarVisibility.Auto } };
            var raster = new Grid { Margin = new Thickness(28, 24, 28, 24) };
            foreach (var h in new[] { GridLength.Auto, GridLength.Auto, GridLength.Auto, new GridLength(1, GridUnitType.Star), GridLength.Auto }) raster.RowDefinitions.Add(new RowDefinition { Height = h });
            var alle = new UIElement[] { oben, fahrt, menge, listenkarte, unten };
            for (int i = 0; i < alle.Length; i++) { Grid.SetRow(alle[i], i); raster.Children.Add(alle[i]); }
            menge.Margin = new Thickness(0, 0, 0, 14);
            Content = raster;
            fahrt.SizeChanged += (s, e) => FahrtZeichnen();
            SourceInitialized += (s, e) => { int an = F.Dunkel ? 1 : 0; DwmSetWindowAttribute(new WindowInteropHelper(this).Handle, 20, ref an, 4); };
            Closing += (s, e) => { if (stopp != null) stopp.Cancel(); };
            if (bild != null) Zeigen(bild);
            else { uhr.Tick += async (s, e) => await Schauen(); uhr.Start(); }
            Malen();
        }

        // --- Schauen, ob ein iPhone da ist

        bool schaut;
        async Task Schauen()
        {
            if (schaut || lage == Lage.Laedt) return;
            schaut = true;
            Lage neu = Lage.Keins; Empfang e = null; List<Angebot> da = null;
            await Task.Run(() =>
            {
                try
                {
                    var geraete = Kabel.Geraete();
                    if (geraete == null) { neu = Lage.KeinDienst; return; }
                    if (geraete.Count == 0) return;
                    neu = Lage.AppZu;
                    e = Empfang.Anklopfen(geraete[0]);
                    da = e.Angebote();
                    if (da.Count > 0) neu = Lage.Bereit;
                }
                catch (Exception) { }
            });
            schaut = false;
            if (lage == Lage.Laedt) return;
            var vorher = lage;
            bool neuerCode = neu == Lage.Bereit && (empfang == null || empfang.Code != e.Code);
            if (neu == Lage.Bereit)
            {
                // Neuer Code heißt: am iPhone wurde neu gestartet.
                if (!neuerCode && lage == Lage.Fertig) return;
                if (neuerCode) { stand.Clear(); texte.Clear(); geladen = 0; }
                empfang = e; angebote = da; lage = neu;
            }
            else if (lage != Lage.Fertig || neu == Lage.Keins) lage = neu;
            if (lage != vorher || neuerCode) Malen();
        }

        // --- Holen

        Stand StandVon(Angebot a) { Stand s; return stand.TryGetValue(a.n, out s) ? s : Stand.Offen; }
        List<Angebot> Offen { get { return angebote.Where(a => StandVon(a) != Stand.Da).ToList(); } }
        double Bytes { get { return angebote.Sum(a => a.bytes); } }

        async void Holen()
        {
            double brauche = Offen.Sum(a => a.bytes);
            try
            {
                var platte = new DriveInfo(System.IO.Path.GetPathRoot(ziel));
                if (platte.AvailableFreeSpace < brauche + 5e7) { Hinweis("Dort sind nur " + Groesse(platte.AvailableFreeSpace) + " frei, gebraucht werden " + Groesse(brauche) + ". Such einen anderen Ordner aus, zum Beispiel auf einer externen Platte."); return; }
                var zuGross = platte.DriveFormat == "FAT32" ? Offen.FirstOrDefault(a => a.bytes >= 4294967295) : null;
                if (zuGross != null) { Hinweis("„" + zuGross.name + "“ ist größer als 4 GB. Dieses Laufwerk ist mit FAT32 formatiert und kann so große Dateien nicht speichern."); return; }
            }
            catch (Exception) { /* Netzlaufwerke haben oft keine Angaben, dann einfach versuchen. */ }
            lage = Lage.Laedt;
            stopp = new CancellationTokenSource();
            SetThreadExecutionState(0x80000001);
            Malen();
            foreach (var a in Offen)
            {
                if (stopp.IsCancellationRequested) break;
                stand[a.n] = Stand.Laeuft;
                double vorher = geladen;
                long summe = 0;
                var takt = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(120) };
                takt.Tick += (s, e) => { geladen = vorher + Interlocked.Read(ref summe); MengeZeigen(); };
                takt.Start();
                Malen();
                try
                {
                    await Task.Run(() => empfang.Holen(a, ziel, stopp.Token, n => Interlocked.Add(ref summe, n)));
                    stand[a.n] = Stand.Da;
                    geladen = vorher + a.bytes;
                }
                catch (OperationCanceledException) { stand[a.n] = Stand.Offen; geladen = vorher; }
                catch (Exception e)
                {
                    stand[a.n] = Stand.Fehler; texte[a.n] = e.Message; geladen = vorher;
                    await Task.Run(() => empfang.FehlerMelden(a, e.Message));
                }
                takt.Stop();
            }
            SetThreadExecutionState(0x80000000);
            lage = Offen.Count == 0 ? Lage.Fertig : Lage.Bereit;
            Malen();
            if (lage == Lage.Fertig && !IsActive) { var info = new FLASHWINFO { hwnd = new WindowInteropHelper(this).Handle, dwFlags = 14, uCount = 3 }; info.cbSize = (uint)Marshal.SizeOf(info); FlashWindowEx(ref info); }
        }

        void Hinweis(string text) { MessageBox.Show(this, text, "Umzug", MessageBoxButton.OK, MessageBoxImage.Information); }

        void OrdnerWaehlen()
        {
            var neu = Ordnerdialog.Zeigen(new WindowInteropHelper(this).Handle, ziel);
            if (neu == null) return;
            ziel = neu;
            try { Directory.CreateDirectory(System.IO.Path.GetDirectoryName(merker)); File.WriteAllText(merker, ziel); } catch (IOException) { }
            Malen();
        }

        // --- Zeichnen

        static TextBlock Text(string text, double groesse, Brush farbe, FontWeight? dicke = null)
        {
            return new TextBlock { Text = text, FontSize = groesse, Foreground = farbe, FontWeight = dicke ?? FontWeights.Normal, TextWrapping = TextWrapping.Wrap };
        }

        static string Groesse(double b) { return b >= 1e9 ? (b / 1e9).ToString("0.##") + " GB" : b >= 1e6 ? (b / 1e6).ToString("0.#") + " MB" : Math.Ceiling(b / 1e3) + " KB"; }

        void Malen()
        {
            string titel, unter;
            int n = angebote.Count;
            switch (lage)
            {
                case Lage.KeinDienst: titel = "Einmal einrichten"; unter = "Damit Windows dein iPhone am Kabel erkennt, braucht es das Programm „Apple-Geräte“ von Apple. Installier es, öffne es und lass es offen, dann geht es hier von selbst weiter."; break;
                case Lage.Keins: titel = "Steck dein iPhone an"; unter = "Nimm ein Kabel, entsperr das iPhone und stimm bei „Diesem Computer vertrauen?“ zu."; break;
                case Lage.AppZu: titel = "iPhone ist angesteckt"; unter = "Öffne dort die App Umzug, wähl aus, was weg soll, und tipp auf „Rüberspielen“ und dann „Auf den Computer“."; break;
                case Lage.Laedt: titel = "Holt vom iPhone"; unter = "Lass das Kabel stecken und die App am iPhone offen."; break;
                case Lage.Fertig: titel = "Alles da"; unter = (n == 1 ? "Die Datei ist" : "Alle " + n + " Dateien sind") + " geprüft. Am iPhone kannst du die Originale jetzt löschen."; break;
                default: titel = n == 1 ? "1 Datei wartet" : n + " Dateien warten"; unter = stand.ContainsValue(Stand.Fehler) ? "Nicht alles hat geklappt. Klick noch einmal auf „Holen“." : "Zusammen " + Groesse(Bytes) + "."; break;
            }
            oben.Children.Clear();
            oben.Children.Add(Text(titel, 34, F.Tinte, FontWeights.Bold));
            var u = Text(unter, 16, F.Leise); u.Margin = new Thickness(0, 6, 0, 0); u.LineHeight = 23; oben.Children.Add(u);

            bool mitListe = lage >= Lage.Bereit;
            listenkarte.Visibility = mitListe ? Visibility.Visible : Visibility.Collapsed;
            liste.Children.Clear();
            if (mitListe)
                foreach (var a in angebote)
                {
                    if (liste.Children.Count > 0) liste.Children.Add(new Border { Height = 1, Background = F.Linie });
                    var zeile = new Grid { Margin = new Thickness(0, 11, 0, 11) };
                    zeile.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(30) });
                    zeile.ColumnDefinitions.Add(new ColumnDefinition());
                    zeile.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                    zeile.Children.Add(Zeichen(StandVon(a)));
                    var mitte = new StackPanel(); Grid.SetColumn(mitte, 1);
                    var name = Text(a.name, 15, F.Tinte); name.TextWrapping = TextWrapping.NoWrap; name.TextTrimming = TextTrimming.CharacterEllipsis; mitte.Children.Add(name);
                    if (StandVon(a) == Stand.Fehler) mitte.Children.Add(Text(texte[a.n], 13, F.Warnung));
                    zeile.Children.Add(mitte);
                    var g = Text(Groesse(a.bytes), 15, F.Tinte, FontWeights.SemiBold); g.Margin = new Thickness(12, 0, 0, 0); Grid.SetColumn(g, 2); zeile.Children.Add(g);
                    liste.Children.Add(zeile);
                }
            UntenMalen(mitListe);
            MengeZeigen();
            FahrtZeichnen();
        }

        static UIElement Zeichen(Stand s)
        {
            var kreis = new Ellipse { Width = 18, Height = 18, StrokeThickness = 2, Stroke = F.Linie, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 2, 0, 0) };
            if (s == Stand.Offen) return kreis;
            if (s == Stand.Laeuft)
            {
                kreis.Stroke = F.Blau; kreis.StrokeDashArray = new DoubleCollection { 12, 30 };
                var dreh = new RotateTransform(0, 9, 9); kreis.RenderTransform = dreh;
                if (SystemParameters.ClientAreaAnimation) dreh.BeginAnimation(RotateTransform.AngleProperty, new DoubleAnimation(0, 360, TimeSpan.FromSeconds(1)) { RepeatBehavior = RepeatBehavior.Forever });
                return kreis;
            }
            kreis.StrokeThickness = 0; kreis.Fill = s == Stand.Da ? F.Gut : F.Warnung;
            var g = new Grid { HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Width = 18 };
            g.Children.Add(kreis);
            g.Children.Add(new System.Windows.Shapes.Path { Data = Geometry.Parse(s == Stand.Da ? "M5,11.5 L8,14.5 L13.5,8" : "M9,6 L9,12 M9,14.6 L9,15.4"), Stroke = F.Karte, StrokeThickness = 2, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round });
            return g;
        }

        void MengeZeigen()
        {
            menge.Visibility = lage == Lage.Laedt ? Visibility.Visible : Visibility.Collapsed;
            menge.Text = Groesse(geladen) + " von " + Groesse(Bytes);
            FahrtZeichnen();
        }

        void FahrtZeichnen()
        {
            fahrt.Children.Clear();
            double b = fahrt.ActualWidth;
            if (b < 200) return;
            double? anteil = lage < Lage.AppZu ? (double?)null : lage == Lage.Fertig ? 1 : Bytes > 0 ? Math.Min(1, geladen / Bytes) : 0;
            double strecke = b - 58 - 70 - 66;
            Action<UIElement, double, double> hin = (e, x, y) => { Canvas.SetLeft(e, x); Canvas.SetTop(e, y); fahrt.Children.Add(e); };
            hin(new Rectangle { Width = b, Height = 4, RadiusX = 2, RadiusY = 2, Fill = F.Linie }, 0, 74);
            if (anteil > 0) hin(new Rectangle { Width = anteil >= 1 ? b : 58 + (strecke + 58) * anteil.Value, Height = 4, RadiusX = 2, RadiusY = 2, Fill = F.Blau }, 0, 74);
            var handy = new Border { Width = 32, Height = 54, CornerRadius = new CornerRadius(8), BorderBrush = F.Tinte, BorderThickness = new Thickness(3.5), Opacity = anteil == null ? 0.35 : 1 };
            hin(handy, 10, 12);
            // Bildschirm mit Fuß
            hin(new Border { Width = 58, Height = 40, CornerRadius = new CornerRadius(6), BorderBrush = F.Tinte, BorderThickness = new Thickness(3.5) }, b - 62, 14);
            hin(new Rectangle { Width = 6, Height = 9, Fill = F.Tinte }, b - 36, 53);
            hin(new Rectangle { Width = 28, Height = 4, RadiusX = 2, RadiusY = 2, Fill = F.Tinte }, b - 47, 62);
            if (anteil == null) return;
            var karton = new Canvas { Width = 58, Height = 45, Clip = new RectangleGeometry(new Rect(0, 0, 58, 45), 9, 9) };
            karton.Children.Add(new Rectangle { Width = 58, Height = 45, Fill = F.Karton });
            karton.Children.Add(new Rectangle { Width = 58, Height = 7, Fill = Brushes.White, Opacity = 0.26 });
            var band = new Rectangle { Width = 10, Height = 27, Fill = Brushes.White, Opacity = 0.85 }; Canvas.SetLeft(band, 11); karton.Children.Add(band);
            hin(karton, 60 + strecke * anteil.Value, 24);
        }

        void UntenMalen(bool mitListe)
        {
            unten.Children.Clear();
            unten.Margin = new Thickness(0, 18, 0, 0);
            var knoepfe = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
            if (lage == Lage.KeinDienst)
            {
                knoepfe.HorizontalAlignment = HorizontalAlignment.Left;
                knoepfe.Children.Add(Knopf("Im Microsoft Store holen", true, () => Oeffnen("ms-windows-store://search/?query=Apple%20Devices")));
            }
            if (mitListe)
            {
                var wo = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 210, 0) };
                wo.Children.Add(Text("Kommt nach", 13, F.Leise));
                var ort = Text(ziel, 14, F.Tinte, FontWeights.SemiBold); ort.TextWrapping = TextWrapping.NoWrap; ort.TextTrimming = TextTrimming.CharacterEllipsis; ort.ToolTip = ziel; wo.Children.Add(ort);
                unten.Children.Add(wo);
                if (lage == Lage.Bereit) { knoepfe.Children.Add(Knopf("Ändern", false, OrdnerWaehlen)); knoepfe.Children.Add(Knopf("Holen", true, Holen)); }
                else if (lage == Lage.Laedt) knoepfe.Children.Add(Knopf("Abbrechen", false, () => stopp.Cancel()));
                else knoepfe.Children.Add(Knopf("Ordner öffnen", true, () => Oeffnen(System.IO.Path.Combine(ziel, "Vom iPhone"))));
            }
            unten.Children.Add(knoepfe);
        }

        void Oeffnen(string was)
        {
            try { Process.Start(new ProcessStartInfo(was) { UseShellExecute = true }); } catch (Exception) { Hinweis("Das ließ sich nicht öffnen: " + was); }
        }

        static Button Knopf(string text, bool wichtig, Action aktion)
        {
            var flaeche = new FrameworkElementFactory(typeof(Border), "f");
            flaeche.SetValue(Border.CornerRadiusProperty, new CornerRadius(12));
            flaeche.SetValue(Border.BackgroundProperty, wichtig ? F.Blau : Brushes.Transparent);
            flaeche.SetValue(Border.BorderThicknessProperty, new Thickness(2));
            flaeche.SetValue(Border.BorderBrushProperty, Brushes.Transparent);
            flaeche.SetValue(Border.PaddingProperty, new Thickness(wichtig ? 22 : 14, 9, wichtig ? 22 : 14, 10));
            flaeche.AppendChild(new FrameworkElementFactory(typeof(ContentPresenter)));
            var vorlage = new ControlTemplate(typeof(Button)) { VisualTree = flaeche };
            foreach (var p in new[] { new { E = UIElement.IsMouseOverProperty, W = 0.88 }, new { E = System.Windows.Controls.Primitives.ButtonBase.IsPressedProperty, W = 0.7 } })
            {
                var t = new Trigger { Property = p.E, Value = true };
                t.Setters.Add(new Setter(UIElement.OpacityProperty, p.W, "f"));
                vorlage.Triggers.Add(t);
            }
            var fokus = new Trigger { Property = UIElement.IsKeyboardFocusedProperty, Value = true };
            fokus.Setters.Add(new Setter(Border.BorderBrushProperty, F.Tinte, "f"));
            vorlage.Triggers.Add(fokus);
            var b = new Button { Template = vorlage, Cursor = Cursors.Hand, IsDefault = wichtig, FocusVisualStyle = null, Content = Text(text, 15, wichtig ? Brushes.White : F.Knopf, FontWeights.SemiBold) };
            b.Click += (s, e) => aktion();
            return b;
        }

        /// Erfundener Inhalt für Fotos des Fensters.
        void Zeigen(string bild)
        {
            var namen = new[] { "IMG_4127.MOV", "IMG_3988.MOV", "RPReplay_Final1764.MP4", "Kurzfilm Rohschnitt v3.mov" };
            var mb = new[] { 4830, 3410, 2260, 1720 };
            angebote = namen.Select((t, i) => new Angebot { n = i, name = t, ordner = "Videos", bytes = mb[i] * 1e6 }).ToList();
            ziel = @"C:\Users\Elias\Downloads";
            switch (bild)
            {
                case "dienst": lage = Lage.KeinDienst; break;
                case "keins": lage = Lage.Keins; break;
                case "bereit": lage = Lage.Bereit; break;
                case "laedt": lage = Lage.Laedt; stand[0] = Stand.Da; stand[1] = Stand.Laeuft; geladen = 6.9e9; break;
                case "fertig": lage = Lage.Fertig; foreach (var a in angebote) stand[a.n] = Stand.Da; break;
                default: lage = Lage.AppZu; break;
            }
        }

        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr fenster, int was, ref int wert, int groesse);
        [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint was);
        [DllImport("user32.dll")] static extern bool FlashWindowEx(ref FLASHWINFO info);
        [StructLayout(LayoutKind.Sequential)] struct FLASHWINFO { public uint cbSize; public IntPtr hwnd; public uint dwFlags, uCount, dwTimeout; }
    }

    /// Der normale Windows-Dialog zum Aussuchen eines Ordners.
    static class Ordnerdialog
    {
        public static string Zeigen(IntPtr besitzer, string start)
        {
            var dialog = (IFileOpenDialog)new FileOpenDialog();
            uint wahl; dialog.GetOptions(out wahl);
            dialog.SetOptions(wahl | 0x20 | 0x40); // nur Ordner, nur echte Pfade
            dialog.SetOkButtonLabel("Hierher");
            IShellItem da; var art = typeof(IShellItem).GUID;
            if (SHCreateItemFromParsingName(start, IntPtr.Zero, ref art, out da) == 0) dialog.SetFolder(da);
            if (dialog.Show(besitzer) != 0) return null;
            dialog.GetResult(out da);
            string pfad; da.GetDisplayName(0x80058000, out pfad);
            return pfad;
        }

        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHCreateItemFromParsingName(string pfad, IntPtr bind, ref Guid art, out IShellItem item);
        [ComImport, Guid("DC1C5A9C-E88A-4dde-A5A1-60F82A20AEF7")] class FileOpenDialog { }
        [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IShellItem
        {
            void BindToHandler(IntPtr a, ref Guid b, ref Guid c, out IntPtr d); void GetParent(out IShellItem a);
            void GetDisplayName(uint art, [MarshalAs(UnmanagedType.LPWStr)] out string name);
        }
        [ComImport, Guid("42f85136-db7e-439c-85f1-e4075d135fc8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IFileOpenDialog
        {
            [PreserveSig] int Show(IntPtr besitzer);
            void SetFileTypes(uint a, IntPtr b); void SetFileTypeIndex(uint a); void GetFileTypeIndex(out uint a); void Advise(IntPtr a, out uint b); void Unadvise(uint a);
            void SetOptions(uint a); void GetOptions(out uint a); void SetDefaultFolder(IShellItem a); void SetFolder(IShellItem a); void GetFolder(out IShellItem a); void GetCurrentSelection(out IShellItem a);
            void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string a); void GetFileName([MarshalAs(UnmanagedType.LPWStr)] out string a);
            void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string a); void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string a); void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string a);
            void GetResult(out IShellItem a);
        }
    }
}
