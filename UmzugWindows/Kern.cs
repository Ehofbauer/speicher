using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Sockets;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Xml;
using System.Xml.Linq;

namespace Umzug
{
    /// Fehler mit einem Text, den man direkt anzeigen kann.
    public class Fehler : Exception { public Fehler(string text) : base(text) { } }

    /// Eine offene Verbindung zum iPhone.
    public sealed class Leitung : IDisposable
    {
        readonly TcpClient client;
        readonly NetworkStream strom;
        readonly byte[] puffer = new byte[1 << 18];
        int von, bis;

        public Leitung(string ort)
        {
            var teile = ort.Split(':');
            client = new TcpClient { NoDelay = true, ReceiveBufferSize = 1 << 20 };
            client.Connect(teile[0], int.Parse(teile[1]));
            strom = client.GetStream();
            Zeitlimit(120);
        }

        public void Zeitlimit(int sekunden) { strom.ReadTimeout = strom.WriteTimeout = sekunden * 1000; }
        public void Dispose() { client.Close(); }

        static Fehler Abgerissen() { return new Fehler("Die Verbindung zum iPhone ist abgerissen."); }

        public void Schreiben(byte[] daten)
        {
            try { strom.Write(daten, 0, daten.Length); } catch (IOException) { throw Abgerissen(); }
        }

        /// Liest höchstens so viel. 0 heißt: Gegenseite ist fertig.
        public int Lesen(byte[] ziel, int ab, int hoechstens)
        {
            if (von == bis)
            {
                von = 0;
                try { bis = strom.Read(puffer, 0, puffer.Length); } catch (IOException) { bis = 0; throw Abgerissen(); }
                if (bis == 0) return 0;
            }
            int n = Math.Min(hoechstens, bis - von);
            Buffer.BlockCopy(puffer, von, ziel, ab, n);
            von += n;
            return n;
        }

        public byte[] Genau(int anzahl)
        {
            var alles = new byte[anzahl];
            for (int da = 0; da < anzahl;)
            {
                int n = Lesen(alles, da, anzahl - da);
                if (n == 0) throw Abgerissen();
                da += n;
            }
            return alles;
        }

        public string Zeile()
        {
            var text = new List<byte>();
            var eins = new byte[1];
            while (true)
            {
                if (Lesen(eins, 0, 1) == 0) throw Abgerissen();
                if (eins[0] == '\n') break;
                text.Add(eins[0]);
                if (text.Count > 65536) throw new Fehler("Unverständliche Antwort vom iPhone.");
            }
            return Encoding.UTF8.GetString(text.ToArray()).TrimEnd('\r');
        }
    }

    /// Spricht mit dem Apple-Dienst von Windows, der iPhones am Kabel verwaltet. Er kommt mit „Apple-Geräte“ oder iTunes.
    public static class Kabel
    {
        public const int Port = 51877;
        static readonly string ort = Environment.GetEnvironmentVariable("UMZUG_MUX") ?? "127.0.0.1:27015";

        /// Null heißt: der Apple-Dienst läuft nicht.
        public static List<int> Geraete()
        {
            Leitung l;
            try { l = new Leitung(ort); } catch (SocketException) { return null; }
            using (l)
            {
                var antwort = Fragen(l, "<key>MessageType</key><string>ListDevices</string>");
                var liste = Wert(antwort, "DeviceList");
                return liste == null ? new List<int>() : liste.Elements("dict")
                    // Geräte, die nur im WLAN gesehen werden, zählen nicht als angesteckt.
                    .Where(g => { var was = Wert(g, "Properties"); return was == null || (string)Wert(was, "ConnectionType") != "Network"; })
                    .Select(g => (int)Wert(g, "DeviceID")).ToList();
            }
        }

        public static Leitung Verbinden(int geraet)
        {
            var l = new Leitung(ort);
            int port = (Port & 255) << 8 | Port >> 8;
            var antwort = Fragen(l, "<key>MessageType</key><string>Connect</string><key>DeviceID</key><integer>" + geraet + "</integer><key>PortNumber</key><integer>" + port + "</integer>");
            var nummer = Wert(antwort, "Number");
            if (nummer != null && (int)nummer == 0) return l;
            l.Dispose();
            throw new Fehler("Die App am iPhone wartet nicht.");
        }

