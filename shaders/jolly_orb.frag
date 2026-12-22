#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uAudioLevel;
uniform float uState;       // 0=idle, 1=hi, 2=listening, 3=thinking, 4=speaking, 5=error
uniform float uSquash;      // spring squash/stretch (-1..1)
uniform float uBlink;       // 0=open, 1=closed
uniform float uShake;       // horizontal wobble offset (-1..1)
uniform vec2 uEyeOffset;    // smooth gaze offset (-0.06..0.06)
uniform float uSleep;       // 0=awake, 1=cozy sleeping
uniform float uTilt;        // playful jelly lean (-1..1)

out vec4 fragColor;

float sdJolly(vec3 p) {
    // Playful jelly shear/tilt + squash & stretch
    p.x -= p.y * uTilt * 0.22;

    float sy = 1.0 - uSquash * 0.20;
    float sxz = 1.0 + uSquash * 0.13;
    vec3 q = vec3(p.x / sxz, p.y / sy, p.z / sxz);

    // Plump mochi/cloud-jelly taper: slightly narrower dome top, fuller base
    float taper = 1.0 + 0.18 * clamp(-q.y, -1.0, 1.0);
    q.x /= taper;
    q.z /= taper;

    float rippleAmp = 0.0;
    if (uState > 1.5 && uState < 2.5) {
        rippleAmp = 0.014 + uAudioLevel * 0.045;
    } else if (uState > 2.5 && uState < 3.5) {
        rippleAmp = 0.016;
    } else if (uState > 3.5 && uState < 4.5) {
        rippleAmp = 0.012 + uAudioLevel * 0.04;
    }
    float wave = sin(q.x * 6.5 + uTime * 4.8) * cos(q.y * 5.5 - uTime * 3.8) * rippleAmp;

    vec3 r = vec3(1.12, 0.86, 0.96);
    return (length(q / r) - 0.50) * min(min(r.x, r.y), r.z) + wave;
}

vec3 calcNormal(vec3 p) {
    const float eps = 0.004;
    vec2 k = vec2(1.0, -1.0);
    return normalize(
        k.xyy * sdJolly(p + k.xyy * eps) +
        k.yyx * sdJolly(p + k.yyx * eps) +
        k.yxy * sdJolly(p + k.yxy * eps) +
        k.xxx * sdJolly(p + k.xxx * eps)
    );
}

