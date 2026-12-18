#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;        // 0, 1: Widget size in logical pixels
uniform float uTime;       // 2: Elapsed time in seconds
uniform float uAudioLevel; // 3: 0.0 to 1.0 real-time volume
uniform float uState;      // 4: 0=idle, 1=hi, 2=listening, 3=thinking, 4=speaking, 5=error
uniform vec2 uPokePos;     // 5, 6: Normalized tap position (-1..1) relative to center
uniform float uPokeForce;  // 7: Decaying spring force (-1..1) for tap jiggle
uniform float uSquash;     // 8: Squash & stretch factor (+ = wider/shorter, - = taller/narrower)
uniform float uErrorTint;  // 9: 0.0 to 1.0 cool-dim tint during error state

out vec4 fragColor;

float hash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
    mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
    u.y
  );
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 3; i++) {
    v += a * noise(p);
    p *= 2.05;
    a *= 0.5;
  }
  return v;
}

float getDisplacement(vec3 p) {
  float t = uTime;
  float disp = 0.0;

  // Gentle organic breathing wobble (all states)
  disp += sin(p.x * 3.0 + t * 1.8) * cos(p.y * 3.0 - t * 1.4) * 0.015;

  // Listening (2) & Speaking (4): Audio-reactive surface ripples
  float isListening = 1.0 - step(0.5, abs(uState - 2.0));
  float isSpeaking  = 1.0 - step(0.5, abs(uState - 4.0));
  float audioActivity = max(isListening, isSpeaking);
  if (audioActivity > 0.0) {
    float rippleSpeed = mix(6.0, 10.0, isSpeaking);
    float ripple = sin(p.x * 5.0 + t * rippleSpeed) *
                   sin(p.y * 5.0 - t * rippleSpeed * 0.8) *
                   cos(p.z * 4.0 + t * 5.0);
    disp += ripple * (0.02 + uAudioLevel * 0.11) * audioActivity;
  }

  // Thinking (3): Smooth rotating internal shimmer wave
  float isThinking = 1.0 - step(0.5, abs(uState - 3.0));
  if (isThinking > 0.0) {
    float angle = atan(p.y, p.x) + t * 2.4;
    disp += sin(angle * 3.0 + p.z * 4.0) * 0.028 * isThinking;
  }

  // Tap poke spring deformation
  if (abs(uPokeForce) > 0.001) {
    vec2 pokeDir = normalize(uPokePos + vec2(0.0001));
    float d = length(p.xy - uPokePos);
    float indent = exp(-d * d * 4.5) * uPokeForce * 0.18;
    float bulge = exp(-length(p.xy + pokeDir * 0.4) * 2.2) * uPokeForce * 0.06;
    disp += -indent + bulge;
  }

  return disp;
}

float mapSphere(vec3 p) {
  float sx = 1.0 + uSquash * 0.18;
  float sy = 1.0 - uSquash * 0.18;
  vec3 sp = vec3(p.x / sx, p.y / sy, p.z);

  float baseRadius = 0.72;
  float isListening = 1.0 - step(0.5, abs(uState - 2.0));
  baseRadius += isListening * (0.035 + uAudioLevel * 0.045);

  return length(sp) - (baseRadius + getDisplacement(normalize(sp)));
}

vec3 calcNormal(vec3 p) {
  const float e = 0.0025;
  return normalize(vec3(
    mapSphere(p + vec3(e, 0.0, 0.0)) - mapSphere(p - vec3(e, 0.0, 0.0)),
    mapSphere(p + vec3(0.0, e, 0.0)) - mapSphere(p - vec3(0.0, e, 0.0)),
    mapSphere(p + vec3(0.0, 0.0, e)) - mapSphere(p - vec3(0.0, 0.0, e))
  ));
}

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 uv = (fragCoord - 0.5 * uSize) / min(uSize.x, uSize.y) * 2.0;

  vec3 ro = vec3(0.0, 0.0, 2.4);
  vec3 rd = normalize(vec3(uv, -1.6));

  float bgDist = length(uv);
  float halo = exp(-bgDist * bgDist * 2.8) * 0.16;
  vec3 haloColor = mix(vec3(0.92, 0.96, 1.0), vec3(0.65, 0.78, 0.92), uErrorTint);
  vec3 finalCol = haloColor * halo;
  float finalAlpha = halo * 0.85;

  float t = 0.0;
  bool hit = false;
  vec3 p = ro;
  for (int i = 0; i < 42; i++) {
    p = ro + rd * t;
    float d = mapSphere(p);
    if (d < 0.0025) {
      hit = true;
      break;
    }
    if (t > 4.2) break;
    t += d * 0.85;
  }

  if (hit) {
    vec3 n = calcNormal(p);
    vec3 viewDir = normalize(ro - p);

    vec3 lightDir = normalize(vec3(-0.65, 0.75, 0.9));
    vec3 fillDir  = normalize(vec3(0.6, -0.7, 0.5));

    float diff = max(dot(n, lightDir), 0.0);
    float fill = max(dot(n, fillDir), 0.0);

    // Pure soft white & icy-pearl palette: #FFFFFF -> #E2E8F0 -> #CBD5E1
    vec3 pureWhite = vec3(1.0, 1.0, 1.0);
    vec3 pearlMid  = vec3(0.886, 0.910, 0.941);
    vec3 pearlDeep = vec3(0.796, 0.835, 0.882);

    float isThinking = 1.0 - step(0.5, abs(uState - 3.0));
    vec2 swirlUv = n.xy * 2.2 + vec2(uTime * (0.18 + isThinking * 0.7), -uTime * 0.14);
    float cloud = fbm(swirlUv);

    vec3 baseColor = mix(pearlDeep, pearlMid, smoothstep(0.0, 0.65, diff + fill * 0.35));
    baseColor = mix(baseColor, pureWhite, smoothstep(0.3, 0.95, diff) * 0.88);
    baseColor = mix(baseColor, pureWhite, cloud * 0.18);

    float centerGlow = pow(max(dot(n, viewDir), 0.0), 1.6);
    baseColor = mix(baseColor, pureWhite, centerGlow * 0.25);

    if (isThinking > 0.0) {
      float band = sin(n.x * 4.5 + n.y * 3.0 - uTime * 3.8) * 0.5 + 0.5;
      vec3 shimmer = mix(vec3(0.86, 0.95, 1.0), vec3(0.95, 0.90, 1.0), band);
      baseColor = mix(baseColor, shimmer, 0.22 * isThinking);
    }

    float fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);
    baseColor += pureWhite * fresnel * 0.52;

    vec3 halfVec = normalize(lightDir + viewDir);
    float specSharp = pow(max(dot(n, halfVec), 0.0), 72.0);
    float specSoft  = pow(max(dot(n, halfVec), 0.0), 18.0);
    baseColor += pureWhite * (specSharp * 0.85 + specSoft * 0.22);

    vec3 rimLight = normalize(vec3(0.7, -0.8, 0.4));
    float rimSpec = pow(max(dot(n, normalize(rimLight + viewDir)), 0.0), 28.0);
    baseColor += vec3(0.90, 0.94, 1.0) * rimSpec * 0.28;

    vec3 coolTint = vec3(0.76, 0.84, 0.95);
    baseColor = mix(baseColor, baseColor * coolTint, uErrorTint * 0.55);

    finalCol = clamp(baseColor, 0.0, 1.0);
    finalAlpha = 1.0;
  }

  fragColor = vec4(finalCol * finalAlpha, finalAlpha);
}
