#include <metal_stdlib>
using namespace metal;
#include "SharedTypes.h"

static float hash31(float3 p) {
    p = fract(p * 0.3183099 + float3(0.11, 0.17, 0.13));
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

static float valueNoise(float3 x) {
    float3 i = floor(x);
    float3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);

    float n000 = hash31(i + float3(0, 0, 0));
    float n100 = hash31(i + float3(1, 0, 0));
    float n010 = hash31(i + float3(0, 1, 0));
    float n110 = hash31(i + float3(1, 1, 0));
    float n001 = hash31(i + float3(0, 0, 1));
    float n101 = hash31(i + float3(1, 0, 1));
    float n011 = hash31(i + float3(0, 1, 1));
    float n111 = hash31(i + float3(1, 1, 1));

    float nx00 = mix(n000, n100, f.x);
    float nx10 = mix(n010, n110, f.x);
    float nx01 = mix(n001, n101, f.x);
    float nx11 = mix(n011, n111, f.x);
    float nxy0 = mix(nx00, nx10, f.y);
    float nxy1 = mix(nx01, nx11, f.y);
    return mix(nxy0, nxy1, f.z);
}

static float fbm(float3 p) {
    float sum = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 4; ++i) {
        sum += amp * valueNoise(p);
        p = p * 2.03 + 17.1;
        amp *= 0.5;
    }
    return sum;
}

static float3 curlNoise(float3 p) {
    const float e = 0.12;
    float n1 = fbm(p + float3(0, e, 0));
    float n2 = fbm(p - float3(0, e, 0));
    float n3 = fbm(p + float3(0, 0, e));
    float n4 = fbm(p - float3(0, 0, e));
    float n5 = fbm(p + float3(e, 0, 0));
    float n6 = fbm(p - float3(e, 0, 0));
    float a = (n1 - n2) - (n3 - n4);
    float b = (n3 - n4) - (n5 - n6);
    float c = (n5 - n6) - (n1 - n2);
    return float3(a, b, c) / (2.0 * e);
}

static float3 rotateY(float3 p, float angle) {
    float s = sin(angle);
    float c = cos(angle);
    return float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}

