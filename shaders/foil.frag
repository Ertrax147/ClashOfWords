#version 460 core

#include <flutter/runtime_effect.glsl>

// Foil de bolsa metálica: una normal "inflada" (abultada al centro y plana
// en los sellos de arriba y abajo) iluminada desde la posición de la luz
// (uLight, de 0 a 1). Da brillo especular con arcoíris suave y oscurece el
// lado que gira hacia atrás.
uniform vec2 uSize;
uniform vec2 uLight;

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float puff = smoothstep(0.02, 0.14, uv.y) * (1.0 - smoothstep(0.84, 0.95, uv.y));
  vec2 p = (uv - 0.5) * 2.0;
  vec3 n = normalize(vec3(p.x * 0.85 * puff, p.y * 0.35 * puff, 1.0));
  vec3 l = normalize(vec3((uLight.x - 0.5) * 2.4, (uLight.y - 0.5) * 2.4, 0.9));
  vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
  float diffuse = dot(n, l);
  float flatLight = l.z;
  float dark = clamp((flatLight - diffuse) * 0.55, 0.0, 0.5);
  float spec = pow(max(dot(n, h), 0.0), 38.0) * 0.8;
  float sheen = pow(max(dot(n, h), 0.0), 7.0) * 0.18;
  vec3 rainbow = 0.5 + 0.5 * cos(6.2831 * (vec3(0.0, 0.33, 0.67) + uv.x * 0.5 + uv.y * 0.35 + uLight.x * 0.9));
  float s = clamp(spec + sheen, 0.0, 1.0);
  vec3 col = mix(rainbow, vec3(1.0), 0.75) * s;
  float a = clamp(s + dark * (1.0 - s), 0.0, 1.0);
  fragColor = vec4(col, a);
}
