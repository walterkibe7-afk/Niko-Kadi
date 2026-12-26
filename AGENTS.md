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
