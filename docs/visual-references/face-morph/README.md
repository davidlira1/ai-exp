# Orb-to-face holographic morph

Open the standalone demo locally from the repository root:

```sh
open docs/visual-references/face-morph/orb-face-morph.html
```

Click **Form face** or **Form orb**, or scrub the transition slider. The controls also support pausing, a modest manual head angle, and light/dark/checkerboard background previews. The previous approved holographic orb style is preserved at the orb endpoint.

## Rendered endpoints

| Orb | Face |
| --- | --- |
| ![Rendered orb endpoint](preview-orb.png) | ![Rendered avatar endpoint](preview-face.png) |

## How the prototype works

- `face-source.png`: original generated fictional female avatar portrait, kept as the sampling source.
- `face-targets.js`: 10,067 stable target points, each `[x, y, depth, luminance]`. Coordinates are normalized by half the source image height. The points are sampled on a deterministic jittered grid within the source silhouette.
- `orb-face-morph.html`: dependency-free real-time transparent Canvas renderer. It draws particles only; it never draws the portrait as a bitmap.
- `generate-face-targets.cjs`: optional reproducible point generator. Install `@napi-rs/canvas` in a temporary Node workspace or use your existing installation, then run the script to regenerate the same target array.

The renderer holds one fixed pool of 10,067 particles. The 650 primary particles are visible in the approved orb; the other 9,417 are dormant detail particles, progressively activated during the morph. This preserves a sparse, readable idle orb while providing enough detail for the face. Every particle has a stable identity and face target assigned at initialization. The target points are shuffled with a seeded PRNG to distribute primary points across the face.

A critically damped spring controls scalar morph progress (stiffness 12.25, damping 7), with small substeps. It preserves velocity across reversals. Each point interpolates from its animated spherical position to its facial target using smoothstep and a transient curved displacement that vanishes at the endpoints. The five curved energy streams fade out as the facial structure stabilizes. Face points maintain subtle brightness shimmer and gentle head yaw.

The portrait is sampled into a **frontal relief**, using analytic curved facial depth with nose, lip, cheek, and eye-socket adjustments. This creates actual 3D positions suitable for slight yaw and projection. It is not a watertight 3D head, not a scan, and not a rigged or animatable facial mesh. A side or back view is unsupported. Eye luminance and small iris highlights are appearance attributes, not eyeball geometry. The face will need a genuine rigged/mesh-based target for blinking, realistic lip sync, and wider rotations.

## Guidance for Cursor / native Metal port

1. Preserve the current holographic and plasma visual presets and existing AppKit window system. Add a face **shape**, not a separate bitmap renderer or an AI feature.
2. Convert the normalized target array to a Metal-compatible buffer with stable particle IDs. Keep the same point identities across the orb, transition, and face formations. For parity, preserve 650 primary particles and reserve the remainder as detail particles whose alpha grows with morph progress. Do not suddenly create/delete thousands of particles halfway through the animation.
3. Port the scalar spring, interpolated shape targets, transient curved displacement, and soft opacity changes. Use per-frame elapsed seconds, bounded delta time, and GPU-side interpolation. Start by matching this reference, then improve mapping if necessary.
4. Match the approved orb exactly at the idle endpoint. Use the earlier `orb-motion-reference.html` as the primary reference for orb motion. The 650 points in the morph prototype use the same seeded initialization and spherical motion, rescaled in a larger canvas that can accommodate the face.
5. In the face endpoint, use the point luminance to control particle size, lightness, and alpha. A soft head yaw of about ±4 degrees is sufficient. For manual testing, limit yaw to ±20 degrees; wider rotations expose the limitations of the relief.
6. Render the face at a larger apparent size than the idle orb and provision enough transparent window space without clipping. Test both light and dark wallpapers. The preview's light background option also selects a deeper blue contrast palette designed for bright backgrounds; expose this as a user-selectable native preset rather than requiring screen capture permissions.
7. Keep shape selection independent of listening/thinking/speaking animation state. The later full 3D mesh should replace the shape target data, not the rest of the renderer.
8. Do not implement speech, lip synchronization, or Claude integration in this milestone. Verify the reversible face morph and runtime performance first.

The prototype is an experimental reference, not production facial animation. It was exercised with a real raster canvas and mock DOM callbacks; a live browser and native Metal performance still need testing on the target Mac.
