#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uAudioLevel;
uniform float uState;       // 0=idle, 1=hi, 2=listening, 3=thinking, 4=speaking, 5=error
uniform float uSquash;      // spring squash/stretch (-1..1)
uniform float uBlink;       // 0=open, 1=closed
uniform float uShake;       // horizontal wobble offset (-1..1)

out vec4 fragColor;

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// Soft cloud-jelly 3D SDF: slightly wider base, rounded dome top
float sdJolly(vec3 p) {
    // Apply squash & stretch
    float sy = 1.0 - uSquash * 0.16;
    float sxz = 1.0 + uSquash * 0.10;
    vec3 q = vec3(p.x / sxz, p.y / sy, p.z / sxz);

    // Taper slightly narrower at top, plumper at bottom like a mochi/cloud jelly
    float taper = 1.0 + 0.14 * clamp(-q.y, -1.0, 1.0);
    q.x /= taper;
    q.z /= taper;

    // Organic wobble/ripple when listening, thinking, or speaking
    float rippleAmp = 0.0;
    if (uState > 1.5 && uState < 2.5) {
        rippleAmp = 0.015 + uAudioLevel * 0.045;
    } else if (uState > 2.5 && uState < 3.5) {
        rippleAmp = 0.018;
    } else if (uState > 3.5 && uState < 4.5) {
        rippleAmp = 0.012 + uAudioLevel * 0.04;
    }
    float wave = sin(q.x * 7.0 + uTime * 5.0) * cos(q.y * 6.0 - uTime * 4.0) * rippleAmp;

    vec3 r = vec3(1.12, 0.88, 0.94);
    float d = (length(q / r) - 0.52) * min(min(r.x, r.y), r.z) + wave;
    return d;
}

vec3 calcNormal(vec3 p) {
    const float eps = 0.0025;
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

    // Subtle floating bob + error horizontal shake
    float bob = sin(uTime * 2.2) * 0.018;
    uv.y += bob;
    uv.x -= uShake * 0.06;

    // Listening scale boost
    float scaleBoost = (uState > 1.5 && uState < 2.5) ? (1.0 + 0.04 + uAudioLevel * 0.06) : 1.0;
    uv /= scaleBoost;

    vec3 ro = vec3(0.0, 0.0, 2.2);
    vec3 rd = normalize(vec3(uv, -1.65));

    float t = 0.0;
    bool hit = false;
    for (int i = 0; i < 48; i++) {
        vec3 p = ro + rd * t;
        float d = sdJolly(p);
        if (d < 0.0015) {
            hit = true;
            break;
        }
        if (t > 4.0) break;
        t += d;
    }

    // Soft outer glow halo
    float distCenter = length(uv * vec2(0.9, 1.08));
    float halo = exp(-distCenter * 3.8) * (0.20 + uAudioLevel * 0.18);
    vec3 haloColor = (uState > 4.5)
        ? vec3(0.55, 0.35, 0.35)
        : mix(vec3(0.82, 0.88, 0.90), vec3(0.64, 0.90, 0.21), step(1.5, uState) * 0.25);

    if (!hit) {
        fragColor = vec4(haloColor * halo, halo * 0.85);
        return;
    }

    vec3 p = ro + rd * t;
    vec3 n = calcNormal(p);
    vec3 v = normalize(-rd);

    // Studio key light (top-left) + cool fill + warm rim
    vec3 lightDir = normalize(vec3(-0.55, 0.72, 0.65));
    float diff = clamp(dot(n, lightDir) * 0.5 + 0.5, 0.0, 1.0);
    float fresnel = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.6);

    // Pure white frosted-pearl jelly base
    vec3 pearlDark = vec3(0.75, 0.79, 0.83);
    vec3 pearlBright = vec3(0.99, 0.995, 1.0);
    vec3 bodyColor = mix(pearlDark, pearlBright, smoothstep(0.15, 0.92, diff));

    // Subtle subsurface bottom bounce
    float bottomGlow = smoothstep(-0.2, -0.6, p.y) * 0.08;
    bodyColor -= vec3(bottomGlow * 0.5, bottomGlow * 0.3, 0.0);

    // Thinking shimmer wave across frosted surface
    if (uState > 2.5 && uState < 3.5) {
        float shimmer = 0.5 + 0.5 * sin(p.x * 8.0 + p.y * 5.0 - uTime * 4.5);
        bodyColor += vec3(0.03, 0.06, 0.02) * shimmer;
    }

    // Error brief dim tint
    if (uState > 4.5) {
        bodyColor = mix(bodyColor, vec3(0.84, 0.76, 0.76), 0.28);
    }

    // Glossy specular highlight (top-left + soft secondary)
    vec3 h1 = normalize(lightDir + v);
    float spec1 = pow(max(dot(n, h1), 0.0), 42.0) * 0.55;
    vec3 rimDir = normalize(vec3(0.6, -0.5, 0.4));
    vec3 h2 = normalize(rimDir + v);
    float spec2 = pow(max(dot(n, h2), 0.0), 20.0) * 0.14;

    bodyColor += vec3(spec1 + spec2);
    bodyColor += vec3(0.92, 0.96, 1.0) * fresnel * 0.32;

    // Two expressive glossy black dot eyes (no mouth, no nose, no limbs)
    float eyeDriftX = (uState > 2.5 && uState < 3.5) ? sin(uTime * 1.8) * 0.045 : 0.0;
    float eyeDriftY = (uState > 2.5 && uState < 3.5) ? cos(uTime * 1.3) * 0.025 : 0.0;

    vec2 eyeSpace = uv - vec2(eyeDriftX, 0.03 + eyeDriftY);
    vec2 leftEyePos = vec2(-0.145, 0.0);
    vec2 rightEyePos = vec2(0.145, 0.0);

    float blinkFactor = clamp(uBlink, 0.0, 1.0);
    // Happy squint in 'hi' (state 1) or 'error' (state 5)
    bool isSquint = (uState > 0.5 && uState < 1.5) || (uState > 4.5);
    float eyeScaleY = mix(1.0, 0.14, blinkFactor);
    if (isSquint) {
        eyeScaleY *= 0.48;
    }

    vec2 dL = (eyeSpace - leftEyePos) / vec2(1.0, eyeScaleY);
    vec2 dR = (eyeSpace - rightEyePos) / vec2(1.0, eyeScaleY);
    float rEye = 0.056;

    float eyeMaskL = 1.0 - smoothstep(rEye - 0.008, rEye + 0.004, length(dL));
    float eyeMaskR = 1.0 - smoothstep(rEye - 0.008, rEye + 0.004, length(dR));
    float eyeMask = max(eyeMaskL, eyeMaskR);

    // Tiny glossy catchlight inside each eye
    float catchL = 1.0 - smoothstep(0.011, 0.018, length(eyeSpace - (leftEyePos + vec2(-0.017, 0.018))));
    float catchR = 1.0 - smoothstep(0.011, 0.018, length(eyeSpace - (rightEyePos + vec2(-0.017, 0.018))));
    float catchLight = max(catchL, catchR) * (1.0 - blinkFactor) * (isSquint ? 0.35 : 1.0);

    vec3 eyeColor = vec3(0.05, 0.06, 0.07) + vec3(0.85) * catchLight;
    vec3 finalRgb = mix(bodyColor, eyeColor, eyeMask);

    // Soft anti-aliased edge
    fragColor = vec4(finalRgb, 1.0);
}
