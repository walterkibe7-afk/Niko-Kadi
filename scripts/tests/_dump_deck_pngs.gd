extends SceneTree

# Throwaway helper: rasterises every deck SVG to PNG for contact sheets.

func _initialize() -> void:
	var out_root := "res://.godot/deck_png"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_root))
	var count := 0
	for deck in CosmeticsCatalog.get_decks():
		var out_dir := "%s/%s" % [out_root, deck.id]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
		var dir := DirAccess.open(deck.asset_dir)
		if dir == null:
			print("MISSING DIR ", deck.asset_dir)
			continue
		var names := dir.get_files()
		names.sort()
		for file_name in names:
			if not file_name.ends_with(".svg"):
				continue
			var tex := load(deck.asset_dir.path_join(file_name)) as Texture2D
			if tex == null:
				print("MISSING TEX ", deck.id, "/", file_name)
				continue
			var img := tex.get_image()
			img.resize(150, 210, Image.INTERPOLATE_LANCZOS)
			img.save_png("%s/%s" % [out_dir, file_name.get_basename() + ".png"])
			count += 1
	print("DUMPED ", count)
	quit(0)
