#version 460 core

#include <flutter/runtime_effect.glsl>

// Foil holográfico: un reflejo que sigue la luz (uLight, de 0 a 1) y un
// arcoíris suave que cambia con el ángulo.
uniform vec2 uSize;
uniform vec2 uLight;

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float d = distance(uv * vec2(0.6, 1.0), uLight * vec2(0.6, 1.0));
  float spec = exp(-d * d * 14.0);
  float stripes = 0.5 + 0.5 * sin((uv.x * 0.7 + uv.y * 1.3 - uLight.x * 1.6) * 22.0);
  vec3 rainbow = 0.5 + 0.5 * cos(6.2831 * (vec3(0.0, 0.33, 0.67) + uv.x * 0.5 + uv.y * 0.35 + uLight.x * 0.9));
  float a = spec * 0.5 + stripes * 0.12 * exp(-d * 2.5);
  vec3 col = mix(rainbow, vec3(1.0), spec * 0.8) * a;
  fragColor = vec4(col, a);
}
