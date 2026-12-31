import Foundation

enum KokoroVoice: String, CaseIterable, Identifiable, Sendable {
    case bella = "af_bella"
    case heart = "af_heart"
    case nicole = "af_nicole"
    case nova = "af_nova"
    case emma = "bf_emma"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .bella: "Bella"
        case .heart: "Heart"
        case .nicole: "Nicole"
        case .nova: "Nova"
        case .emma: "Emma (British)"
        }
    }
}

struct KokoroSpeechPack: Decodable, Sendable {
    let schemaVersion: Int
    let provider: String
    let voice: String
    let text: String
    let duration: Double
    let segments: [SpeechSegment]
    // JSONDecoder decodes a base64 string into Data.
    let audioBase64: Data

    func validate(voice: KokoroVoice, text: String) throws {
        guard schemaVersion == 1, provider == "Kokoro-82M",
              self.voice == voice.rawValue, self.text == text,
              duration.isFinite, duration > 0, !segments.isEmpty,
              audioBase64.count >= 44 else {
            throw KokoroSpeechError.invalidResponse
        }
        var previousEnd: Float = 0
        for segment in segments {
            guard segment.start.isFinite, segment.end.isFinite,
                  abs(segment.start - previousEnd) <= 0.002,
                  segment.end > segment.start, !segment.phone.isEmpty else {
                throw KokoroSpeechError.invalidResponse
            }
            previousEnd = segment.end
        }
        guard abs(Double(previousEnd) - duration) <= 0.002 else {
            throw KokoroSpeechError.invalidResponse
        }
    }
}

enum KokoroSpeechError: LocalizedError {
    case missingInstallation
    case workerExited
    case invalidResponse
    case generation(String)
    case audioPlayback

    var errorDescription: String? {
        switch self {
        case .missingInstallation:
            "Kokoro installation not found. Run the setup in docs/visual-references/face-animation/README.md."
        case .workerExited:
            "Kokoro worker stopped unexpectedly. See the Xcode console, then try again."
        case .invalidResponse:
            "Kokoro returned invalid audio or timing data."
        case .generation(let message):
            "Kokoro: \(message)"
        case .audioPlayback:
            "Unable to play the generated Kokoro audio."
        }
    }
}

/// One long-lived local Python worker with a private stdio channel.
/// The serial background queue exclusively owns the process, handles, and
/// receive buffer. Nothing on the rendering/main thread blocks on inference.
final class KokoroSpeechEngine: @unchecked Sendable {
    private struct Request: Encodable {
        let id: String
        let voice: String
        let text: String
        let speed: Double
    }

    private struct Response: Decodable {
        let id: String?
        let pack: KokoroSpeechPack?
        let error: String?
    }

    private let queue = DispatchQueue(label: "FloatingAssistant.KokoroSpeechEngine", qos: .userInitiated)
    private var worker: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var receiveBuffer = Data()
    private let maximumResponseBytes = 16 * 1024 * 1024

    func synthesize(text: String, voice: KokoroVoice) async throws -> KokoroSpeechPack {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                do {
                    continuation.resume(returning: try request(text: text, voice: voice))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func shutdown() {
        queue.async { [self] in closeWorker() }
    }

    private func request(text: String, voice: KokoroVoice) throws -> KokoroSpeechPack {
        try startWorkerIfNeeded()
        guard let input else { throw KokoroSpeechError.workerExited }
        let requestID = UUID().uuidString
        var encoded = try JSONEncoder().encode(
            Request(id: requestID, voice: voice.rawValue, text: text, speed: 0.95)
        )
        encoded.append(0x0A)
        let response: Response
        do {
            try input.write(contentsOf: encoded)
            response = try JSONDecoder().decode(Response.self, from: readLine())
            guard response.id == requestID else { throw KokoroSpeechError.invalidResponse }
        } catch {
            closeWorker()
            throw error
        }
        if let message = response.error { throw KokoroSpeechError.generation(message) }
        guard let pack = response.pack else { throw KokoroSpeechError.invalidResponse }
        try pack.validate(voice: voice, text: text)
        return pack
    }

    private func startWorkerIfNeeded() throws {
        if worker?.isRunning == true { return }
        closeWorker()
        let directory = try installationDirectory()
        let subprocess = Process()
        let requestPipe = Pipe()
        let responsePipe = Pipe()
        subprocess.executableURL = directory.appendingPathComponent(".venv-kokoro/bin/python")
        subprocess.arguments = ["-u", directory.appendingPathComponent("generate-kokoro.py").path, "--serve"]
        subprocess.currentDirectoryURL = directory
        subprocess.standardInput = requestPipe
        subprocess.standardOutput = responsePipe
        // Diagnostics must never share the JSON protocol or fill an unread pipe.
        subprocess.standardError = FileHandle.standardError
        try subprocess.run()
        worker = subprocess
        input = requestPipe.fileHandleForWriting
        output = responsePipe.fileHandleForReading
    }

    private func installationDirectory() throws -> URL {
        let relative = "docs/visual-references/face-animation"
        // Xcode development builds can find the checkout even if the app itself
        // lives in DerivedData. An override supports other checkout locations.
        let sourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        var candidates = [
            sourceRoot.appendingPathComponent(relative),
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Documents/ai")
                .appendingPathComponent(relative)
        ]
        if let override = ProcessInfo.processInfo.environment["FLOATING_ASSISTANT_KOKORO_DIR"] {
            candidates.insert(URL(fileURLWithPath: override, isDirectory: true), at: 0)
        }
        for directory in candidates {
            if FileManager.default.isExecutableFile(atPath: directory.appendingPathComponent(".venv-kokoro/bin/python").path),
               FileManager.default.fileExists(atPath: directory.appendingPathComponent("generate-kokoro.py").path) {
                return directory
            }
        }
        throw KokoroSpeechError.missingInstallation
    }

    private func readLine() throws -> Data {
        guard let output else { throw KokoroSpeechError.workerExited }
        while true {
            if let newline = receiveBuffer.firstIndex(of: 0x0A) {
                guard newline - receiveBuffer.startIndex <= maximumResponseBytes else {
                    throw KokoroSpeechError.invalidResponse
                }
                let line = Data(receiveBuffer[..<newline])
                receiveBuffer.removeSubrange(...newline)
                return line
            }
            guard receiveBuffer.count <= maximumResponseBytes else {
                throw KokoroSpeechError.invalidResponse
            }
            let chunk = output.availableData
            guard !chunk.isEmpty else { throw KokoroSpeechError.workerExited }
            receiveBuffer.append(chunk)
        }
    }

    private func closeWorker() {
        try? input?.close()
        try? output?.close()
        if worker?.isRunning == true {
            worker?.terminate()
        }
        input = nil
        output = nil
        worker = nil
        receiveBuffer.removeAll()
    }
}
