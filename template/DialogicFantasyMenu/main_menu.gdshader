shader_type canvas_item;

uniform float speed = 0.05;

void fragment() {
    // fract() заставляет координаты бесконечно циклиться от 0.0 до 1.0
    vec2 shifted_uv = vec2(fract(UV.x + TIME * speed), UV.y);
    COLOR = texture(TEXTURE, shifted_uv);
}