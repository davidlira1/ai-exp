#include <metal_stdlib>
using namespace metal;
#include "SharedTypes.h"

struct ParticleVertexOut {
    float4 position [[position]];
    float2 uv;
    float4 color;
    float brightness;
    float opacity;
    float pointSize;
    float holographic;
};

struct CoreVertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex ParticleVertexOut particleVertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    const device Particle *particles [[buffer(0)]],
    constant RenderUniforms &uniforms [[buffer(1)]]
) {
    const float2 corners[6] = {
        float2(-1.0, -1.0),
        float2( 1.0, -1.0),
        float2(-1.0,  1.0),
        float2(-1.0,  1.0),
        float2( 1.0, -1.0),
        float2( 1.0,  1.0)
    };

    Particle particle = particles[instanceID];
    float brightness = particle.velocityBrightness.w;
    float2 corner = corners[vertexID];

    float4 clip = uniforms.viewProjection * float4(particle.positionSize.xyz, 1.0);
    bool holographic = uniforms.visual3.w < 0.5;
    float sizePoints;
    if (holographic) {
        sizePoints = particle.positionSize.w * uniforms.visual0.x;
    } else {
        float depthScale = clamp(1.20 / max(clip.w, 0.35), 0.48, 1.70);
        sizePoints = uniforms.visual0.x * particle.positionSize.w * depthScale;
        float depthFade = saturate(1.18 - (clip.w - 2.4) * 0.28);
        brightness *= mix(0.55, 1.12, depthFade);
    }
    float sizePixels = sizePoints * uniforms.flags.w;
    // NDC spans 2 units across the drawable, so pixel offsets need a factor of 2.
    // Plasma keeps the previous billboard scale so that preset stays unchanged.
    float ndcScale = holographic ? 2.0 : 1.0;
    float2 ndcOffset = corner * (sizePixels / uniforms.viewportTime.xy) * ndcScale * clip.w;

    ParticleVertexOut out;
    out.position = float4(clip.xy + ndcOffset, clip.z, clip.w);
    out.uv = corner;
    out.color = float4(particle.color.xyz, 1.0);
    out.brightness = holographic ? 1.0 : brightness;
    if (holographic) {
        out.opacity = uniforms.visual1.w * brightness;
    } else {
        out.opacity = uniforms.visual1.w * saturate(0.50 + brightness * 0.80);
        if (uint(particle.meta.x) == ParticlePopulationHaze) {
            out.opacity *= 0.30;
        }
    }
    out.pointSize = sizePixels;
    out.holographic = holographic ? 1.0 : 0.0;

    if (brightness <= 0.001) {
        out.position = float4(2.0, 2.0, 0.0, 1.0);
        out.opacity = 0.0;
    }
    return out;
}

fragment float4 particleFragment(ParticleVertexOut in [[stage_in]]) {
    float r2 = dot(in.uv, in.uv);
    if (r2 > 1.0) {
        discard_fragment();
    }

    if (in.holographic > 0.5) {
        float d = sqrt(r2);
        float falloff = 1.0 - smoothstep(0.62, 1.0, d);
        float alpha = falloff * in.opacity;
        float3 rgb = in.color.rgb * in.brightness;
        return float4(rgb * alpha, alpha);
    }

    float falloff = exp(-r2 * 2.9) * (1.0 - r2);
    float core = exp(-r2 * 11.0);
    float alpha = falloff * in.opacity * 0.80;
    float3 rgb = in.color.rgb * (0.62 + 0.58 * core) * in.brightness * 1.45;
    return float4(rgb * falloff, alpha);
}

vertex CoreVertexOut coreVertex(
    uint vertexID [[vertex_id]],
    constant RenderUniforms &uniforms [[buffer(1)]]
) {
    const float2 corners[6] = {
        float2(-1.0, -1.0),
        float2( 1.0, -1.0),
        float2(-1.0,  1.0),
        float2(-1.0,  1.0),
        float2( 1.0, -1.0),
        float2( 1.0,  1.0)
    };

    float2 corner = corners[vertexID];
    float radiusPoints = uniforms.visual3.w < 0.5
        ? uniforms.visual2.w * (135.0 / 85.0)
        : max(uniforms.visual2.w * 0.11, 8.0);
    float radiusPixels = radiusPoints * uniforms.flags.w;
    float4 clip = uniforms.viewProjection * float4(0.0, 0.0, 0.0, 1.0);
    float ndcScale = uniforms.visual3.w < 0.5 ? 2.0 : 1.0;
    float2 ndcOffset = corner * (radiusPixels / uniforms.viewportTime.xy) * ndcScale * clip.w;

    CoreVertexOut out;
    out.position = float4(clip.xy + ndcOffset, clip.z, clip.w);
    out.uv = corner;
    return out;
}

fragment float4 coreFragment(
    CoreVertexOut in [[stage_in]],
    constant RenderUniforms &uniforms [[buffer(1)]]
) {
    float r2 = dot(in.uv, in.uv);
    if (r2 > 1.0) {
        discard_fragment();
    }

    float intensity = uniforms.visual0.y * uniforms.visual1.w;
    bool holographic = uniforms.visual3.w < 0.5;
    if (holographic) {
        float t = sqrt(r2);
        float alpha;
        float3 rgb;
        if (t < 0.5) {
            float u = t / 0.5;
            alpha = mix(0.24, 0.08, u);
            rgb = mix(float3(0.40, 0.85, 1.0), float3(0.00, 0.75, 1.0), u);
        } else {
            float u = (t - 0.5) / 0.5;
            alpha = mix(0.08, 0.0, u);
            rgb = float3(0.00, 0.75, 1.0);
        }
        alpha *= intensity * uniforms.visual4.z;
        return float4(rgb * alpha, alpha);
    }

    float falloff = exp(-r2 * 2.1) * (1.0 - r2);
    float alpha = falloff * 0.16 * intensity;
    float3 rgb = float3(0.55, 0.86, 1.0) * intensity;
    return float4(rgb * alpha, alpha);
}

