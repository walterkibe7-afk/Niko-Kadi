import json, urllib.request

url = "https://api.github.com/repos/godotengine/godot/releases"
req = urllib.request.Request(url, headers={"Accept": "application/vnd.github.v3+json", "User-Agent": "Mozilla/5.0"})
with urllib.request.urlopen(req, timeout=30) as resp:
    data = json.loads(resp.read().decode())

for release in data:
    if release.get("tag_name") == "4.7.2-stable":
        for a in release.get("assets", []):
            name = a["name"]
            if "aar" in name.lower() or "template" in name.lower():
                size_mb = round(a["size"] / 1024 / 1024, 1)
                print(f"{name}\t{size_mb} MB\t{a['browser_download_url']}")
