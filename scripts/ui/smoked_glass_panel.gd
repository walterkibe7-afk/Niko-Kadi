class_name SmokedGlassPanel
extends PanelContainer

## Reusable translucent frosted-cream / smoked-parchment glass surface
## with backdrop blur, crisp espresso ink border, and zero green/gold.

@export_enum("base", "elevated", "accent_blue", "accent_violet")
var variant: String = "base" : set = set_variant
@export var corner_radius: int = 16
@export var blur_strength: float = 2.4

const GLASS_SHADER := preload("res://shaders/smoked_glass.gdshader")


func _ready() -> void:
	_apply_style()


func set_variant(value: String) -> void:
	variant = value
	if is_inside_tree():
		_apply_style()


func _apply_style() -> void:
	var sb := StyleBoxFlat.new()
	sb.corner_radius_top_left = corner_radius
	sb.corner_radius_top_right = corner_radius
	sb.corner_radius_bottom_left = corner_radius
	sb.corner_radius_bottom_right = corner_radius
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 6)
	sb.shadow_color = Color(0.141, 0.114, 0.090, 0.14)

	match variant:
		"elevated":
			sb.bg_color = Color(0.980, 0.965, 0.933, 0.84)
			sb.border_color = Color(0.141, 0.114, 0.090, 0.18)
		"accent_blue":
			sb.bg_color = Color(0.929, 0.902, 0.847, 0.82)
			sb.border_color = Color(0.102, 0.086, 0.071, 0.28)
		"accent_violet":
			sb.bg_color = Color(0.945, 0.906, 0.886, 0.82)
			sb.border_color = Color(0.557, 0.122, 0.153, 0.34)
		_:
			sb.bg_color = Color(0.957, 0.937, 0.902, 0.76)
			sb.border_color = Color(0.141, 0.114, 0.090, 0.13)

	add_theme_stylebox_override("panel", sb)

	if GLASS_SHADER != null:
		var mat := ShaderMaterial.new()
		mat.shader = GLASS_SHADER
		mat.set_shader_parameter("blur_amount", blur_strength)
		mat.set_shader_parameter("smoke_tint", sb.bg_color)
		material = mat