struct StreamVertexOut {
    float4 position [[position]];
    float2 uv;
    float opacity;
};

static float2 holographicStreamPoint(float a, float stream, constant RenderUniforms &uniforms) {
    float time = uniforms.viewportTime.z;
    float angularPhase = uniforms.visual3.x;
    float streamPhase = uniforms.visual3.y;
    float breathingMultiplier = uniforms.visual3.z;
    float radius = 1.0 + breathingMultiplier * (3.0 / 85.0) * sin(time * 2.0);
    float r = radius
        + (7.0 / 85.0) * sin(3.0 * a + angularPhase + stream)
        + (5.0 / 85.0) * cos(7.0 * a - time + stream);
    float x = r * cos(a);
    float y = r * sin(a) * (0.35 + stream * 0.14);
    float tilt = stream * 0.75 + streamPhase;
    float2 rotated = float2(
        x * cos(tilt) - y * sin(tilt),
        x * sin(tilt) + y * cos(tilt)
    );
    // Match HTML canvas orientation: +Y is down on screen.
    return float2(rotated.x, -rotated.y);
}

vertex StreamVertexOut streamVertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant RenderUniforms &uniforms [[buffer(1)]]
) {
    const float2 corners[6] = {
        float2(0.0, -1.0),
        float2(1.0, -1.0),
        float2(0.0,  1.0),
        float2(0.0,  1.0),
        float2(1.0, -1.0),
        float2(1.0,  1.0)
    };

    uint stream = instanceID / 180;
    uint segment = instanceID % 180;
    float a0 = float(segment) / 180.0 * 6.28318530718;
    float a1 = float(segment + 1) / 180.0 * 6.28318530718;
    float2 p0 = holographicStreamPoint(a0, float(stream), uniforms);
    float2 p1 = holographicStreamPoint(a1, float(stream), uniforms);
    float2 corner = corners[vertexID];
    float2 point = mix(p0, p1, corner.x);
    float2 tangent = p1 - p0;
    float tangentLength = max(length(tangent), 0.0001);
    float2 normal = float2(-tangent.y, tangent.x) / tangentLength;
    float halfWidth = 0.70 / 85.0;
    float3 world = float3(point + normal * corner.y * halfWidth, 0.0);

    StreamVertexOut out;
    out.position = uniforms.viewProjection * float4(world, 1.0);
    out.uv = corner;
    out.opacity = uniforms.visual4.y * uniforms.visual1.w * uniforms.visual4.w;
    return out;
}

fragment float4 streamFragment(StreamVertexOut in [[stage_in]]) {
    float edge = 1.0 - abs(in.uv.y);
    float falloff = smoothstep(0.0, 0.55, edge);
    float alpha = falloff * in.opacity;
    float3 rgb = float3(0.50, 0.875, 1.0);
    return float4(rgb * alpha, alpha);
}

struct BlitVertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex BlitVertexOut fullscreenVertex(uint vertexID [[vertex_id]]) {
    const float2 positions[3] = {
        float2(-1.0, -1.0),
        float2( 3.0, -1.0),
        float2(-1.0,  3.0)
    };
    BlitVertexOut out;
    out.position = float4(positions[vertexID], 0.0, 1.0);
    out.uv = positions[vertexID] * 0.5 + 0.5;
    out.uv.y = 1.0 - out.uv.y;
    return out;
}

fragment float4 brightPassFragment(
    BlitVertexOut in [[stage_in]],
    texture2d<float> scene [[texture(0)]]
) {
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    float4 color = scene.sample(s, in.uv);
    float luminance = dot(color.rgb, float3(0.30, 0.52, 0.18));
    float threshold = 0.05;
    float knee = smoothstep(threshold, threshold + 0.20, luminance);
    return color * knee;
}

fragment float4 blurFragment(
    BlitVertexOut in [[stage_in]],
    texture2d<float> source [[texture(0)]],
    constant BloomUniforms &uniforms [[buffer(0)]]
) {
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    float2 texel = uniforms.texelSize.xy;
    float4 sum = source.sample(s, in.uv) * 0.227027;
    sum += source.sample(s, in.uv + texel * 1.384615) * 0.316216;
    sum += source.sample(s, in.uv - texel * 1.384615) * 0.316216;
    sum += source.sample(s, in.uv + texel * 3.230769) * 0.070270;
    sum += source.sample(s, in.uv - texel * 3.230769) * 0.070270;
    return sum;
}

fragment float4 compositeFragment(
    BlitVertexOut in [[stage_in]],
    texture2d<float> scene [[texture(0)]],
    texture2d<float> bloom [[texture(1)]],
    constant BloomUniforms &uniforms [[buffer(0)]]
) {
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    float4 base = scene.sample(s, in.uv);
    float4 glow = bloom.sample(s, in.uv);
    float glowIntensity = uniforms.texelSize.z;
    float3 rgb = base.rgb + glow.rgb * glowIntensity;
    float alpha = saturate(base.a + glow.a * glowIntensity * 0.55);
    return float4(rgb, alpha);
}
