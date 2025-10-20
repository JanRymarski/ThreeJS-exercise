// shaders/fragment.glsl
precision highp float;

uniform float iTime;
uniform vec3  iResolution;
uniform vec4  iMouse;
uniform sampler2D iChannel0; // random lookup 256×256 noise
uniform sampler2D iChannel1; // reflection texture
uniform float uSkyMix;       // 0.0 = dark blue, 1.0 = yellow-orange
uniform float uHeightScale;  // scales building height
varying vec2 vUv;

#if defined(GL_OES_standard_derivatives)
#extension GL_OES_standard_derivatives : enable
#endif

// ------------------------------------------------------
// Infinite City  – Hazel Quantock (2013)
// Ported to Three.js by ChatGPT 2025
// ------------------------------------------------------

vec2 Rand(vec2 pos) {
  return texture2D(iChannel0, (pos + 0.5) / 256.0).xz;
}

vec3 VoronoiPoint(vec2 pos, vec2 delta) {
  const float randScale = 0.8;
  vec2 p = floor(pos) + delta;
  vec2 r = (Rand(p) - 0.5) * randScale;
  vec2 c = p + 0.5 + r;
  float l = abs(c.x - pos.x) + abs(c.y - pos.y);
  return vec3(c, l);
}

vec3 Voronoi(vec2 pos) {
  vec3 delta = vec3(-1.0, 0.0, 1.0);
  vec3 point[9];
  point[0] = VoronoiPoint(pos, delta.xx);
  point[1] = VoronoiPoint(pos, delta.yx);
  point[2] = VoronoiPoint(pos, delta.zx);
  point[3] = VoronoiPoint(pos, delta.xy);
  point[4] = VoronoiPoint(pos, delta.yy);
  point[5] = VoronoiPoint(pos, delta.zy);
  point[6] = VoronoiPoint(pos, delta.xz);
  point[7] = VoronoiPoint(pos, delta.yz);
  point[8] = VoronoiPoint(pos, delta.zz);

  vec3 closest;
  closest.z = 1e9;
  for (int i = 0; i < 9; i++) {
    if (point[i].z < closest.z) closest = point[i];
  }

  float t = 1e9;
  for (int i = 0; i < 9; i++) {
    if (point[i].z > closest.z && point[i].z < t) t = point[i].z;
  }

  return vec3(closest.xy, t - closest.z);
}

float DistanceField(vec3 pos, float dist) {
  vec3 v = Voronoi(pos.xz);
  vec2 r = Rand(v.xy * 4.0);
  float f = (0.2 + 0.3 * r.y - v.z) * 0.5;
  float h = mix(0.2, 2.0 * max(0.05, uHeightScale), pow(r.x, 2.0));
  h = pos.y - h;
  h = max(min(h, 0.008 * dist), pos.y - 2.0);
  if (f > 0.0 && h > 0.0)
    f = sqrt(f * f + h * h);
  else
    f = max(f, h);
  f = min(f, pos.y);
  return f;
}

float DistanceField(vec3 pos) { return DistanceField(pos, 10.0); }

vec3 GetNormal(vec3 pos) {
  vec3 n;
  vec2 d = vec2(0.0, 0.04);
  n.x = DistanceField(pos + d.yxx) - DistanceField(pos - d.yxx);
  n.y = DistanceField(pos + d.xyx) - DistanceField(pos - d.xyx);
  n.z = DistanceField(pos + d.xxy) - DistanceField(pos - d.xxy);
  if (dot(n, n) == 0.0) n.y += 1.0;
  return normalize(n);
}

// Soft radial glow falloff (0 at radius r, 1 at center)
float neonGlow(float d, float r) {
  float x = clamp(1.0 - d / r, 0.0, 1.0);
  return x * x;
}

// Night neon ground emission between buildings
vec3 neonGround(vec3 worldPos, float darkness) {
  // only near ground plane
  float nearGround = 1.0 - smoothstep(0.0, 0.25, abs(worldPos.y));
  if (nearGround <= 0.0) return vec3(0.0);

  // random seeds from world grid
  vec2 cell = floor(worldPos.xz);
  vec2 r1 = Rand(cell * 13.37);
  vec2 r2 = Rand(cell * 27.91);
  vec2 r3 = Rand(cell * 41.73);

  vec2 p = worldPos.xz;
  vec2 c1 = cell + r1 * 1.8;
  vec2 c2 = cell + r2 * 1.8;
  vec2 c3 = cell + r3 * 1.8;

  float g1 = neonGlow(length(p - c1), 0.9);
  float g2 = neonGlow(length(p - c2), 0.9);
  float g3 = neonGlow(length(p - c3), 0.9);

  // vibrant palette
  vec3 col1 = vec3(0.90, 0.08, 0.45);
  vec3 col2 = vec3(0.08, 0.75, 0.95);
  vec3 col3 = vec3(0.95, 0.70, 0.18);

  vec3 emission = col1 * g1 + col2 * g2 + col3 * g3;
  float intensity = pow(darkness, 2.0) * 0.6; // subtler at night
  return emission * intensity * nearGround;
}

