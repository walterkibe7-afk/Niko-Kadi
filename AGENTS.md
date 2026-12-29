# Regression Sandbox Rules

- Use only the documented Godot installation and existing Podman image; keep
  tool discovery within approved project paths.
- Do not install, download, replace, or substitute tools.
- Run tests only in the isolated copied workspace through
  `.sandbox\run-regression.ps1`; never test directly against the original
  project.
- Preserve dirty files and sandbox evidence. Do not use automatic cleanup,
  reset, restore, stash, or destructive mirroring.
- Keep changes narrowly scoped and obtain approval before expanding scope.

# What to Pull

Pull `master` from `origin`. It holds all finished work; no other branch is
needed.

```sh
git status
git fetch origin
git checkout master
git pull --ff-only origin master
git merge-base --is-ancestor 0227d79 HEAD && echo "up to date with the fixes"
```

- If there are local changes or the pull is refused, stop and ask the owner. Do
  not force, reset, stash, or overwrite anything.
- `origin/music-tracks` has two commits of song lyrics (`docs/music/`) that are
  not in `master`. Leave it alone unless the owner asks for it. The other
  branches are already in `master`.

What the 2026-12-29 commits contain:

| Commit | Contents |
| --- | --- |
| `8771ffb` | App fixes: phone scrolling, name required at sign-up, fewer first-launch stalls, Niko Kadi timing on the Wi-Fi host |
| `e94a24f` | Online server package rebuilt in `build/server/`, plus a Niko Kadi server test |
| `1f7e732` | README server steps and `docs/PROJECT_STATUS.md` |
| `0227d79` | Two- and four-player server tests updated |

# After Pulling

1. Do not install the `Kadi.apk` in this repository. It is from 2026-12-26 and
   has none of these fixes. A new APK must be exported from the pulled source.
2. Exporting needs Godot 4.7.2, its Android export templates, and an
   `export_presets.cfg`. That file is not in the repository (it is ignored by
   Git), so use the owner's existing one. If anything is missing, ask.
3. Export with "Export With Debug" turned off, signed with the owner's key. If
   Android refuses to install over the old app, ask before uninstalling:
   uninstalling erases the player's progress.
4. To confirm the new version is installed, the welcome page must refuse to
   continue without a name.
5. To run the online server, follow "Run the online server" in `README.md`.
   `podman build` downloads system packages, so get the owner's approval first.
   The server and the phones must use the same version.
6. Still to be checked on real phones: Niko Kadi over Wi-Fi with each phone
   hosting in turn, scrolling, and the first launch. Record results in
   `docs/PROJECT_STATUS.md`.

`.sandbox\run-regression.ps1` is not in the repository. If it is missing, ask
the owner before running tests another way.
