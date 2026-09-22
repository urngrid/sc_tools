extends RefCounted

const STRAIGHT_ALPHA_MULTIPLY_SHADER := """
shader_type canvas_item;
render_mode blend_mul, unshaded;

void fragment() {
	vec4 tex_color = texture(TEXTURE, UV) * COLOR;
	COLOR = vec4(mix(vec3(1.0), tex_color.rgb, tex_color.a), 1.0);
}
"""

static func apply_straight_alpha_materials(sprite: Object) -> void:
	if sprite == null:
		return
	if sprite.has_method("set_multiply_material"):
		sprite.call("set_multiply_material", _create_straight_alpha_multiply_material())

static func _create_straight_alpha_multiply_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = STRAIGHT_ALPHA_MULTIPLY_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	return material