        static XElement Wert(XElement dict, string name)
        {
            var k = dict.Elements("key").FirstOrDefault(e => e.Value == name);
            return k == null ? null : k.ElementsAfterSelf().FirstOrDefault();
        }

        static XElement Fragen(Leitung l, string inhalt)
        {
            var text = Encoding.UTF8.GetBytes("<?xml version=\"1.0\" encoding=\"UTF-8\"?><!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\"><plist version=\"1.0\"><dict>"
                + "<key>ClientVersionString</key><string>Umzug</string><key>ProgName</key><string>Umzug</string><key>kLibUSBMuxVersion</key><integer>3</integer>" + inhalt + "</dict></plist>");
            var paket = new byte[16 + text.Length];
            int i = 0;
            foreach (int zahl in new[] { paket.Length, 1, 8, 1 }) { BitConverter.GetBytes(zahl).CopyTo(paket, i); i += 4; }
            text.CopyTo(paket, 16);
            l.Schreiben(paket);
            int laenge = BitConverter.ToInt32(l.Genau(16), 0);
            if (laenge < 16 || laenge > 10000000) throw new Fehler("Der Apple-Dienst antwortet unverständlich.");
            var regeln = new XmlReaderSettings { DtdProcessing = DtdProcessing.Ignore, XmlResolver = null };
            using (var leser = XmlReader.Create(new MemoryStream(l.Genau(laenge - 16)), regeln))
                return XDocument.Load(leser).Root.Element("dict");
        }
    }

    [DataContract] public class Angebot
    {
        [DataMember] public int n;
        [DataMember] public string name;
        [DataMember] public string ordner;
        [DataMember] public double bytes;
        [DataMember] public double zeit;
        [DataMember] public int stand;
    }

    /// Holt Dateien vom iPhone, prüft sie und meldet dem iPhone die Prüfsumme zurück.
    public class Empfang
    {
        [DataContract] class Hallo { [DataMember] public string app = null; [DataMember] public string code = null; }
        [DataContract] class Liste { [DataMember] public List<Angebot> dateien = null; }

        /// Alles landet in diesem einen Ordner, nur unbearbeitete Originale bekommen einen Unterordner.
        public const string Ordner = "Vom iPhone";

        readonly Func<Leitung> leitung;
        public readonly string Code;

        Empfang(Func<Leitung> leitung, string code) { this.leitung = leitung; Code = code; }

        public static Empfang Anklopfen(int geraet)
        {
            Func<Leitung> leitung = () => Kabel.Verbinden(geraet);
            var hallo = Json<Hallo>(Text(leitung, "GET", "/hallo"));
            if (hallo.app != "Umzug") throw new Fehler("Am iPhone antwortet eine andere App.");
            return new Empfang(leitung, hallo.code);
        }

        public List<Angebot> Angebote() { return Json<Liste>(Text(leitung, "GET", "/" + Code + "/liste")).dateien; }

        static T Json<T>(byte[] daten) { return (T)new DataContractJsonSerializer(typeof(T)).ReadObject(new MemoryStream(daten)); }

        static Dictionary<string, string> Anfrage(Leitung l, string verb, string weg)
        {
            l.Schreiben(Encoding.UTF8.GetBytes(verb + " " + weg + " HTTP/1.1\r\nHost: iphone\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"));
            var status = l.Zeile().Split(' ');
            var kopf = new Dictionary<string, string>();
            for (string z; (z = l.Zeile()) != "";)
            {
                int i = z.IndexOf(':');
                if (i > 0) kopf[z.Substring(0, i).ToLowerInvariant()] = z.Substring(i + 1).Trim();
            }
            if (status.Length < 2 || status[1] != "200") throw new Fehler("Das iPhone hat abgelehnt (" + (status.Length > 1 ? status[1] : "?") + ").");
            return kopf;
        }

