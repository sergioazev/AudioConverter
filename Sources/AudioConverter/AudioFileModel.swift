import Foundation
import AVFoundation
import SwiftUI

// MARK: - Output Format

enum OutputFormat: String, CaseIterable, Identifiable {
    case wav   = "WAV"
    case aiff  = "AIFF"
    case aac   = "AAC"
    case alac  = "Apple Lossless"
    case mp3   = "MP3"
    case flac  = "FLAC"

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .wav:  return "wav"
        case .aiff: return "aiff"
        case .aac:  return "m4a"
        case .alac: return "m4a"
        case .mp3:  return "mp3"
        case .flac: return "flac"
        }
    }

    var isLossless: Bool {
        switch self {
        case .wav, .aiff, .alac, .flac: return true
        case .aac, .mp3: return false
        }
    }

    var requiresFFmpeg: Bool {
        switch self {
        case .mp3, .flac: return true
        default: return false
        }
    }

    var avFileType: AVFileType? {
        switch self {
        case .wav:  return .wav
        case .aiff: return .aiff
        case .aac:  return .m4a
        case .alac: return .m4a
        default:    return nil
        }
    }

    var icon: String {
        switch self {
        case .wav:  return "waveform"
        case .aiff: return "waveform.badge.mic"
        case .aac:  return "music.note"
        case .alac: return "lock.shield"
        case .mp3:  return "headphones"
        case .flac: return "snowflake"
        }
    }
}

// MARK: - Bitrate

enum Bitrate: Int, CaseIterable, Identifiable {
    case kbps64  = 64_000
    case kbps96  = 96_000
    case kbps128 = 128_000
    case kbps192 = 192_000
    case kbps256 = 256_000
    case kbps320 = 320_000

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .kbps64:  return "64 kbps"
        case .kbps96:  return "96 kbps"
        case .kbps128: return "128 kbps"
        case .kbps192: return "192 kbps"
        case .kbps256: return "256 kbps (recomendado)"
        case .kbps320: return "320 kbps (máximo)"
        }
    }
}

// MARK: - Sample Rate

enum SampleRate: Double, CaseIterable, Identifiable {
    case hz22050 = 22050
    case hz44100 = 44100
    case hz48000 = 48000
    case hz96000 = 96000

    var id: Double { rawValue }

    var label: String {
        switch self {
        case .hz22050: return "22.050 Hz"
        case .hz44100: return "44.100 Hz (CD)"
        case .hz48000: return "48.000 Hz (broadcast)"
        case .hz96000: return "96.000 Hz (hi-res)"
        }
    }
}

// MARK: - Conversion Status

enum ConversionStatus: Equatable {
    case waiting
    case converting(progress: Double)
    case done
    case failed(String)
    case skipped

    var label: String {
        switch self {
        case .waiting:              return "Aguardando"
        case .converting(let p):   return String(format: "Convertendo %.0f%%", p * 100)
        case .done:                return "Concluído"
        case .failed(let msg):     return "Erro: \(msg)"
        case .skipped:             return "Ignorado"
        }
    }

    var color: Color {
        switch self {
        case .waiting:    return .secondary
        case .converting: return .accentColor
        case .done:       return .green
        case .failed:     return .red
        case .skipped:    return .orange
        }
    }

    var icon: String {
        switch self {
        case .waiting:    return "clock"
        case .converting: return "arrow.2.circlepath"
        case .done:       return "checkmark.circle.fill"
        case .failed:     return "xmark.circle.fill"
        case .skipped:    return "minus.circle"
        }
    }
}

// MARK: - Audio File Item

@MainActor
class AudioFileItem: ObservableObject, Identifiable {
    let id = UUID()
    let url: URL

    var name: String { url.lastPathComponent }
    var ext: String { url.pathExtension.uppercased() }

    @Published var status: ConversionStatus = .waiting
    @Published var duration: TimeInterval?
    @Published var outputURL: URL?
    @Published var qc: QCResult?

    init(url: URL) {
        self.url = url
        Task { await loadDuration() }
    }

    private func loadDuration() async {
        let asset = AVURLAsset(url: url)
        if let dur = try? await asset.load(.duration) {
            duration = CMTimeGetSeconds(dur)
        }
    }

    var durationLabel: String {
        guard let d = duration, d.isFinite, d > 0 else { return "—" }
        let mins = Int(d) / 60
        let secs = Int(d) % 60
        if mins > 0 {
            return String(format: "%d:%02d", mins, secs)
        } else {
            return String(format: "0:%02d", secs)
        }
    }
}
