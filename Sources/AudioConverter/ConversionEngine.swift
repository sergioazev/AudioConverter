import Foundation
import AVFoundation

// MARK: - Conversion Output

struct ConversionOutput: Sendable {
    let url: URL
    let qc: QCResult?
}

// MARK: - Conversion Engine

actor ConversionEngine {

    // MARK: - Public API

    func convert(
        item: AudioFileItem,
        format: OutputFormat,
        bitrate: Bitrate,
        sampleRate: SampleRate,
        outputDir: URL,
        loudness: LoudnessTarget?,
        presetName: String,
        verify: Bool
    ) async throws -> ConversionOutput {
        // Normalização de loudness sempre via ffmpeg (loudnorm / BS.1770).
        if let target = loudness {
            guard findFFmpeg() != nil else { throw ConversionError.ffmpegNotFound }
            return try await normalizeAndConvert(
                item: item, format: format, bitrate: bitrate, sampleRate: sampleRate,
                outputDir: outputDir, target: target, presetName: presetName, verify: verify
            )
        }

        // Caminhos sem normalização.
        if format.requiresFFmpeg {
            let url = try await convertWithFFmpeg(item: item, format: format, bitrate: bitrate, sampleRate: sampleRate, outputDir: outputDir)
            return ConversionOutput(url: url, qc: nil)
        } else {
            let url = try await convertWithAVFoundation(item: item, format: format, bitrate: bitrate, sampleRate: sampleRate, outputDir: outputDir)
            return ConversionOutput(url: url, qc: nil)
        }
    }

    // MARK: - Loudness normalization pipeline (two-pass + QC verify)

    private func normalizeAndConvert(
        item: AudioFileItem,
        format: OutputFormat,
        bitrate: Bitrate,
        sampleRate: SampleRate,
        outputDir: URL,
        target: LoudnessTarget,
        presetName: String,
        verify: Bool
    ) async throws -> ConversionOutput {
        guard let ffmpeg = findFFmpeg() else { throw ConversionError.ffmpegNotFound }

        let filter = "I=\(target.integrated):TP=\(target.truePeak):LRA=\(target.range)"

        // --- Pass 1: medição (BS.1770) ---
        await item.setProgress(0.05)
        let measureArgs = [
            "-hide_banner", "-i", item.url.path,
            "-af", "loudnorm=\(filter):print_format=json",
            "-f", "null", "-"
        ]
        let p1 = try await runFFmpeg(ffmpeg, measureArgs)
        let m = parseLoudnormJSON(p1)
        guard let inI = m["input_i"], let inTP = m["input_tp"],
              let inLRA = m["input_lra"], let inThresh = m["input_thresh"],
              let offset = m["target_offset"] else {
            throw ConversionError.loudnessMeasureFailed
        }
        let inputMeasurement = LoudnessMeasurement(integrated: inI, truePeak: inTP, lra: inLRA, threshold: inThresh)

        // --- Pass 2: aplicação (modo linear, valores medidos) ---
        await item.setProgress(0.40)
        let outputURL = uniqueOutputURL(for: item.url, format: format, in: outputDir)
        var applyArgs = [
            "-hide_banner", "-y", "-i", item.url.path,
            "-af", "loudnorm=\(filter):measured_I=\(inI):measured_TP=\(inTP):measured_LRA=\(inLRA):measured_thresh=\(inThresh):offset=\(offset):linear=true:print_format=json",
            "-ar", "\(Int(sampleRate.rawValue))"
        ]
        applyArgs += codecArgs(format: format, bitrate: bitrate)
        applyArgs.append(outputURL.path)
        _ = try await runFFmpeg(ffmpeg, applyArgs)

        // --- Pass 3: verificação QC do arquivo final ---
        var outputMeasurement: LoudnessMeasurement? = nil
        if verify {
            await item.setProgress(0.80)
            let verifyArgs = [
                "-hide_banner", "-i", outputURL.path,
                "-af", "loudnorm=\(filter):print_format=json",
                "-f", "null", "-"
            ]
            let p3 = try await runFFmpeg(ffmpeg, verifyArgs)
            let mv = parseLoudnormJSON(p3)
            if let i = mv["input_i"], let tp = mv["input_tp"], let lra = mv["input_lra"] {
                outputMeasurement = LoudnessMeasurement(integrated: i, truePeak: tp, lra: lra, threshold: mv["input_thresh"] ?? 0)
            }
        }

        await item.setProgress(1.0)
        let qc = QCResult(preset: presetName, target: target, input: inputMeasurement, output: outputMeasurement)
        return ConversionOutput(url: outputURL, qc: qc)
    }

    /// Apenas mede o loudness de um arquivo (sem converter) — usado para QC standalone.
    func measureLoudness(url: URL, target: LoudnessTarget) async throws -> LoudnessMeasurement {
        guard let ffmpeg = findFFmpeg() else { throw ConversionError.ffmpegNotFound }
        let filter = "I=\(target.integrated):TP=\(target.truePeak):LRA=\(target.range)"
        let args = ["-hide_banner", "-i", url.path, "-af", "loudnorm=\(filter):print_format=json", "-f", "null", "-"]
        let out = try await runFFmpeg(ffmpeg, args)
        let m = parseLoudnormJSON(out)
        guard let i = m["input_i"], let tp = m["input_tp"], let lra = m["input_lra"] else {
            throw ConversionError.loudnessMeasureFailed
        }
        return LoudnessMeasurement(integrated: i, truePeak: tp, lra: lra, threshold: m["input_thresh"] ?? 0)
    }

    private func codecArgs(format: OutputFormat, bitrate: Bitrate) -> [String] {
        switch format {
        case .wav:  return ["-c:a", "pcm_s24le"]
        case .aiff: return ["-c:a", "pcm_s24be"]
        case .aac:  return ["-c:a", "aac", "-b:a", "\(bitrate.rawValue / 1000)k"]
        case .alac: return ["-c:a", "alac"]
        case .mp3:  return ["-c:a", "libmp3lame", "-b:a", "\(bitrate.rawValue / 1000)k"]
        case .flac: return ["-c:a", "flac", "-compression_level", "8"]
        }
    }

    private func parseLoudnormJSON(_ s: String) -> [String: Double] {
        // loudnorm imprime um único objeto JSON plano no fim do stderr.
        guard let open = s.range(of: "{", options: .backwards),
              let close = s.range(of: "}", options: .backwards),
              open.lowerBound < close.upperBound else { return [:] }
        let jsonStr = String(s[open.lowerBound..<close.upperBound])
        guard let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        var result: [String: Double] = [:]
        for (k, v) in obj {
            if let str = v as? String, let d = Double(str) { result[k] = d }
            else if let d = v as? Double { result[k] = d }
        }
        return result
    }

    // MARK: - AVFoundation path (WAV, AIFF, AAC, ALAC)

    private func convertWithAVFoundation(
        item: AudioFileItem,
        format: OutputFormat,
        bitrate: Bitrate,
        sampleRate: SampleRate,
        outputDir: URL
    ) async throws -> URL {
        let outputURL = uniqueOutputURL(for: item.url, format: format, in: outputDir)

        // WAV / AIFF / ALAC: pipeline PCM.
        if format == .wav || format == .aiff || format == .alac {
            try await convertPCM(sourceURL: item.url, destURL: outputURL, format: format, sampleRate: sampleRate, item: item)
            return outputURL
        }

        // AAC: AVAssetExportSession.
        let asset = AVURLAsset(url: item.url)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw ConversionError.exportSessionFailed
        }
        session.outputURL = outputURL
        session.outputFileType = .m4a
        await session.export()
        if let error = session.error { throw error }
        return outputURL
    }

    // MARK: - PCM conversion (WAV, AIFF, ALAC)

    private func convertPCM(
        sourceURL: URL,
        destURL: URL,
        format: OutputFormat,
        sampleRate: SampleRate,
        item: AudioFileItem
    ) async throws {
        let sourceFile = try AVAudioFile(forReading: sourceURL)
        let sourceFmt = sourceFile.processingFormat
        let targetSampleRate = sampleRate.rawValue
        let channels = sourceFmt.channelCount

        let outputSettings: [String: Any]
        switch format {
        case .wav:
            outputSettings = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: targetSampleRate,
                AVNumberOfChannelsKey: channels,
                AVLinearPCMBitDepthKey: 24,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
        case .aiff:
            outputSettings = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: targetSampleRate,
                AVNumberOfChannelsKey: channels,
                AVLinearPCMBitDepthKey: 24,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: true,
                AVLinearPCMIsNonInterleaved: false
            ]
        case .alac:
            outputSettings = [
                AVFormatIDKey: kAudioFormatAppleLossless,
                AVSampleRateKey: targetSampleRate,
                AVNumberOfChannelsKey: channels,
                AVEncoderBitDepthHintKey: 24
            ]
        default:
            throw ConversionError.unsupportedFormat
        }

        let needsResample = abs(sourceFmt.sampleRate - targetSampleRate) > 0.1
        if needsResample {
            try await convertWithResampling(sourceFile: sourceFile, destURL: destURL, outputSettings: outputSettings, targetSampleRate: targetSampleRate, item: item)
        } else {
            try await convertDirect(sourceFile: sourceFile, destURL: destURL, outputSettings: outputSettings, item: item)
        }
    }

    private func convertDirect(
        sourceFile: AVAudioFile,
        destURL: URL,
        outputSettings: [String: Any],
        item: AudioFileItem
    ) async throws {
        let destFile = try AVAudioFile(forWriting: destURL, settings: outputSettings)
        let totalFrames = sourceFile.length
        let bufferSize: AVAudioFrameCount = 65536
        var framesRead: AVAudioFramePosition = 0
        let buffer = AVAudioPCMBuffer(pcmFormat: sourceFile.processingFormat, frameCapacity: bufferSize)!

        while framesRead < totalFrames {
            try sourceFile.read(into: buffer)
            guard buffer.frameLength > 0 else { break }
            try destFile.write(from: buffer)
            framesRead += AVAudioFramePosition(buffer.frameLength)
            await item.setProgress(Double(framesRead) / Double(totalFrames))
        }
    }

    private func convertWithResampling(
        sourceFile: AVAudioFile,
        destURL: URL,
        outputSettings: [String: Any],
        targetSampleRate: Double,
        item: AudioFileItem
    ) async throws {
        let sourceFmt = sourceFile.processingFormat
        let destFile = try AVAudioFile(forWriting: destURL, settings: outputSettings)
        guard let converter = AVAudioConverter(from: sourceFmt, to: destFile.processingFormat) else {
            throw ConversionError.formatCreationFailed
        }

        let bufferSize: AVAudioFrameCount = 65536
        let inputBuffer = AVAudioPCMBuffer(pcmFormat: sourceFmt, frameCapacity: bufferSize)!
        let ratio = destFile.processingFormat.sampleRate / sourceFmt.sampleRate
        let outputCapacity = AVAudioFrameCount(Double(bufferSize) * ratio + 1)
        let outputBuffer = AVAudioPCMBuffer(pcmFormat: destFile.processingFormat, frameCapacity: outputCapacity)!

        let totalFrames = sourceFile.length
        var framesRead: AVAudioFramePosition = 0
        var inputExhausted = false

        while !inputExhausted {
            var inputError: NSError?
            let status = converter.convert(to: outputBuffer, error: &inputError) { _, outStatus in
                do {
                    try sourceFile.read(into: inputBuffer)
                    framesRead += AVAudioFramePosition(inputBuffer.frameLength)
                    if inputBuffer.frameLength == 0 {
                        outStatus.pointee = .endOfStream
                        return nil
                    }
                    outStatus.pointee = .haveData
                    return inputBuffer
                } catch {
                    outStatus.pointee = .endOfStream
                    return nil
                }
            }
            if let err = inputError { throw err }
            if outputBuffer.frameLength > 0 { try destFile.write(from: outputBuffer) }
            await item.setProgress(min(1.0, Double(framesRead) / Double(totalFrames)))
            if status == .endOfStream || framesRead >= totalFrames { inputExhausted = true }
        }
    }

    // MARK: - ffmpeg path (MP3, FLAC, sem normalização)

    private func convertWithFFmpeg(
        item: AudioFileItem,
        format: OutputFormat,
        bitrate: Bitrate,
        sampleRate: SampleRate,
        outputDir: URL
    ) async throws -> URL {
        guard let ffmpeg = findFFmpeg() else { throw ConversionError.ffmpegNotFound }
        let outputURL = uniqueOutputURL(for: item.url, format: format, in: outputDir)
        var args = ["-hide_banner", "-y", "-i", item.url.path]
        args += codecArgs(format: format, bitrate: bitrate)
        args += ["-ar", "\(Int(sampleRate.rawValue))", outputURL.path]
        _ = try await runFFmpeg(ffmpeg, args)
        return outputURL
    }

    // MARK: - ffmpeg helpers

    private func findFFmpeg() -> String? {
        let candidates = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
        return candidates.first { FileManager.default.fileExists(atPath: $0) }
    }

    var isFFmpegAvailable: Bool { findFFmpeg() != nil }

    /// Executa ffmpeg e devolve o stderr capturado (onde o loudnorm imprime o JSON).
    private func runFFmpeg(_ executable: String, _ arguments: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments

            let errPipe = Pipe()
            let outPipe = Pipe()
            process.standardError = errPipe
            process.standardOutput = outPipe

            let errData = NSMutableData()
            let lock = NSLock()
            errPipe.fileHandleForReading.readabilityHandler = { handle in
                let d = handle.availableData
                guard !d.isEmpty else { return }
                lock.lock(); errData.append(d); lock.unlock()
            }

            process.terminationHandler = { proc in
                errPipe.fileHandleForReading.readabilityHandler = nil
                let remaining = errPipe.fileHandleForReading.readDataToEndOfFile()
                lock.lock(); errData.append(remaining); lock.unlock()
                let str = String(data: errData as Data, encoding: .utf8) ?? ""
                if proc.terminationStatus == 0 {
                    continuation.resume(returning: str)
                } else {
                    continuation.resume(throwing: ConversionError.processFailed(proc.terminationStatus))
                }
            }

            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }

    // MARK: - Output naming

    private func uniqueOutputURL(for inputURL: URL, format: OutputFormat, in dir: URL) -> URL {
        let base = inputURL.deletingPathExtension().lastPathComponent
        var candidate = dir.appendingPathComponent(base).appendingPathExtension(format.fileExtension)
        var counter = 1
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base)_\(counter)").appendingPathExtension(format.fileExtension)
            counter += 1
        }
        return candidate
    }
}

// MARK: - Errors

enum ConversionError: LocalizedError {
    case exportSessionFailed
    case unsupportedFormat
    case formatCreationFailed
    case ffmpegNotFound
    case processFailed(Int32)
    case loudnessMeasureFailed

    var errorDescription: String? {
        switch self {
        case .exportSessionFailed:   return "Não foi possível criar sessão de exportação"
        case .unsupportedFormat:     return "Formato não suportado"
        case .formatCreationFailed:  return "Falha ao criar formato de saída"
        case .ffmpegNotFound:        return "ffmpeg não encontrado. Instale com: brew install ffmpeg"
        case .processFailed(let c):  return "ffmpeg encerrou com código \(c)"
        case .loudnessMeasureFailed: return "Falha ao medir loudness (BS.1770)"
        }
    }
}

// MARK: - AudioFileItem async helpers

extension AudioFileItem {
    func setProgress(_ value: Double) {
        status = .converting(progress: value)
    }
}