        static byte[] Text(Func<Leitung> leitung, string verb, string weg)
        {
            using (var l = leitung())
            {
                l.Zeitlimit(10);
                string laenge;
                return l.Genau(Anfrage(l, verb, weg).TryGetValue("content-length", out laenge) ? int.Parse(laenge) : 0);
            }
        }

        /// Lädt eine Datei. Erst wenn die Kopie auf der Platte stimmt, bekommt sie ihren Namen.
        public string Holen(Angebot a, string wurzel, CancellationToken stopp, Action<int> fortschritt)
        {
            var ordner = Path.Combine(wurzel, Ordner);
            if (!string.IsNullOrEmpty(a.ordner)) ordner = Path.Combine(ordner, Sicher(a.ordner));
            Directory.CreateDirectory(ordner);
            var halb = Path.Combine(ordner, "~" + Guid.NewGuid().ToString("N") + ".umzug");
            string fertig = null;
            try
            {
                using (var l = leitung())
                using (var datei = new FileStream(halb, FileMode.CreateNew, FileAccess.Write, FileShare.None, 1 << 20))
                {
                    var kopf = Anfrage(l, "GET", "/" + Code + "/datei/" + a.n);
                    var stueck = new byte[1 << 18];
                    Action<long> nimm = offen =>
                    {
                        while (offen > 0)
                        {
                            stopp.ThrowIfCancellationRequested();
                            int n = l.Lesen(stueck, 0, (int)Math.Min(offen, stueck.Length));
                            if (n == 0) throw new Fehler("Die Verbindung zum iPhone ist abgerissen.");
                            datei.Write(stueck, 0, n);
                            fortschritt(n);
                            offen -= n;
                        }
                    };
                    string wert;
                    if (kopf.TryGetValue("transfer-encoding", out wert) && wert == "chunked")
                        for (long n; (n = Convert.ToInt64(l.Zeile(), 16)) > 0; l.Zeile()) nimm(n);
                    else nimm(kopf.TryGetValue("content-length", out wert) ? long.Parse(wert) : 0);
                    datei.Flush(true);
                }
                var summe = Pruefsumme(halb, stopp);
                fertig = FreierName(ordner, a.name);
                File.Move(halb, fertig);
                // Das iPhone vergleicht mit dem Original und gibt nur bei Gleichheit sein Okay.
                Text(leitung, "POST", "/" + Code + "/da/" + a.n + "/" + summe);
                try
                {
                    var zeit = new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc).AddSeconds(a.zeit);
                    File.SetCreationTimeUtc(fertig, zeit);
                    File.SetLastWriteTimeUtc(fertig, zeit);
                }
                catch (Exception) { /* Sehr alte Daten kann nicht jedes Laufwerk speichern. */ }
                return fertig;
            }
            catch (Exception e)
            {
                try { File.Delete(halb); if (fertig != null) File.Delete(fertig); } catch (IOException) { }
                int nummer = e.HResult & 0xFFFF;
                if (e is IOException && (nummer == 112 || nummer == 39)) throw new Fehler("Hier ist kein Platz mehr frei.");
                if (e is IOException && nummer == 223) throw new Fehler("Die Datei ist zu groß für dieses Laufwerk (FAT32 nimmt höchstens 4 GB).");
                throw;
            }
        }

        /// Standbild als JPEG. Null, wenn es keines gibt.
        public byte[] Bild(Angebot a, int kante)
        {
            try { return Text(leitung, "GET", "/" + Code + "/bild/" + a.n + "/" + kante); } catch (Exception) { return null; }
        }

        /// Geht am Schluss alle geholten Dateien noch einmal durch und sagt dem iPhone, was fehlt. Nur was da ist, darf dort gelöscht werden.
        public List<Angebot> Endkontrolle(List<Angebot> alle, Dictionary<int, string> orte, Dictionary<int, long> laengen)
        {
            var fehlt = alle.Where(a => orte.ContainsKey(a.n) && Laenge(orte[a.n]) != laengen[a.n]).ToList();
            foreach (var a in fehlt) Text(leitung, "POST", "/" + Code + "/weg/" + a.n);
            Text(leitung, "POST", "/" + Code + "/ende/" + (alle.Count - fehlt.Count) + "/" + alle.Count);
            return fehlt;
        }

