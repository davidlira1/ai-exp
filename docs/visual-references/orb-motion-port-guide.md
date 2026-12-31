# Holographic motion reference (native port guide)

Open [orb-motion-reference.html](orb-motion-reference.html) locally in Safari or Chrome, without a server: from the repository root, run:

    open docs/visual-references/orb-motion-reference.html

This runnable reference recovers the animation that inspired the project. It intentionally differs from the earlier, denser concept art. For the **holographic preset**, prioritize the motion and shape of this demo over the static concept image. The current native plasma preset can remain available. Do not embed the HTML in the macOS app: port its mathematical rules into the existing Metal pipeline.

## What to match

- A recognizable sphere of roughly 650 separate, relatively large, soft points with room to breathe.
- Clearly visible continuous angular circulation, with a gentle, coordinated radial expansion and contraction.
- Five distinct but subtle, rotating/deforming energy streams provide orientation cues. A uniformly distributed rotating point cloud alone can appear static.
- Darker, dimmer rear points and brighter near points; distinguishable cyan, blue, and white particles.
- Restrained centered atmospheric glow (not a filled circle); no chaotic dense particle clusters or dominant bright core.
- No opaque backdrop; the preview's dark, light, and checkerboard backgrounds are explicit HTML layers behind the transparent canvas.

## Exact idle parameters

The demo uses a virtual 600 x 360 canvas, a center of (300, 170), a nominal radius of 85, and 650 deterministic particles. Normalize distances by 85 for the native renderer; scale to the actual orb diameter and Retina pixel density. Do not blindly copy pixel sizes to device pixels.

For every particle, sample initial azimuth a0 uniformly from [0, 2*pi), vertical coordinate z uniformly from [-1,1], and stable random values s and c from [0,1]. Keep these stable per particle, even when the user changes state.

    phase += deltaTimeSeconds * 0.4 * rotationMultiplier
    a = a0 + phase * (0.4 + 0.4*s)
    q = sqrt(1 - z*z)
    x = cos(a) * q
    y = z
    depth = sin(a) * q
    R = 85 + breathingMultiplier * 3*sin(timeSeconds * 2)
    r = R + 5*sin(5*a + 3*timeSeconds + 7*z)
    projectedXY = center + (x, y) * r
    particleRadius = 0.6 + 1.7*s
    particleAlpha = 0.18 + 0.36*(depth + 1)
    particleHue = 195 + 35*c
    particleLightness = 55 + 40*c  // percent

The initial idle angular velocities are 0.16–0.32 radians per second, or about 9–18 degrees per second. The default breathing period is pi seconds (approximately 3.14 s), with a ±3 px amplitude in the virtual canvas. Increase the rotation multiplier if the motion is too subtle at desktop size.

The preview uses an orthographic projection of a true 3D spherical distribution, with depth-dependent opacity. To match the original, begin with orthographic projection or only a mild perspective effect. Keep native GPU particles' current 3D positions and stable identities compatible with the shape/morph architecture.

### Streams

For each j from 0 to 4, sample a from 0 to 2*pi in 180 increments:

    r = R + 7*sin(3*a + phase + j) + 5*cos(7*a - timeSeconds + j)
    x = r*cos(a)
    y = r*sin(a)*(0.35 + 0.14*j)
    streamPhase += deltaTimeSeconds * 0.12 * rotationMultiplier  // once per frame
    tilt = 0.75*j + streamPhase
    point = center + rotate2D((x,y), tilt)

Connect the sampled points into a thin continuous stroke (reference width 1 px, blue-white alpha 0.30). This is a simple projected orbit approximation, not a physical simulation. For native Metal, a ribbon with soft edge falloff or densely sampled low-opacity sprites can reproduce this appearance. Keep the curves legible rather than adding many more bright filaments.

### Native implementation and verification

1. Keep the existing AppKit window, Metal renderer, debug controls, and stable particle/shape abstraction.
2. Add a separate holographic render preset, using the distinct, sparse spherical population above as the starting point. Preserve the more turbulent visual as a plasma preset.
3. Use the coherent angular phase for the entire rotation, with per-particle speed variation; do not replace the coherent rotation with independent noise. Use shared radial breathing and small amplitude deformation.
4. Match the default idle demo at approximately the real desktop size before trying to improve it. Expose rotation and breathing multipliers, point size, particle density, and stream opacity. Native point sizes must be scaled with rendering resolution.
5. Test the transparent compositing on actual light and dark desktop backgrounds. The preview uses additive Canvas blending; the native final composition must preserve transparent edges with correct premultiplied-alpha handling. Do not render black or dark pixels merely to imitate the preview background.
6. Observe at least 10 seconds of continuous animation, then capture a short screen recording if possible. A static screenshot cannot verify rotation or breathing.
7. Preserve future morphing support. The face is not part of this visual reference.

The HTML includes the original-inspired Idle, Listening, Thinking and Speaking animation profiles, plus live tuning, pause/resume, reset and background controls. The visual states are simulated; there are no AI or audio dependencies.
