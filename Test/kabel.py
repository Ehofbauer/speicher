"""Stellt den iPhone-Dienst von macOS nach: gleiche Sprache wie usbmuxd, leitet aber zum Simulator weiter."""
import os, plistlib, socket, struct, sys, threading

def genau(s, n):
    d = b""
    while len(d) < n:
        x = s.recv(n - len(d))
        if not x: raise EOFError
        d += x
    return d

def rohr(a, b):
    try:
        while (d := a.recv(1 << 18)): b.sendall(d)
    except OSError: pass
    try: b.shutdown(socket.SHUT_WR)
    except OSError: pass

def bedienen(c, leer):
    try:
        while True:
            laenge, version, art, tag = struct.unpack("<IIII", genau(c, 16))
            frage = plistlib.loads(genau(c, laenge - 16))
            ziel = None
            if frage["MessageType"] == "ListDevices":
                antwort = {"DeviceList": [] if leer() else [
                    {"DeviceID": 3, "MessageType": "Attached", "Properties": {"ConnectionType": "Network", "SerialNumber": "WLAN", "DeviceID": 3}},
                    {"DeviceID": 7, "MessageType": "Attached", "Properties": {"ConnectionType": "USB", "SerialNumber": "TEST", "DeviceID": 7}}]}
            else:
                assert frage["DeviceID"] == 7, "falsches Gerät"
                port = socket.ntohs(frage["PortNumber"])
                try:
                    ziel = socket.create_connection(("127.0.0.1", port), 3); ziel.settimeout(None)
                    antwort = {"MessageType": "Result", "Number": 0}
                except OSError: antwort = {"MessageType": "Result", "Number": 3}
            p = plistlib.dumps(antwort)
            c.sendall(struct.pack("<IIII", len(p) + 16, 1, 8, tag) + p)
            if ziel:
                threading.Thread(target=rohr, args=(c, ziel), daemon=True).start()
                return rohr(ziel, c)
    except (EOFError, OSError): pass

def starten(ort, leer=lambda: False):
    """Am Mac ist der Dienst eine Datei, unter Windows ein Anschluss (Zahl)."""
    if isinstance(ort, int): s = socket.create_server(("127.0.0.1", ort))
    else:
        if os.path.exists(ort): os.remove(ort)
        s = socket.socket(socket.AF_UNIX); s.bind(ort)
    s.listen(16)
    def lauf():
        while True:
            c, _ = s.accept(); threading.Thread(target=bedienen, args=(c, leer), daemon=True).start()
    threading.Thread(target=lauf, daemon=True).start()

if __name__ == "__main__":
    starten(int(sys.argv[1])); threading.Event().wait()
