import SwiftUI

struct DebugControlView: View {
    @ObservedObject var viewModel: DebugViewModel
    @ObservedObject var configuration: RenderConfiguration
    @ObservedObject var session: VisualizationSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Development Controls")
                    .font(.title2.weight(.semibold))

                HStack {
                    metric("FPS", String(format: "%.1f", viewModel.fps))
                    metric("Particles", "\(viewModel.particleCountDisplay)")
                    metric("Preset", configuration.preset.title)
                }

                HStack {
                    metric("Shape", viewModel.shapeStatus)
                    metric("Speech", viewModel.speechStatus)
                    metric("State", session.assistant.activity.title)
                }

                HStack {
                    Button("Form Orb") { session.formOrb() }
                    Button("Form Face") { session.formFace() }
                }
                GroupBox("Speech Test · Kokoro") {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Voice", selection: $session.speechVoice) {
                            ForEach(KokoroVoice.allCases) { voice in
                                Text(voice.title).tag(voice)
                            }
                        }
                        TextField("Enter text for the assistant to say", text: $session.speechText, axis: .vertical)
                            .lineLimit(2...5)
                            .textFieldStyle(.roundedBorder)
                        HStack {
                            Button("Speak") { session.speakText() }
                                .buttonStyle(.borderedProminent)
                                .disabled(session.isGeneratingSpeech ||
                                          session.speechText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                          session.speechText.count > 1000)
                            Button("Stop") { session.stopSpeech() }
                            if session.isGeneratingSpeech {
                                ProgressView().controlSize(.small)
                            }
                            Spacer()
                            Text("\(session.speechText.count)/1000")
                                .font(.caption)
                                .foregroundStyle(session.speechText.count > 1000 ? Color.red : Color.secondary)
                        }
                        if let message = session.speechMessage {
                            Text(message)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                HStack {
                    Button("Silent Preview") { session.speakSilentPreview() }
                    Button("Blink") { session.expression.triggerBlink() }
                }

                slider("Shape Transition", value: shapeBinding, range: 0...1, format: "%.2f")
                slider("Head Angle", value: $session.headYawDegrees, range: -20...20, format: "%.0f")
                slider("Articulation", value: $configuration.articulation, range: 0.45...1.15, format: "%.2f")
                slider("Smile", value: $configuration.smile, range: 0...1, format: "%.2f")
                Toggle("Auto Blink", isOn: $configuration.autoBlink)
                Toggle("Light Background Contrast", isOn: $configuration.lightContrast)

                Picker("Preset", selection: presetBinding) {
                    ForEach(VisualizationPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .pickerStyle(.segmented)

                if configuration.preset == .plasma {
                    slider(
                        "Particle Count",
                        value: particleCountBinding,
                        range: Float(configuration.particleCountRange.lowerBound)...Float(configuration.particleCountRange.upperBound),
                        format: "%.0f"
                    )
                }
                slider("Particle Size", value: $configuration.particleSize, range: 0.4...6.0, format: "%.2f")
                slider("Orb Radius", value: $configuration.orbRadius, range: 50...110, format: "%.0f")
                slider("Overall Opacity", value: $configuration.overallOpacity, range: 0.15...1.0, format: "%.2f")
                slider("Glow Intensity", value: $configuration.glowIntensity, range: 0.0...1.4, format: "%.2f")

                if configuration.preset == .holographic {
                    slider("Rotation Multiplier", value: $configuration.rotationMultiplier, range: 0.0...4.0, format: "%.1f")
                    slider("Breathing Multiplier", value: $configuration.breathingMultiplier, range: 0.0...3.0, format: "%.1f")
                    slider("Stream Opacity", value: $configuration.streamOpacity, range: 0.0...0.6, format: "%.2f")
                    slider("Atmosphere", value: $configuration.coreIntensity, range: 0.0...1.6, format: "%.2f")
                } else {
                    slider("Core Intensity", value: $configuration.coreIntensity, range: 0.0...1.6, format: "%.2f")
                    slider("Haze Intensity", value: $configuration.hazeIntensity, range: 0.0...1.6, format: "%.2f")
                    slider("Filament Intensity", value: $configuration.filamentIntensity, range: 0.0...1.6, format: "%.2f")
                    slider("Filament Width", value: $configuration.filamentWidth, range: 0.02...0.20, format: "%.3f")
                    slider("Rotation Speed", value: $configuration.rotationSpeed, range: 0.0...0.8, format: "%.2f")
                    slider("Turbulence", value: $configuration.turbulence, range: 0.0...0.8, format: "%.2f")
                    slider("Outer Particle Density", value: $configuration.outerParticleDensity, range: 0.0...1.0, format: "%.2f")
                }

                Toggle("Pause Animation", isOn: $configuration.isPaused)
                    .toggleStyle(.switch)
            }
            .padding(20)
        }
        .frame(minWidth: 420, minHeight: 820)
        .onAppear { viewModel.start() }
        .onDisappear { viewModel.stop() }
    }

    private var presetBinding: Binding<VisualizationPreset> {
        Binding(
            get: { configuration.preset },
            set: { configuration.applyPreset($0) }
        )
    }

    private var shapeBinding: Binding<Float> {
        Binding(
            get: { session.shape.amount },
            set: { session.shape.scrub(to: $0) }
        )
    }

    private var particleCountBinding: Binding<Float> {
        Binding(
            get: { Float(configuration.particleCount) },
            set: { configuration.particleCount = Int($0.rounded()) }
        )
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func slider(
        _ title: String,
        value: Binding<Float>,
        range: ClosedRange<Float>,
        format: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: value, in: range)
        }
    }
}
