import json, urllib.request

url = "https://api.github.com/repos/godotengine/godot/releases"
req = urllib.request.Request(url, headers={"Accept": "application/vnd.github.v3+json", "User-Agent": "Mozilla/5.0"})
with urllib.request.urlopen(req, timeout=30) as resp:
    data = json.loads(resp.read().decode())

for release in data:
    tag = release.get("tag_name", "")
    if any(v in tag for v in ["4.7", "4.6", "4.5"]):
        assets = [a["name"] for a in release.get("assets", [])]
        print(f"{tag}: {assets}")
