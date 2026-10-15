import Foundation
import AVFoundation
import Speech
import MMICore

@MainActor final class DeviceTranscriber {
    private var activeTask: SFSpeechRecognitionTask?
    func transcribe(_ url: URL, locale: String = "en-CA") async throws -> String {
        let authorization = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard authorization == .authorized else { throw StudioError.message("Allow speech recognition in device Settings to create an on-device transcript.") }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)), recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            throw StudioError.message("On-device English (Canada) recognition is unavailable on this device. No audio was sent to Apple or a paid transcription API. Use manual review or try another supported device.")
        }
        // Short chunks keep older on-device Speech runtimes within their task duration.
        // Video/audio are decoded to PCM locally. All temporary chunks are deleted.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("mmi-speech-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder); activeTask = nil }
        let audio = folder.appendingPathComponent("audio.m4a")
        guard let exporter = AVAssetExportSession(asset: AVURLAsset(url: url), presetName: AVAssetExportPresetAppleM4A) else {
            throw StudioError.message("This recording's format cannot be decoded by this device. No audio was uploaded for transcription.")
        }
        exporter.outputURL = audio; exporter.outputFileType = .m4a
        await withCheckedContinuation { continuation in exporter.exportAsynchronously { continuation.resume() } }
        guard exporter.status == .completed else { throw StudioError.message("This recording could not be decoded on this device. Listen to the original and use manual review.") }
        let source = try AVAudioFile(forReading: audio)
        let chunkFrames = AVAudioFrameCount(source.processingFormat.sampleRate * 45)
        var sections = [String]()
        while source.framePosition < source.length {
            try Task.checkCancellation()
            let frames = AVAudioFrameCount(min(Int64(chunkFrames), source.length - source.framePosition))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: frames) else { throw StudioError.message("The recording could not be decoded on this device.") }
            try source.read(into: buffer, frameCount: frames)
            let chunk = folder.appendingPathComponent("part-\(sections.count).caf")
            do { let out = try AVAudioFile(forWriting: chunk, settings: source.processingFormat.settings); try out.write(from: buffer) }
            let text = try await recognize(chunk, recognizer: recognizer)
            sections.append(text)
        }
        let text = sections.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw StudioError.message("No speech could be transcribed. Listen to your recording and use manual review.") }
        return text
    }
    private func recognize(_ url: URL, recognizer: SFSpeechRecognizer) async throws -> String {
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true; request.shouldReportPartialResults = false; request.addsPunctuation = true
        return try await withCheckedThrowingContinuation { continuation in
            var settled = false
            let timeout = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 90_000_000_000)
                guard !Task.isCancelled, !settled else { return }
                settled = true; self?.activeTask?.cancel()
                continuation.resume(throwing: StudioError.message("On-device transcription timed out. Your recording is still saved."))
            }
            activeTask = recognizer.recognitionTask(with: request) { result, error in
                Task { @MainActor in
                    guard !settled else { return }
                    if let result, result.isFinal { settled = true; timeout.cancel(); continuation.resume(returning: result.bestTranscription.formattedString) }
                    else if error != nil { settled = true; timeout.cancel(); continuation.resume(throwing: StudioError.message("On-device recognition could not finish. Check language support and review the original recording.")) }
                }
            }
        }
    }
}