static float3 rotateX(float3 p, float angle) {
    float s = sin(angle);
    float c = cos(angle);
    return float3(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
}

static float3 filamentPoint(float4 orbit, float stream, float seed, float time, float radius) {
    float t = orbit.z + time * orbit.y;
    float3 p = float3(
        cos(t * 1.15 + stream * 1.7),
        sin(t * 0.83 + stream * 2.4) * (0.35 + 0.25 * sin(stream * 5.0)),
        sin(t * 1.05 + stream * 0.9)
    );
    p = rotateX(p, orbit.w + 0.35 * sin(stream * 3.1));
    p = rotateY(p, stream * 2.3 + 0.4 * sin(t * 0.7 + stream));
    float3 n = normalize(p + 0.0001);
    float radial = orbit.x
        + 0.12 * sin(t * 2.4 + stream * 4.0)
        + 0.07 * sin(t * 5.1 + seed * 8.0)
        + 0.05 * fbm(float3(t * 1.3, stream, time * 0.08));
    radial = clamp(radial, 0.42, 1.02);
    float3 displaced = n * radius * radial;
    displaced += curlNoise(displaced * 1.6 + float3(stream, time * 0.12, seed)) * radius * 0.16;
    return displaced;
}

static float saturatef(float v) {
    return clamp(v, 0.0, 1.0);
}

static float smoothf(float v) {
    float x = saturatef(v);
    return x * x * (3.0 - 2.0 * x);
}

static float mixf(float a, float b, float t) {
    return a + (b - a) * t;
}

static float3 hslToRGB(float hue, float saturation, float lightness) {
    float c = (1.0 - abs(2.0 * lightness - 1.0)) * saturation;
    float h = hue / 60.0;
    float x = c * (1.0 - abs(fmod(h, 2.0) - 1.0));
    float m = lightness - c * 0.5;
    float3 rgb;
    if (h < 1.0) rgb = float3(c, x, 0.0);
    else if (h < 2.0) rgb = float3(x, c, 0.0);
    else if (h < 3.0) rgb = float3(0.0, c, x);
    else if (h < 4.0) rgb = float3(0.0, x, c);
    else if (h < 5.0) rgb = float3(x, 0.0, c);
    else rgb = float3(c, 0.0, x);
    return rgb + float3(m);
}

static void deformFace(
    FaceAttributes face,
    constant FaceUniforms &faceUniforms,
    thread float3 &position,
    thread float &alpha,
    thread float &iris,
    thread float &luma
) {
    float blink = faceUniforms.expression.x;
    float smile = faceUniforms.expression.y;
    float kind = face.weights3.y;
    luma = face.target.w;

    if (kind > 1.5) {
        float eyeX = face.weights3.w < 0.0 ? -0.226 : 0.232;
        position = float3(face.target.x, face.target.y, 0.255 + 0.023 * sin((face.target.x - eyeX) / 0.105 * 3.14159265));
        alpha = smoothf((blink - 0.12) / 0.75) * (0.16 + 0.12 * face.weights3.z);
        luma = 0.46 + 0.12 * face.weights3.z;
        iris = 0.0;
        return;
    }
    if (kind > 0.5) {
        position = float3(face.target.x, face.target.y, 0.255);
        alpha = 0.0;
        iris = 0.0;
        return;
    }

    float jaw = faceUniforms.pose.x;
    float open = faceUniforms.pose.y;
    float spread = faceUniforms.pose.z;
    float roundness = faceUniforms.pose.w;
    float x = face.target.x;
    float y = face.target.y;
    float z = face.target.z;
    float mouth = face.weights0.x;
    float arch = face.weights0.y;
    float lipFall = face.weights0.z;
    float lipY = face.weights0.w;
    float lowerMix = face.weights1.y;
    float jawRegion = face.weights1.z;
    float smileRegion = face.weights1.w;
    float eyeMask = face.weights2.x;
    float lidSeam = face.weights2.y;
    float insideEye = face.weights2.z;
    float cheek = face.weights2.w;
    float cheekPull = face.weights3.x;

    float width = 1.0 + 0.20 * spread - 0.42 * roundness;
    float smileLift = 0.030 * smile * smileRegion + 0.008 * smile * cheek;
    float opening = open * arch;
    float lipDelta = mixf(-0.012, 0.063, lowerMix) * opening * lipFall;
    float jawDelta = 0.023 * jaw * jawRegion;
    float outX = x * (1.0 + (width - 1.0) * mouth) + sign(x) * 0.006 * (spread - roundness) * cheekPull;
    float outY = y + lipDelta + jawDelta - smileLift - 0.004 * spread * cheekPull;
    float outZ = z + 0.027 * roundness * mouth - 0.015 * jaw * jawRegion;
    float gapTop = lipY - 0.012 * opening - smileLift;
    float gapBottom = lipY + 0.063 * opening + 0.004 * jaw * arch - smileLift;
    float inside = min(outY - gapTop, gapBottom - outY);
    float aperture = 1.0 - smoothf(inside / 0.013) * smoothf((open - 0.07) / 0.15) * smoothf(arch / 0.20);
    outY = mixf(outY, lidSeam, blink * eyeMask * 0.88);
    alpha = aperture * (1.0 - 0.92 * blink * insideEye) * (1.0 - 0.42 * blink * eyeMask);
    iris = 1.0 - blink * eyeMask;
    position = float3(outX, outY, outZ);
}

kernel void updateParticles(
    device Particle *particles [[buffer(0)]],
    constant RenderUniforms &uniforms [[buffer(1)]],
    const device FaceAttributes *faces [[buffer(2)]],
    constant FaceUniforms &faceUniforms [[buffer(3)]],
    uint id [[thread_position_in_grid]]
) {
    uint count = uint(uniforms.flags.y);
    if (id >= count) {
        return;
    }

    Particle particle = particles[id];
    uint population = uint(particle.meta.x);
    float seed = particle.restSeed.w;
    float time = uniforms.viewportTime.z;
    float rotationSpeed = uniforms.visual1.x;
    float turbulence = uniforms.visual1.y;
    float outerDensity = uniforms.visual1.z;
    float orbRadius = uniforms.visual0.w;
    float breathAmount = uniforms.flags.z;
    float preset = uniforms.visual3.w;

    if (preset < 0.5) {
        float a0 = particle.orbit.x;
        float z = particle.orbit.y;
        float sizeSeed = particle.orbit.z;
        float colorSeed = particle.orbit.w;
        float angularPhase = uniforms.visual3.x;
        float breathingMultiplier = uniforms.visual3.z;
        float a = a0 + angularPhase * (0.4 + 0.4 * sizeSeed);
        float ring = sqrt(max(0.0, 1.0 - z * z));
        float x = cos(a) * ring;
        // HTML canvas Y grows downward; Metal clip Y grows upward.
        float y = -z;
        float depth = sin(a) * ring;
        float radius = 1.0 + breathingMultiplier * (3.0 / 85.0) * sin(time * 2.0);
        float r = radius + (5.0 / 85.0) * sin(5.0 * a + 3.0 * time + 7.0 * z);
        float3 orbPosition = float3(x, y, depth) * r;
        bool primary = particle.meta.w > 0.5;
        float morph = faceUniforms.morph.y;
        float orbAlpha = primary ? (0.18 + 0.36 * (depth + 1.0)) : 0.0;
        float orbPoint = primary ? (0.6 + 1.7 * sizeSeed) : 0.28;
        float orbRadiusPoints = uniforms.visual2.w;
        float orbSizePoints = orbPoint * (orbRadiusPoints / 85.0);

        if (morph < 0.0001) {
            particle.positionSize.xyz = orbPosition;
            particle.positionSize.w = orbSizePoints;
            particle.velocityBrightness.w = orbAlpha;
            particles[id] = particle;
            return;
        }

        FaceAttributes face = faces[id];
        float3 deformed;
        float faceMask;
        float iris;
        float luma;
        deformFace(face, faceUniforms, deformed, faceMask, iris, luma);

        const float faceScale = 158.0 / 95.0;
        float3 facePosition = float3(deformed.x, -deformed.y, deformed.z) * faceScale;
        float yaw = faceUniforms.morph.z + 0.075 * sin(time * 0.8);
        float yawCos = cos(yaw);
        float yawSin = sin(yaw);
        float rx = facePosition.x * yawCos + facePosition.z * yawSin;
        float depthYaw = -facePosition.x * yawSin + facePosition.z * yawCos;
        float perspectiveDistance = 640.0 / 95.0;
        float perspective = perspectiveDistance / max(perspectiveDistance - depthYaw, 0.2);
        facePosition.x = (rx - (25.0 / 95.0) * yawSin) * perspective;
        facePosition.y *= perspective;
        facePosition.z = depthYaw;

        float arc = sin(3.14159265 * morph) * ((14.0 + 18.0 * sizeSeed) / 95.0);
        float3 mixed = mix(orbPosition, facePosition, morph);
        mixed.x += arc * sin(a + time * 0.8);
        mixed.y += arc * cos(a * 0.67 - time * 0.7);

        float nx = face.target.x;
        float ny = face.target.y;
        float eyeX = nx < 0.0 ? -0.226 : 0.232;
        float eyeDistance = length(float2(nx - eyeX, ny + 0.16));
        float irisRim = 0.58 * exp(-pow((eyeDistance - 0.039) / 0.010, 2.0));
        float eyeGlint = 0.96 * exp(-(pow((nx - eyeX + 0.011) / 0.013, 2.0) + pow((ny + 0.174) / 0.013, 2.0)));
        bool reserve = face.weights3.y > 0.5;
        float tone = max(saturatef((luma - 0.055) / 0.78), max(reserve ? 0.0 : irisRim * iris, reserve ? 0.0 : eyeGlint * iris));
        float luminance = pow(tone, 1.12);
        float shimmer = 0.96 + 0.04 * sin(time * 2.0 + colorSeed * 6.2831853);
        bool lightContrast = faceUniforms.morph.w > 0.5;
        float faceAlpha = reserve
            ? faceMask
            : ((lightContrast ? (0.28 + 0.37 * (1.0 - luminance)) : (0.05 + 0.79 * luminance)) * faceMask);
        faceAlpha *= shimmer;
        float facePoint = lightContrast
            ? (0.49 + 0.27 * (1.0 - luminance) + 0.18 * sizeSeed)
            : (0.34 + 0.59 * luminance + 0.20 * sizeSeed);
        float faceSizePoints = facePoint * (orbRadiusPoints / 95.0);
        float alpha = mixf(orbAlpha, faceAlpha, morph);
        float sizePoints = mixf(orbSizePoints, faceSizePoints, morph);

        float hue = mixf(195.0 + 35.0 * colorSeed, 193.0 + 19.0 * colorSeed, morph);
        float light = lightContrast
            ? mixf(38.0 + 25.0 * colorSeed, 18.0 + 57.0 * luminance, morph)
            : mixf(55.0 + 40.0 * colorSeed, 59.0 + 36.0 * luminance, morph);
        particle.color.xyz = hslToRGB(hue, 1.0, light / 100.0);
        particle.positionSize = float4(mixed, sizePoints);
        particle.velocityBrightness.w = alpha;
        particles[id] = particle;
        return;
    }

    if (population == ParticlePopulationOuter && fract(seed * 17.13) > outerDensity) {
        particle.velocityBrightness.w = 0.0;
        particles[id] = particle;
        return;
    }

    float localTime = time;
    float angular = rotationSpeed * (0.55 + particle.meta.z);
    float3 rest = particle.restSeed.xyz;
    float3 position;

    if (population == ParticlePopulationFilament) {
        float stream = particle.meta.w;
        position = filamentPoint(particle.orbit, stream, seed, localTime, orbRadius);
        float width = uniforms.visual2.z * orbRadius;
        float3 scatter = particle.restSeed.xyz;
        position += scatter * width * (0.35 + 0.40 * fract(seed * 13.7));
        float3 flow = curlNoise(position * 1.7 + localTime * 0.10 + stream) * turbulence * 0.07 * orbRadius;
        position += flow;
        particle.velocityBrightness.xyz = float3(0.0);
    } else {
        float3 spun = rotateY(rest, localTime * angular);
        spun = rotateX(spun, localTime * angular * 0.27);

        float noiseScale = population == ParticlePopulationOuter ? 1.15 : 1.85;
        float noiseAmp = turbulence * orbRadius;
        if (population == ParticlePopulationInner) {
            noiseAmp *= 0.40;
        } else if (population == ParticlePopulationOuter) {
            noiseAmp *= 1.25;
        } else if (population == ParticlePopulationHaze) {
            noiseAmp *= 0.70;
        }

        float3 flow = curlNoise(spun * noiseScale + float3(localTime * 0.13, seed, localTime * 0.07));
        float breath = 1.0 + breathAmount * sin(localTime * 0.72 + seed * 1.7);
        position = (spun + flow * noiseAmp) * breath;

        if (population == ParticlePopulationOuter) {
            float drift = 1.0 + 0.08 * sin(localTime * 0.35 + seed * 8.0);
            position *= drift;
        }
    }

    float twinkle = 0.80 + 0.20 * sin(localTime * (1.1 + seed * 2.4) + seed * 20.0);
    float brightness = particle.color.w * twinkle;
    if (population == ParticlePopulationMain || population == ParticlePopulationHaze) {
        float cavity = fbm(rest * 2.15 + float3(2.4, 0.7, 1.3));
        float interior = 1.0 - smoothstep(0.62, 0.92, length(rest));
        brightness *= mix(1.0, smoothstep(0.28, 0.50, cavity), interior);
    }
    if (population == ParticlePopulationInner) {
        brightness *= mix(0.72, 1.0, uniforms.visual0.y);
    } else if (population == ParticlePopulationHaze) {
        brightness *= uniforms.visual2.x;
    } else if (population == ParticlePopulationFilament) {
        brightness *= uniforms.visual2.y;
        float fade = smoothstep(0.0, 0.18, particle.orbit.z) * smoothstep(2.6, 1.7, particle.orbit.z);
        brightness *= 0.35 + 0.65 * fade;
    }

    particle.positionSize.xyz = position;
    particle.velocityBrightness.w = brightness;
    particles[id] = particle;
}