void main() {
  vec2 fragCoord = vUv * iResolution.xy;
  // Interpret iMouse.xy as yaw/pitch angles in radians, accumulated in JS
  vec2 angles = iMouse.xy;

  // ---------- camera setup ----------
  // Base look direction plus user-controlled angles
  vec2 rot = vec2(-0.2, 0.28) + angles;
  vec3 rayStart = vec3(0.0, 5.0, 0.0) + vec3(1.0, 0.0, 1.0) * iTime;
  rayStart += -10.0 * vec3(sin(rot.x), 0.0, cos(rot.x));
  float zoom = 1.0;

  vec3 rayDir = normalize(vec3(fragCoord.xy - 0.5 * iResolution.xy, iResolution.x * zoom));
  rayDir.yz = rayDir.yz * cos(rot.y) + rayDir.zy * sin(rot.y) * vec2(-1.0, 1.0);
  rayDir.xz = rayDir.xz * cos(rot.x) + rayDir.zx * sin(rot.x) * vec2(1.0, -1.0);

  // ---------- ray march ----------
  float t = 0.0;
  float h = 1.0;
  for (int i = 0; i < 300; i++) {
    if (h < 0.001) break;
    h = DistanceField(rayStart + rayDir * t, t);
    t += h;
  }

  // ---------- shading ----------
  vec3 pos = rayStart + rayDir * t;
  vec3 norm = GetNormal(pos);
  vec3 v = Voronoi(pos.xz);
  vec2 r = Rand(v.xy);
  vec4 albedo = mix(mix(vec4(0.4, 0.2, 0.0, 0.0), vec4(1.0), r.x),
                    mix(vec4(0.0, 0.2, 0.6, 1.0), vec4(0.0), r.x), r.y);

  if (fract(pos.y * 8.0) < 0.4)
    albedo = mix(vec4(0.0), vec4(1.0), r.x);
  albedo.w = mix(albedo.w, 0.0, step(0.2, norm.y));
  albedo = mix(vec4(0.05, 0.05, 0.05, 0.0), albedo, step(0.07, abs(v.z - 0.08)));

  vec3 lighting = max(0.0, dot(norm, normalize(vec3(-2.0, 3.0, -1.0)))) * vec3(1.0, 0.9, 0.8);
  lighting += vec3(0.2);
  vec3 result = albedo.xyz * lighting;

  float fresnel = pow(1.0 + dot(norm, rayDir), 5.0);
  fresnel = clamp(fresnel, 0.0, 1.0);
  fresnel = mix(0.2, 1.0, fresnel);
  vec3 reflection = texture2D(iChannel1, reflect(rayDir, norm).xz / 8.0).rgb * 3.0;
  result = mix(result, reflection, fresnel * albedo.w);

  // If we didn't hit geometry (sky), output sky color directly and exit
  if (h > 0.01) {
    vec3 skyA = vec3(0.05, 0.08, 0.20);      // dark blue
    vec3 skyB = vec3(1.00, 0.75, 0.30);      // yellow-orange
    vec3 sky = mix(skyA, skyB, clamp(uSkyMix, 0.0, 1.0));
    float horizon = smoothstep(-0.2, 0.4, rayDir.y);
    vec3 skyCol = mix(sky * 0.8, sky * 1.3, horizon);
    gl_FragColor = vec4(skyCol, 1.0);
    return;
  }
  // Fog toward sky color based on distance travelled
  vec3 skyA = vec3(0.05, 0.08, 0.20);
  vec3 skyB = vec3(1.00, 0.75, 0.30);
  vec3 sky = mix(skyA, skyB, clamp(uSkyMix, 0.0, 1.0));
  float fog = 1.0 - exp(-t * 0.02);
  result = mix(result, sky, clamp(fog, 0.0, 1.0));

  // Add neon emission at night on the ground
  float darkness = 1.0 - clamp(uSkyMix, 0.0, 1.0);
  result += neonGround(pos, darkness);

  gl_FragColor = vec4(result, 1.0);
}
