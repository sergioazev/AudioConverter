import Foundation
import SwiftUI

// MARK: - Loudness Target (ITU-R BS.1770 / EBU R128)

/// Alvo de loudness para normalização. Valores em LUFS/LKFS, dBTP e LU.
struct LoudnessTarget: Sendable, Equatable {
    var integrated: Double   // I  — loudness integrado alvo (LUFS / LKFS)
    var truePeak: Double     // TP — true peak máximo (dBTP)
    var range: Double        // LRA — loudness range alvo (LU)
}

// MARK: - Delivery Presets

/// Presets de loudness por destino de entrega (delivery).
/// Valores conforme normas de broadcast e specs públicas de streaming.
enum LoudnessPreset: String, CaseIterable, Identifiable {
    case brasilTV       // TV Digital Brasil
    case ebuR128        // Broadcast Europa
    case atscA85        // Broadcast EUA (CALM Act)
    case netflix        // Netflix
    case amazonVideo    // Amazon Prime Video
    case appleMusic     // Apple Music / Podcast
    case youtube        // YouTube
    case spotify        // Spotify / Tidal / Amazon Music
    case aesStreaming   // AES streaming / podcast
    case custom         // Definido pelo usuário

    var id: String { rawValue }

    var target: LoudnessTarget {
        switch self {
        case .brasilTV:     return LoudnessTarget(integrated: -23, truePeak: -1.0, range: 11)
        case .ebuR128:      return LoudnessTarget(integrated: -23, truePeak: -1.0, range: 11)
        case .atscA85:      return LoudnessTarget(integrated: -24, truePeak: -2.0, range: 11)
        case .netflix:      return LoudnessTarget(integrated: -27, truePeak: -2.0, range: 11)
        case .amazonVideo:  return LoudnessTarget(integrated: -24, truePeak: -2.0, range: 11)
        case .appleMusic:   return LoudnessTarget(integrated: -16, truePeak: -1.0, range: 11)
        case .youtube:      return LoudnessTarget(integrated: -14, truePeak: -1.0, range: 11)
        case .spotify:      return LoudnessTarget(integrated: -14, truePeak: -1.0, range: 11)
        case .aesStreaming: return LoudnessTarget(integrated: -18, truePeak: -1.0, range: 11)
        case .custom:       return LoudnessTarget(integrated: -23, truePeak: -1.0, range: 11)
        }
    }

    var title: String {
        switch self {
        case .brasilTV:     return "TV Digital Brasil"
        case .ebuR128:      return "EBU R128 (Europa)"
        case .atscA85:      return "ATSC A/85 (EUA)"
        case .netflix:      return "Netflix"
        case .amazonVideo:  return "Amazon Prime Video"
        case .appleMusic:   return "Apple Music / Podcast"
        case .youtube:      return "YouTube"
        case .spotify:      return "Spotify / Tidal"
        case .aesStreaming: return "AES Streaming"
        case .custom:       return "Personalizado"
        }
    }

    var subtitle: String {
        switch self {
        case .brasilTV:     return "ABNT NBR 15602 · −23 LUFS / −1 dBTP"
        case .ebuR128:      return "Broadcast EBU · −23 LUFS / −1 dBTP"
        case .atscA85:      return "CALM Act · −24 LKFS / −2 dBTP"
        case .netflix:      return "dialog-gated ~−27 LUFS / −2 dBTP"
        case .amazonVideo:  return "−24 LKFS / −2 dBTP"
        case .appleMusic:   return "−16 LUFS / −1 dBTP"
        case .youtube:      return "−14 LUFS / −1 dBTP"
        case .spotify:      return "−14 LUFS / −1 dBTP"
        case .aesStreaming: return "TD1004 · −18 LUFS / −1 dBTP"
        case .custom:       return "Alvo definido manualmente"
        }
    }

    var icon: String {
        switch self {
        case .brasilTV, .ebuR128, .atscA85, .amazonVideo: return "tv"
        case .netflix:      return "play.rectangle"
        case .appleMusic:   return "applelogo"
        case .youtube:      return "play.rectangle.on.rectangle"
        case .spotify:      return "music.note"
        case .aesStreaming: return "dot.radiowaves.left.and.right"
        case .custom:       return "slider.horizontal.3"
        }
    }
}

// MARK: - Measurement

/// Medição de loudness BS.1770 de um arquivo.
struct LoudnessMeasurement: Sendable, Equatable {
    var integrated: Double   // LUFS
    var truePeak: Double     // dBTP
    var lra: Double          // LU
    var threshold: Double    // LUFS

    func lufsString() -> String { String(format: "%.1f LUFS", integrated) }
    func tpString() -> String   { String(format: "%.1f dBTP", truePeak) }
    func lraString() -> String  { String(format: "LRA %.1f", lra) }
}

// MARK: - QC Result

/// Resultado de Quality Control de loudness para um arquivo.
struct QCResult: Sendable, Equatable {
    let preset: String
    let target: LoudnessTarget
    let input: LoudnessMeasurement
    let output: LoudnessMeasurement?   // medição verificada do arquivo final

    /// Tolerância de loudness integrado (±LU).
    static let integratedTolerance = 1.0
    /// Margem de true peak (dBTP) acima do alvo ainda aceitável.
    static let truePeakMargin = 0.3

    var integratedPass: Bool {
        guard let o = output else { return true }
        return abs(o.integrated - target.integrated) <= Self.integratedTolerance
    }

    var truePeakPass: Bool {
        guard let o = output else { return true }
        return o.truePeak <= target.truePeak + Self.truePeakMargin
    }

    var passed: Bool { integratedPass && truePeakPass }

    /// Medição a exibir: saída verificada, ou entrada se não verificado.
    var displayMeasurement: LoudnessMeasurement { output ?? input }

    var summary: String {
        let m = displayMeasurement
        let mark = output == nil ? "" : (passed ? " ✓" : " ⚠︎")
        return "\(m.lufsString()) · \(m.tpString()) · \(m.lraString())\(mark)"
    }

    var statusColor: Color {
        guard output != nil else { return .secondary }
        return passed ? .green : .orange
    }
}
