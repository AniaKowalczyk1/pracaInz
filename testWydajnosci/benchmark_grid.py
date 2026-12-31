import json
import statistics
import time
import urllib.parse
import urllib.request
import urllib.error

LOGIN_URL = "http://localhost:8081/api/auth/login"
BASE_URL = "http://localhost:8081/api/activities/territory/grid"

# WPISZ DANE KONTA TESTOWEGO
LOGIN = "login"
PASSWORD = "hasło"

def get_token():
    payload = json.dumps({"login": LOGIN, "password": PASSWORD}).encode("utf-8")
    req = urllib.request.Request(
        LOGIN_URL,
        data=payload,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req) as resp:
            data = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        raise SystemExit(f"Błąd logowania HTTP {e.code}: {e.read().decode(errors='ignore')}")

    token = data.get("accessToken") or data.get("token") or data.get("jwt")
    if not token:
        raise SystemExit(f"Nie znaleziono tokena w odpowiedzi: {data}")
    return token

TOKEN = get_token()
HEADERS = {"Authorization": f"Bearer {TOKEN}"}

CENTER_LAT, CENTER_LNG = 50.06, 19.94

CASES = [
    ("Bardzo bliskie",       0.01,  0.01),
    ("Bliskie (osiedle)",    0.02,  0.02),
    ("Średnie (dzielnica)",  0.04,  0.04),
    ("Nowy limit (0,005)",   0.05,  0.099),
    ("Powyżej limitu",       0.08,  0.08),   # (powinno zwrócić błąd)
]

for name, d_lat, d_lng in CASES:
    params = urllib.parse.urlencode({
        "minLat": round(CENTER_LAT - d_lat / 2, 6),
        "maxLat": round(CENTER_LAT + d_lat / 2, 6),
        "minLng": round(CENTER_LNG - d_lng / 2, 6),
        "maxLng": round(CENTER_LNG + d_lng / 2, 6),
    })
    url = f"{BASE_URL}?{params}"
    req = urllib.request.Request(url, headers=HEADERS)

    # 1. Rozgrzewka
    try:
        with urllib.request.urlopen(req) as resp:
            resp.read()
    except urllib.error.HTTPError as e:
        print(f"{name:20s} | BŁĄD HTTP {e.code}: {e.read().decode(errors='ignore')}")
        continue

    times_ms = []
    size_bytes = 0
    count = 0

    # 2. 5 właściwych pomiarów
    for _ in range(5):
        t0 = time.perf_counter()
        with urllib.request.urlopen(req) as resp:
            body = resp.read()
        elapsed_ms = (time.perf_counter() - t0) * 1000

        times_ms.append(elapsed_ms)
        size_bytes = len(body)
        count = len(json.loads(body).get("cells", []))

    print(
        f"{name:20s} | pow.: {d_lat*d_lng:.4f} deg² | "
        f"pól: {count:6d} | rozmiar: {size_bytes/1024:8.1f} KB | "
        f"mediana: {statistics.median(times_ms):6.1f} ms | "
        f"min/max: {min(times_ms):.1f}/{max(times_ms):.1f} ms"
    )
