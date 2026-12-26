"""Tut so, als wäre es die iPhone-App. Damit lässt sich das Windows-Programm ohne iPhone testen."""
import glob, hashlib, http.server, json, os, random, sys
z = random.Random(5).randbytes
BILD = __import__("base64").b64decode("/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAAA//EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AP//Z")
D = {0: ("IMG_1.MOV", z(60_000_000)), 1: ("Böse:Name?*.jpg", z(300_000)), 2: ("IMG_1.MOV", z(70_000))}
if "--vergleichen" in sys.argv:
    sys.stdout.reconfigure(encoding="utf-8")
    da = {hashlib.sha256(open(p, "rb").read()).hexdigest() for p in glob.glob(sys.argv[2] + "/**/*", recursive=True) if os.path.isfile(p)}
    gut = sum(hashlib.sha256(d).hexdigest() in da for _, d in D.values())
    print(gut, "von", len(D), "bitgleich,", len(da), "Dateien"); sys.exit(gut != 3 or len(da) != 3)

class H(http.server.BaseHTTPRequestHandler):
    protocol_version="HTTP/1.1"
    def log_message(s,*a):pass
    def j(s,b,c=200):s.send_response(c);s.send_header("Content-Length",str(len(b)));s.send_header("Connection","close");s.end_headers();s.wfile.write(b);s.close_connection=True
    def do_GET(s):
        w=s.path.strip("/").split("/")
        if w==["hallo"]:return s.j(b'{"app":"Umzug","code":"0042","dateien":3}')
        if w[1]=="liste":return s.j(json.dumps({"dateien":[{"n":n,"name":d[0],"ordner":"" if n<2 else "Unbearbeitete Originale","bytes":len(d[1]),"zeit":1.7e9,"stand":0} for n,d in D.items()]}).encode())
        if w[1]=="bild":return s.j(BILD) if w[2]!="1" else s.j(b"nein",404)
        d=D[int(w[2])][1]
        if w[2]=="1":
            s.send_response(200);s.send_header("Transfer-Encoding","chunked");s.end_headers()
            for i in range(0,len(d),70000):c=d[i:i+70000];s.wfile.write(b"%x\r\n"%len(c)+c+b"\r\n")
            s.wfile.write(b"0\r\n\r\n");s.close_connection=True
        else:s.j(d)
    def do_POST(s):
        w=s.path.strip("/").split("/")
        if w[1] in("weg","ende"):print("POST",*w[1:],flush=True);return s.j(b"ok")
        ok=hashlib.sha256(D[int(w[2])][1]).hexdigest()==w[3];print("POST",w[1],w[2],ok,flush=True);s.j(b"ok",200 if ok else 409)
http.server.ThreadingHTTPServer(("127.0.0.1",51877),H).serve_forever()
