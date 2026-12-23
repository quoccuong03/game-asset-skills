# Minimal App Store Connect API client. Usage:
#   python3 -I asc.py GET /v1/apps
#   python3 -I asc.py POST /v1/bundleIds '{"data":{...}}'
import json, time, base64, subprocess, os, sys, urllib.request

def token():
    env = {}
    for l in open(os.path.expanduser("~/.config/unity-ios/asc.env")):
        if "=" in l:
            k, v = l.strip().split("=", 1)
            env[k] = os.path.expandvars(v)
    b = lambda d: base64.urlsafe_b64encode(d).rstrip(b"=")
    h = b(json.dumps({"alg": "ES256", "kid": env["ASC_KEY_ID"], "typ": "JWT"}).encode())
    now = int(time.time())
    p = b(json.dumps({"iss": env["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"}).encode())
    msg = h + b"." + p
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", env["ASC_KEY_PATH"]], input=msg, capture_output=True).stdout
    # DER ECDSA signature -> raw r||s
    i = 3 if der[1] < 0x80 else 4
    rl = der[i]; r = der[i + 1:i + 1 + rl]; j = i + 1 + rl; sl = der[j + 1]; s = der[j + 2:j + 2 + sl]
    return (msg + b"." + b(r[-32:].rjust(32, b"\0") + s[-32:].rjust(32, b"\0"))).decode()

def call(method, path, body=None):
    url = path if path.startswith("http") else "https://api.appstoreconnect.apple.com" + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return r.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")

if __name__ == "__main__":
    m, p = sys.argv[1], sys.argv[2]
    body = json.loads(sys.argv[3]) if len(sys.argv) > 3 else None
    code, res = call(m, p, body)
    print(code)
    print(json.dumps(res, indent=1)[:4000])