        public static long Laenge(string pfad)
        {
            try { return new FileInfo(pfad).Length; } catch (Exception) { return -1; }
        }

        public void FehlerMelden(Angebot a, string text)
        {
            try { Text(leitung, "POST", "/" + Code + "/fehler/" + a.n + "/" + Uri.EscapeDataString(text.Replace('/', ' '))); } catch (Exception) { }
        }

        public static string Pruefsumme(string pfad, CancellationToken stopp)
        {
            using (var sha = SHA256.Create())
            using (var datei = new FileStream(pfad, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20, FileOptions.SequentialScan))
            {
                var stueck = new byte[1 << 20];
                for (int n; (n = datei.Read(stueck, 0, stueck.Length)) > 0;)
                {
                    stopp.ThrowIfCancellationRequested();
                    sha.TransformBlock(stueck, 0, n, null, 0);
                }
                sha.TransformFinalBlock(stueck, 0, 0);
                return BitConverter.ToString(sha.Hash).Replace("-", "").ToLowerInvariant();
            }
        }

        /// Der Name kommt von außen: keine Zeichen, die Windows nicht mag, und nie aus dem Ordner hinaus.
        public static string Sicher(string name)
        {
            var s = new string(name.Select(c => c < 32 || "<>:\"/\\|?*".IndexOf(c) >= 0 ? '-' : c).ToArray()).TrimEnd('.', ' ');
            var stamm = s.Split('.')[0].ToUpperInvariant();
            bool verboten = new[] { "CON", "PRN", "AUX", "NUL" }.Contains(stamm) || (stamm.Length == 4 && (stamm.StartsWith("COM") || stamm.StartsWith("LPT")) && char.IsDigit(stamm[3]));
            return s == "" || verboten ? "_" + s : s;
        }

        static string FreierName(string ordner, string name)
        {
            var sicher = Sicher(name);
            var versuch = Path.Combine(ordner, sicher);
            for (int n = 2; File.Exists(versuch); n++)
                versuch = Path.Combine(ordner, Path.GetFileNameWithoutExtension(sicher) + " " + n + Path.GetExtension(sicher));
            return versuch;
        }
    }

    public static class OhneFenster
    {
        /// Für die automatischen Tests: lädt alles in den Ordner und schreibt mit.
        public static int Holen(string ziel, TextWriter aus)
        {
            try
            {
                var geraete = Kabel.Geraete();
                if (geraete == null || geraete.Count == 0) { aus.WriteLine("kein iPhone"); return 2; }
                var empfang = Empfang.Anklopfen(geraete[0]);
                bool ok = true;
                var alle = empfang.Angebote();
                var orte = new Dictionary<int, string>(); var laengen = new Dictionary<int, long>();
                foreach (var a in alle.Where(a => a.stand != 2))
                    try { orte[a.n] = empfang.Holen(a, ziel, CancellationToken.None, n => { }); laengen[a.n] = Empfang.Laenge(orte[a.n]); aus.WriteLine("ok " + orte[a.n]); }
                    catch (Exception e) { aus.WriteLine("fehler " + a.name + " " + e.Message); empfang.FehlerMelden(a, e.Message); ok = false; }
                // Nur im Test: eine Datei verschwindet, bevor kontrolliert wird.
                var verlieren = Environment.GetEnvironmentVariable("UMZUG_VERLIEREN");
                if (verlieren != null) File.Delete(orte[int.Parse(verlieren)]);
                if (ok) aus.WriteLine("fehlt " + empfang.Endkontrolle(alle, orte, laengen).Count);
                return ok ? 0 : 1;
            }
            catch (Exception e) { aus.WriteLine("fehler " + e.Message); return 1; }
        }
    }
}
