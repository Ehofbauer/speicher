"""Prüfstand am Mac: echte Videos in den Simulator, virtuelle USB-Sticks, nachgestelltes Kabel, Browser. Vergleicht alles per Prüfsumme."""
import glob, hashlib, json, os, re, shutil, subprocess, sys, threading, time, urllib.request, urllib.error
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kabel

A, U, F = "at.ehofbauer.umzug", "/tmp/umzug", "/tmp/fotos"
APP = "build/Build/Products/Debug-iphonesimulator/Umzug.app"
MAC = "build/Build/Products/Debug/Umzug.app/Contents/MacOS/Umzug"
sh = lambda *a, **k: subprocess.run(a, capture_output=True, text=True, **k)
def sim(*a): return sh("xcrun", "simctl", *a)
def summe(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        while (d := f.read(1 << 20)): h.update(d)
    return h.hexdigest()
def dateien(o): return [p for p in glob.glob(o + "/**/*", recursive=True) if os.path.isfile(p)]

shutil.rmtree(U, ignore_errors=True); os.makedirs(U + "/quelle"); os.makedirs(F, exist_ok=True)
os.chmod(U, 0o777)

# --- Simulator: iPhone 13 mini, wie das echte Handy
lauf = [r for r in json.loads(sim("list", "runtimes", "-j").stdout)["runtimes"] if r["isAvailable"] and r["platform"] == "iOS"][-1]
ID = sim("create", "Mini", "com.apple.CoreSimulator.SimDeviceType.iPhone-13-mini", lauf["identifier"])
if ID.returncode: print(ID.stderr); sys.exit(1)
ID = ID.stdout.strip(); print("iPhone 13 mini mit iOS", lauf["version"])
sim("boot", ID); sim("bootstatus", ID, "-b"); sim("install", ID, APP)

# --- Material: Videos mit viel Rauschen (große Dateien) und ein Bild
for i, (sek, rate) in enumerate([(9, "40M"), (6, "30M"), (4, "20M")]):
    r = sh("ffmpeg", "-y", "-f", "lavfi", "-i", f"testsrc2=s=1920x1080:r=30:d={sek}", "-vf", f"noise=alls=60:allf=t,hue=h={i*110}", "-c:v", "libx264", "-preset", "ultrafast", "-b:v", rate, "-pix_fmt", "yuv420p", f"{U}/quelle/Video{i}.mov")
    if r.returncode: print(r.stderr[-800:]); sys.exit(1)
sh("ffmpeg", "-y", "-f", "lavfi", "-i", "mandelbrot=s=4000x3000", "-frames:v", "1", "-q:v", "2", f"{U}/quelle/Bild.jpg")
original = {summe(p): os.path.basename(p) for p in dateien(U + "/quelle")}
def material():
    sim("addmedia", ID, *sorted(dateien(U + "/quelle"))); time.sleep(3)
def ordner_fuellen():
    shutil.rmtree(U + "/ordner", ignore_errors=True); os.makedirs(U + "/ordner/Unterordner")
    with open(U + "/ordner/Unterordner/Projektdatei.mov", "wb") as f: f.write(os.urandom(12_000_000))
    open(U + "/ordner/klein.txt", "w").write("bleibt")
ordner_fuellen(); projekt = summe(U + "/ordner/Unterordner/Projektdatei.mov")

# --- Sticks
def stick(name, groesse, art):
    r = sh("hdiutil", "create", "-ov", "-type", "SPARSE", "-size", groesse, "-fs", art, "-volname", name, f"{U}/{name}")
    r2 = sh("hdiutil", "attach", f"{U}/{name}.sparseimage"); print("Stick", name, art, "ok" if os.path.isdir("/Volumes/" + name) else r.stderr + r2.stderr)
stick("STICK", "5g", "ExFAT"); stick("MINI", "40m", "ExFAT"); stick("ALTSTICK", "20g", "MS-DOS FAT32")

def pruefe(ort, mindestens):
    """Alles, was dort liegt, muss bitgenau einem Original entsprechen, und keine halben Dateien."""
    da = dateien(ort + "/Vom iPhone")
    if any(".umzug" in p for p in sum(([os.path.join(w, x) for x in n] for w, _, n in os.walk(ort + "/Vom iPhone")), [])): return "halbe Datei liegt herum"
    s = {summe(p) for p in da}
    fehlt = [n for h, n in original.items() if h not in s]
    print("   ", ort, len(da), "Dateien,", len(s & set(original)), "von", len(original), "Originalen bitgleich")
    if fehlt: return f"nicht bitgleich angekommen: {fehlt}"
    return "ok" if len(da) >= mindestens else f"nur {len(da)} Dateien"

ram = {"max": 0, "anfang": 0}
def ram_messen():
    while True:
        for z in sh("ps", "-axo", "rss=,comm=").stdout.splitlines():
            if z.endswith("/Umzug.app/Umzug"): n = int(z.split()[0]) // 1024; ram["anfang"] = ram["anfang"] or n; ram["max"] = max(ram["max"], n)
        time.sleep(0.4)
def riesig(ort):
    da = [p for p in dateien(ort + "/Vom iPhone") if "Riesig" in p]
    print("    Arbeitsspeicher der App höchstens", ram["max"], "MB, am Anfang", ram["anfang"], "MB")
    if not da: return "Riesig.mov fehlt"
    if summe(da[0]) != gross_summe: return "Riesig.mov ist nicht bitgleich"
    return "ok" if ram["max"] < 500 else f"zu viel Arbeitsspeicher: {ram['max']} MB"

def stick_leeren(): shutil.rmtree("/Volumes/STICK/Vom iPhone", ignore_errors=True)

def browser(adresse):
    basis = "http://" + adresse.replace("http://", "").strip()
    host = basis.rsplit("/", 1)[0]
    try: urllib.request.urlopen(host + "/0000x/liste", timeout=5); return "falscher Code kam durch"
    except urllib.error.HTTPError as e:
        if e.code != 403: return f"falscher Code: {e.code}"
    ip = re.search(r"//([\d.]+)", host)[1]
    if not ip.startswith("127."):
        try: urllib.request.urlopen(host + "/hallo", timeout=5); return "Code übers WLAN verraten"
        except urllib.error.HTTPError: pass
    if "Alle laden" not in urllib.request.urlopen(basis, timeout=5).read().decode(): return "Seite fehlt"
    liste = json.load(urllib.request.urlopen(basis + "/liste"))["dateien"]
    os.makedirs(U + "/browser/Vom iPhone", exist_ok=True)
    # Einmal mittendrin abreißen, das darf nicht als geladen zählen.
    r = urllib.request.urlopen(f"{basis}/datei/{liste[0]['n']}"); r.read(100_000); r.close(); time.sleep(1.5)
    if json.load(urllib.request.urlopen(basis + "/liste"))["dateien"][0]["stand"]: return "Abbruch zählt als geladen"
    for d in liste:
        subprocess.run(["curl", "-s", "-o", f"{U}/browser/Vom iPhone/{d['n']}-{d['name']}", f"{basis}/datei/{d['n']}"])
    return pruefe(U + "/browser", len(original))

def kabel_holen():
    env = dict(os.environ, UMZUG_MUX=U + "/mux")
    r = sh(MAC, "--holen", U + "/mac", env=env); print("   ", r.stdout.replace("\n", "\n    "))
    return pruefe(U + "/mac", len(original)) if r.returncode == 0 else f"Helfer: {r.returncode} {r.stdout[-300:]}"

def windows_holen():
    r = sh("dotnet", "/tmp/wk/WindowsKern.dll", U + "/windows", env=dict(os.environ, UMZUG_MUX="127.0.0.1:27099")); print("   ", r.stdout.replace("\n", "\n    "), r.stderr[-500:])
    return pruefe(U + "/windows", len(original)) if r.returncode == 0 else f"Windows-Kern: {r.returncode}"

auftraege = {
    "stick-pruefen": lambda _: pruefe("/Volumes/STICK", len(original)),
    "ordner-noch-da": lambda _: "ok" if os.path.exists(U + "/ordner/Unterordner/Projektdatei.mov") else "Datei weg, obwohl abgelehnt",
    "ordner-leer": lambda _: ("Datei noch da" if os.path.exists(U + "/ordner/Unterordner/Projektdatei.mov") else "kleine Datei auch weg" if not os.path.exists(U + "/ordner/klein.txt")
                              else "ok" if projekt in {summe(p) for p in dateien("/Volumes/STICK/Vom iPhone")} else "Projektdatei nicht am Stick"),
    "stick-raus": lambda _: "ok" if sh("hdiutil", "detach", "-force", "/Volumes/STICK").returncode == 0 else "Stick geht nicht raus",
    "stick-rein": lambda _: "ok" if sh("hdiutil", "attach", U + "/STICK.sparseimage").returncode == 0 else "Stick geht nicht rein",
    "keine-reste": lambda _: "halbe Datei liegt herum" if [x for w, _, n in os.walk("/Volumes/STICK/Vom iPhone") for x in n if x.endswith(".umzug")] else "ok",
    "kabel-holen": lambda _: kabel_holen(),
    "windows-holen": lambda _: windows_holen(),
    "browser": browser,
    "riesig-stick": lambda _: riesig("/Volumes/STICK"),
    "riesig-kabel": lambda _: (kabel_holen(), riesig(U + "/mac"))[1],
}
def wache():
    while True:
        for name, tun in auftraege.items():
            p = f"{U}/{name}.auftrag"
            if os.path.exists(p):
                inhalt = open(p).read(); os.remove(p)
                try: antwort = tun(inhalt)
                except Exception as e: antwort = f"{type(e).__name__}: {e}"
                print("   ", name, "->", antwort)
                open(f"{U}/{name}.halb", "w").write(antwort); os.rename(f"{U}/{name}.halb", f"{U}/{name}.antwort")
        time.sleep(0.15)
threading.Thread(target=wache, daemon=True).start()
kabel.starten(U + "/mux"); kabel.starten(27099)

# --- Fotos aller Seiten mit Beispielinhalt
def aufnehmen(vorsatz, seiten):
    for b in seiten.split():
        sim("terminate", ID, A); sim("launch", ID, A, "-demo", "1", "-bild", b, "-AppleLanguages", "(de)", "-AppleLocale", "de_AT"); time.sleep(4)
        sim("io", ID, "screenshot", "--type=jpeg", f"{F}/{vorsatz}-{b}.jpg")
sim("status_bar", ID, "override", "--time", "9:41", "--batteryState", "charged", "--batteryLevel", "100")
aufnehmen("hell", "start gewaehlt liste dateien vorschlag ziel laeuft computer ergebnis teils geschafft info verlauf")
sim("ui", ID, "appearance", "dark"); aufnehmen("dunkel", "start liste ziel laeuft verlauf"); sim("ui", ID, "appearance", "light")
sim("ui", ID, "content_size", "accessibility-large"); aufnehmen("gross", "start liste ziel ergebnis computer"); sim("ui", ID, "content_size", "large")
sim("uninstall", ID, A); sim("install", ID, APP)

# --- Fenster des Mac-Helfers
for b in "keins appzu bereit laedt fertig".split():
    p = subprocess.Popen([MAC, "-bild", b, "-AppleLanguages", "(de)", "-ApplePersistenceIgnoreState", "YES"]); time.sleep(4)
    sh("osascript", "-e", f'tell application "System Events" to set frontmost of (first process whose unix id is {p.pid}) to true')
    sh("screencapture", "-x", "-t", "jpg", f"{F}/mac-{b}.jpg"); p.terminate()

# --- Durchtippen
schlecht = 0
def test(name, vorher=None):
    global schlecht
    if vorher: vorher()
    r = sh("xcodebuild", "test", "-project", "Test/Bedienung/Bedienung.xcodeproj", "-scheme", "Bedienung", "-destination", f"id={ID}", "-derivedDataPath", "/tmp/bt",
           "CODE_SIGNING_ALLOWED=NO", f"-only-testing:Bedienung/BedienungTests/{name}")
    ok = r.returncode == 0; schlecht += not ok
    print("BESTANDEN" if ok else "DURCHGEFALLEN", name)
    if not ok: print("\n".join(sorted({z[-300:] for z in (r.stdout + r.stderr).split("\n") if "error:" in z})[:6]))
test("test1ErsterStart", material)
# Die Beispielfotos von Apple liegen auch in der Mediathek und wandern mit.
test("test2StickUndLoeschen")
stick_leeren(); material()
test("test3StickWeg"); stick_leeren()
test("test4Abbrechen"); stick_leeren()
test("test5StickZuKlein")
test("test6Kabel")
test("test6Windows")
test("test7Browser")
test("test8Auswahlfenster")
test("test8VorschlagZurueck")

# Ein gültiges Video, mit 1,5 GB Zufallsdaten in einem „free“-Block aufgeblasen
def riesig_material():
    global gross_summe
    shutil.copy(U + "/quelle/Video1.mov", U + "/Riesig.mov")
    with open(U + "/Riesig.mov", "ab") as f:
        n = 1500; f.write((n * (1 << 20) + 8).to_bytes(4, "big") + b"free")
        for _ in range(n): f.write(os.urandom(1 << 20))
    gross_summe = summe(U + "/Riesig.mov")
    r = sim("addmedia", ID, U + "/Riesig.mov"); print("Riesig.mov", r.stderr.strip() or "ok"); time.sleep(5)
    shutil.rmtree(U + "/mac", ignore_errors=True)
    ram["max"] = 0; threading.Thread(target=ram_messen, daemon=True).start()
stick_leeren(); test("test9Riesig", riesig_material)

ab = glob.glob(os.path.expanduser("~/Library/Logs/DiagnosticReports/Umzug*.ips"))
print("Abstürze:", len(ab))
for p in ab[:2]: print(open(p).read()[:4000])
print("ERGEBNIS:", "alles bestanden" if not schlecht and not ab else f"{schlecht} durchgefallen")
sys.exit(1 if schlecht or ab else 0)
