#ifndef SharedTypes_h
#define SharedTypes_h

#ifdef __METAL_VERSION__
#define FA_FLOAT4 float4
#define FA_FLOAT4X4 float4x4
#define FA_UINT uint
#else
#include <simd/simd.h>
#include <stdint.h>
#define FA_FLOAT4 simd_float4
#define FA_FLOAT4X4 simd_float4x4
#define FA_UINT uint32_t
#endif

enum {
    ParticlePopulationInner = 0,
    ParticlePopulationMain = 1,
    ParticlePopulationOuter = 2,
    ParticlePopulationFilament = 3,
    ParticlePopulationAccent = 4,
    ParticlePopulationHaze = 5
};

enum {
    FaceReserveNone = 0,
    FaceReserveTooth = 1,
    FaceReserveLid = 2
};

/// Packed as float4 groups so Swift and Metal share the same stride.
typedef struct {
    FA_FLOAT4 positionSize;         // xyz = position, w = size multiplier
    FA_FLOAT4 velocityBrightness;   // xyz = velocity, w = brightness
    FA_FLOAT4 restSeed;             // xyz = rest position, w = seed
    FA_FLOAT4 color;
    FA_FLOAT4 orbit;                // radius, speed, phase, inclination
    FA_FLOAT4 meta;                 // population, id, angular bias, spare
} Particle;

typedef struct {
    FA_FLOAT4 target;               // nx, ny, nz, luma
    FA_FLOAT4 weights0;             // mouth, arch, lipFall, lipY
    FA_FLOAT4 weights1;             // lipDistance, lowerMix, jawRegion, smileRegion
    FA_FLOAT4 weights2;             // eyeMask, lidSeam, insideEye, cheek
    FA_FLOAT4 weights3;             // cheekPull, reserveKind, reservePhase, reserveSide
} FaceAttributes;

typedef struct {
    FA_FLOAT4X4 viewProjection;
    FA_FLOAT4 viewportTime;         // width, height, time, deltaTime
    FA_FLOAT4 visual0;              // particleSize, coreIntensity, glowIntensity, orbRadius
    FA_FLOAT4 visual1;              // rotationSpeed, turbulence, outerDensity, overallOpacity
    FA_FLOAT4 visual2;              // hazeIntensity, filamentIntensity, filamentWidth, orbRadiusPoints
    FA_FLOAT4 visual3;              // angularPhase, streamPhase, breathingMultiplier, preset
    FA_FLOAT4 visual4;              // rotationMultiplier, streamOpacity, unused, unused
    FA_FLOAT4 flags;                // paused, particleCount, breathAmount, drawableScale
} RenderUniforms;

typedef struct {
    FA_FLOAT4 morph;                // amount, smooth, yaw, lightContrast
    FA_FLOAT4 pose;                 // jaw, open, spread, round
    FA_FLOAT4 expression;           // blink, smile, streamFade, atmosphereFade
} FaceUniforms;

typedef struct {
    FA_FLOAT4 texelSize;            // xy = 1/width, 1/height, z = glowIntensity, w = unused
} BloomUniforms;

#endif /* SharedTypes_h */