void main() {
    vec2 fragCoord = FlutterFragCoord().xy;
    vec2 uv = (fragCoord - 0.5 * uSize) / min(uSize.x, uSize.y);

    uv.x -= uShake * 0.055;

    float scaleBoost = (uState > 1.5 && uState < 2.5) ? (1.0 + 0.035 + uAudioLevel * 0.05) : 1.0;
    uv /= scaleBoost;

    vec3 ro = vec3(0.0, 0.0, 2.25);
    vec3 rd = normalize(vec3(uv, -1.68));

    float t = 0.0;
    bool hit = false;
    for (int i = 0; i < 20; i++) {
        vec3 p = ro + rd * t;
        float d = sdJolly(p);
        if (d < 0.003) {
            hit = true;
            break;
        }
        if (t > 3.6) break;
        t += d;
    }

    // 100% transparent outside soft radial fade (zero square background!)
    float distCenter = length(uv * vec2(0.92, 1.08));
    float edgeFade = smoothstep(0.47, 0.27, distCenter);
    float halo = exp(-distCenter * 4.5) * (0.14 + uAudioLevel * 0.14) * edgeFade;
    vec3 haloColor = (uState > 4.5)
        ? vec3(0.55, 0.35, 0.35)
        : mix(vec3(0.85, 0.90, 0.94), vec3(0.64, 0.90, 0.21), step(1.5, uState) * 0.25);

    if (!hit) {
        fragColor = vec4(haloColor * halo, halo);
        return;
    }

    vec3 p = ro + rd * t;
    vec3 n = calcNormal(p);
    vec3 v = normalize(-rd);

    // Rich 3D studio lighting: key + cool fill + soft rim + subsurface
    vec3 keyDir = normalize(vec3(-0.52, 0.74, 0.65));
    vec3 fillDir = normalize(vec3(0.65, -0.35, 0.50));
    float diffKey = clamp(dot(n, keyDir) * 0.5 + 0.5, 0.0, 1.0);
    float diffFill = clamp(dot(n, fillDir) * 0.5 + 0.5, 0.0, 1.0);
    float fresnel = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.3);

    vec3 pearlShadow = vec3(0.70, 0.75, 0.80);
    vec3 pearlMid = vec3(0.93, 0.95, 0.97);
    vec3 pearlBright = vec3(1.0, 1.0, 1.0);

    vec3 bodyColor = mix(pearlShadow, pearlMid, smoothstep(0.12, 0.68, diffKey));
    bodyColor = mix(bodyColor, pearlBright, smoothstep(0.65, 0.96, diffKey));
    bodyColor += vec3(0.04, 0.05, 0.06) * diffFill;

    // Subtle 3D contact shadow at bottom
    float bottomShade = smoothstep(-0.18, -0.58, p.y) * 0.10;
    bodyColor -= vec3(bottomShade * 0.55, bottomShade * 0.45, bottomShade * 0.35);

    if (uState > 2.5 && uState < 3.5) {
        float shimmer = 0.5 + 0.5 * sin(p.x * 7.0 + p.y * 5.0 - uTime * 4.5);
        bodyColor += vec3(0.03, 0.06, 0.02) * shimmer;
    }

    if (uState > 4.5) {
        bodyColor = mix(bodyColor, vec3(0.84, 0.76, 0.76), 0.25);
    }

    // Glossy 3D specular highlights
    vec3 h1 = normalize(keyDir + v);
    float spec1 = pow(max(dot(n, h1), 0.0), 44.0) * 0.62;
    vec3 h2 = normalize(fillDir + v);
    float spec2 = pow(max(dot(n, h2), 0.0), 18.0) * 0.14;
    bodyColor += vec3(spec1 + spec2);
    bodyColor += vec3(0.94, 0.97, 1.0) * fresnel * 0.34;

    // Two expressive glossy black dot eyes (shifted slightly with tilt)
    vec2 eyeSpace = uv - vec2(uEyeOffset.x + uTilt * 0.04, 0.03 + uEyeOffset.y);
    vec2 leftEyePos = vec2(-0.142, 0.0);
    vec2 rightEyePos = vec2(0.142, 0.0);

    float blinkFactor = clamp(max(uBlink, uSleep * 0.90), 0.0, 1.0);
    bool isSquint = (uState > 0.5 && uState < 1.5) || (uState > 4.5);
    float eyeScaleY = mix(1.0, 0.13, blinkFactor);
    if (isSquint) {
        eyeScaleY *= 0.45;
    }

    vec2 dL = (eyeSpace - leftEyePos) / vec2(1.0, eyeScaleY);
    vec2 dR = (eyeSpace - rightEyePos) / vec2(1.0, eyeScaleY);
    float rEye = 0.056;

    float eyeMaskL = 1.0 - smoothstep(rEye - 0.008, rEye + 0.004, length(dL));
    float eyeMaskR = 1.0 - smoothstep(rEye - 0.008, rEye + 0.004, length(dR));
    float eyeMask = max(eyeMaskL, eyeMaskR);

    float catchL = 1.0 - smoothstep(0.011, 0.018, length(eyeSpace - (leftEyePos + vec2(-0.017, 0.018))));
    float catchR = 1.0 - smoothstep(0.011, 0.018, length(eyeSpace - (rightEyePos + vec2(-0.017, 0.018))));
    float catchLight = max(catchL, catchR) * (1.0 - blinkFactor) * (isSquint ? 0.35 : 1.0);

    vec3 eyeColor = vec3(0.04, 0.05, 0.06) + vec3(0.90) * catchLight;
    vec3 finalRgb = mix(bodyColor, eyeColor, eyeMask);

    fragColor = vec4(finalRgb, 1.0);
}
