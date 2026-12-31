# Holographic avatar — facial animation and timed speech

Run from the repository root on your Mac:

```sh
open docs/visual-references/face-animation/face-animation.html
```

The demo starts on the original holographic face so you can immediately inspect the expressions. Click **Speak sample** to hear a short local synthetic voice saying, “Hello. I am here. How can I help you today?” Its 30 phoneme timestamps come from the same synthesized utterance, not a guessed amplitude envelope. Select **Silent preview** to run the same timing without sound. You can manually choose a viseme, adjust articulation intensity and smile, trigger a blink, turn automatic blinking off, pause, rotate the head, and form either shape. Speaking and morphing are deliberately independent.

## Refined natural speech preset

The first prototype had exaggerated vertical separation and artificial rows of teeth that read as a rigid hinge. The refined default keeps the same face and particle identities, but reduces jaw displacement, uses a continuous upper/lower lip warp and soft aperture mask, moves the cheeks gently, and disables the 90 placeholder tooth particles. Mouth shapes transition more slowly and diphthongs articulate within the original aligned phoneme window. Use the **Articulation** slider (85% default) to tune how strongly the mouth moves; this is not an audio-volume scale.

These changes deliberately favor restrained humanlike expression over exaggerated mouth motion. Keep the true tooth geometry dormant until a proper facial rig is available.

## Preview

| A / AH | O | Blink |
| --- | --- | --- |
| ![Open A mouth](preview-aa.png) | ![Rounded O mouth](preview-oh.png) | ![Closed lid blink](preview-blink.png) |

These are raster captures of the prototype, not concept art. Watch the animation to evaluate the transitions.

## Files

- `face-animation.html`: standalone Canvas integration. It reuses the original point-cloud targets in `../face-morph/face-targets.js` and the approved orb-style motion. No dependencies, model APIs, microphone, or server are needed at runtime.
- `face-rig.js`: renderer-independent numerical deformation reference: viseme weights, phoneme mapping, coarticulation, mouth/jaw, cheeks, blink, and stable reserve geometry.
- `speech-sample.js`: sample transcript and aligned ARPABET phoneme start/end times in seconds.
- `voice-sample.wav`: matching 3.28-second mono audio generated from the locally installed Flite SLT synthetic voice. This is a provisional development voice, not a proposed final assistant voice.
- `generate-speech-sample.py`: optional Linux-only generator using the installed Flite shared libraries; it extracts segment timings and audio from a single utterance. No regeneration is necessary to run the demo.
- `verify-rig.cjs`: dependency-free Node numerical tests for the pose mapping, coarticulation, mouth geometry, blink envelope, reserve activation, and WAV/timing agreement.

## Architecture and native Metal port

1. **Keep the modes independent.** Shape morph progress (orb ↔ face), speech state, facial-expression weights, and head yaw are separate inputs. The morph may be reversed or interrupted while the mouth continues to follow speech. Keep the old renderer and its presets.
2. **Fixed particle identities.** Reuse the 10,067 base identities from the previous morph. The 650 orb points retain their distribution and phase. Allocate 354 additional dormant detail identities (90 placeholder tooth points and 264 closed-lid points), for 10,421 total. The artificial tooth points stay invisible in all poses until real mouth geometry is available. Activate only the closed-lid points when blinking. Do not recreate buffers per phoneme or blink.
3. **Precompute region weights.** `FACE_RIG.weights` computes each point's mouth, lip arch, jaw, cheek, eye-opening, and eyelid weights once in neutral normalized coordinates. Store those weights alongside the base point attributes in GPU-compatible buffers. The reference `vertex` computes a deformed XYZ result and a soft interior aperture visibility mask from continuous pose parameters, preserving its identity. Use a small smooth jaw drop and retraction, a continuous lip warp, cheek pull, and flattened aperture corners rather than splitting the head in two across a seam. `reserveVertex` handles the dormant mouth and lid details. Update deformation before projection and before interpolation into the orb, not by painting a mouth on the final screen.
4. **Separate pose and timing.** `VISEMES` holds jaw, mouth-aperture, spread, rounding and teeth weights for the neutral, open, rounded, spread and closed-mouth positions. `PHONES` maps the sample's ARPABET phonemes to these poses. `sample` blends adjacent poses over bounded 75 ms edge windows to simulate coarticulation, plus within-phoneme motion for diphthongs AY, AW, OW, EY and OY. The separate advance controller smooths jaw, opening, rounding and spreading at their own rates; closures remain faster. The default articulation multiplier is .85. For a real TTS provider, replace the development WAV and timeline with the provider's speech plus aligned phoneme/viseme timestamps. Drive the pose using the audio player's actual playback clock (minus any measured output latency), not frame count, not wall time from starting the API request, and not guessed word durations.
5. **Blink and expression.** The blink envelope closes over 75 ms, holds for 30 ms, and opens over 150 ms. A deterministic 2.1–5.9-second interval varies automatic blinks. Apply blink weights to eyelid movement and eye visibility, and let smile lift the corners and cheeks. Keep expression changes independent of speech.
6. **Visual fidelity and validation.** Use the existing transparent Metal composition and dark/light contrast presets. At full face scale check A, O, E, M/B/P, eyelid closure, and the mouth returning to neutral. Verify audio pause/resume, silence at sentence boundaries, shape reversal during speech, and desktop-size performance. The face requires more visible window area than the idle orb.

## Limitations

The reference remains a shallow portrait-derived facial relief, not a 360-degree anatomically rigged mesh. Mouth and eyelid deformation is procedural and intentionally stylized; jaw geometry, true lips, teeth, tongue, eyeballs and skin are approximations. The timing is aligned to synthesized phones, but exact human articulation and the visually rendered pose still need refinement. A production avatar should sample fixed locations on a properly rigged head mesh and animate them using blend-shape weights; the timing/controller interface can remain the same.

No live AI, microphone, wake word, or cloud TTS integration is added in this milestone. The numeric checks and a raster-canvas smoke test exercised audio-clock-driven pose selection, silence/stop, manual visemes, smile, blink, pause/resume, transparent corners and shape independence. Browser audio playback and real Metal runtime performance still need to be checked on the target Mac.
