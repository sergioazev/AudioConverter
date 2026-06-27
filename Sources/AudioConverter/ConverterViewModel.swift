import SwiftUI
import UniformTypeIdentifiers
import AppKit

@MainActor
class ConverterViewModel: ObservableObject {

    // MARK: - File list

    @Published var files: [AudioFileItem] = []
    @Published var isDropTargeted = false

    // MARK: - Settings

    @Published var outputFormat: OutputFormat = .wav {
        didSet { updateFFmpegStatus() }
    }
    @Published var bitrate: Bitrate = .kbps256
    @Published var sampleRate: SampleRate = .hz48000
    @Published var openFinderOnDone = true

    // MARK: - Loudness / QC

    @Published var normalizeEnabled = false
    @Published var loudnessPreset: LoudnessPreset = .brasilTV
    @Published var qcVerify = true
    @Published var customI: Double = -23
    @Published var customTP: Double = -1.0
    @Published var customLRA: Double = 11

    @Published var outputDir: URL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!

    // MARK: - Conversion state

    @Published var isConverting = false
    @Published var overallProgress: Double = 0
    @Published var progressLabel = ""

    @Published var showError = false
    @Published var errorMessage = ""

    @Published var ffmpegAvailable = false

    // MARK: - Computed

    var doneCount: Int { files.filter { if case .done = $0.status { return true }; return false }.count }
    var failedCount: Int { files.filter { if case .failed = $0.status { return true }; return false }.count }

    var outputDirLabel: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = outputDir.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    var convertButtonDisabled: Bool {
        ((outputFormat.requiresFFmpeg || normalizeEnabled) && !ffmpegAvailable)
    }

    /// Alvo de loudness ativo (nil = sem normalização).
    var loudnessTarget: LoudnessTarget? {
        guard normalizeEnabled else { return nil }
        if loudnessPreset == .custom {
            return LoudnessTarget(integrated: customI, truePeak: customTP, range: customLRA)
        }
        return loudnessPreset.target
    }

    var activeTarget: LoudnessTarget {
        loudnessTarget ?? loudnessPreset.target
    }

    var presetName: String {
        loudnessPreset == .custom ? "Personalizado" : loudnessPreset.title
    }

    var hasQCResults: Bool { files.contains { $0.qc != nil } }

    // MARK: - Private

    private let engine = ConversionEngine()
    private var conversionTask: Task<Void, Never>?

    init() {
        Task { ffmpegAvailable = await engine.isFFmpegAvailable }
    }

    private func updateFFmpegStatus() {
        Task { ffmpegAvailable = await engine.isFFmpegAvailable }
    }

    // MARK: - File management

    func handleDrop(providers: [NSItemProvider]) -> Bool {
        var added = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    guard let data = item as? Data,
                          let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                    DispatchQueue.main.async {
                        self.addFiles(urls: [url])
                    }
                }
                added = true
            }
        }
        return added
    }

    func openFilePicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [
            .audio, .mp3,
            UTType(filenameExtension: "flac") ?? .audio,
            UTType(filenameExtension: "ogg") ?? .audio,
            UTType(filenameExtension: "wma") ?? .audio,
            UTType(filenameExtension: "m4a") ?? .audio,
            UTType(filenameExtension: "aac") ?? .audio,
            UTType(filenameExtension: "wav") ?? .audio,
            UTType(filenameExtension: "aiff") ?? .audio,
            UTType(filenameExtension: "aif") ?? .audio
        ]
        panel.title = "Selecionar arquivos de áudio"
        panel.prompt = "Adicionar"

        if panel.runModal() == .OK {
            addFiles(urls: panel.urls)
        }
    }

    func pickOutputDir() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.title = "Selecionar pasta de saída"
        panel.prompt = "Usar esta pasta"
        panel.directoryURL = outputDir

        if panel.runModal() == .OK, let url = panel.url {
            outputDir = url
        }
    }

    func addFiles(urls: [URL]) {
        let audioExtensions = Set(["mp3","wav","aiff","aif","aac","m4a","flac","ogg","wma","opus","alac","caf","au","ra"])
        let newURLs = urls.filter { url in
            audioExtensions.contains(url.pathExtension.lowercased()) &&
            !files.contains(where: { $0.url == url })
        }
        let newItems = newURLs.map { AudioFileItem(url: $0) }
        files.append(contentsOf: newItems)
    }

    func remove(item: AudioFileItem) {
        files.removeAll { $0.id == item.id }
    }

    func clearAll() {
        guard !isConverting else { return }
        files.removeAll()
    }

    // MARK: - Conversion

    func startConversion() {
        guard !files.isEmpty, !isConverting else { return }

        // Reset status for waiting files
        for item in files {
            if case .waiting = item.status {
                // already waiting
            } else if case .done = item.status {
                // skip re-converting done files
            } else {
                item.status = .waiting
            }
        }

        let toConvert = files.filter { if case .waiting = $0.status { return true }; return false }
        guard !toConvert.isEmpty else { return }

        isConverting = true
        overallProgress = 0

        conversionTask = Task {
            await runBatchConversion(items: toConvert)
        }
    }

    func cancelConversion() {
        conversionTask?.cancel()
        conversionTask = nil
        isConverting = false
        progressLabel = "Cancelado"
        for item in files {
            if case .converting = item.status {
                item.status = .waiting
            }
        }
    }

    private func runBatchConversion(items: [AudioFileItem]) async {
        let total = items.count
        var completed = 0

        for item in items {
            if Task.isCancelled { break }

            progressLabel = "Convertendo \(completed + 1) de \(total)…"
            item.status = .converting(progress: 0)

            do {
                let result = try await engine.convert(
                    item: item,
                    format: outputFormat,
                    bitrate: bitrate,
                    sampleRate: sampleRate,
                    outputDir: outputDir,
                    loudness: loudnessTarget,
                    presetName: presetName,
                    verify: qcVerify
                )
                item.status = .done
                item.outputURL = result.url
                item.qc = result.qc
            } catch {
                item.status = .failed(error.localizedDescription)
            }

            completed += 1
            overallProgress = Double(completed) / Double(total)
        }

        isConverting = false

        if !Task.isCancelled {
            let doneCount = items.filter { if case .done = $0.status { return true }; return false }.count
            progressLabel = "\(doneCount) de \(total) concluídos"

            if openFinderOnDone && doneCount > 0 {
                NSWorkspace.shared.open(outputDir)
            }
        }
    }

    // MARK: - QC Report export

    func exportQCReport() {
        let rows = files.compactMap { item -> String? in
            guard let qc = item.qc else { return nil }
            let inM = qc.input
            let outM = qc.output
            func f(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "" }
            let status = outM == nil ? "não verificado" : (qc.passed ? "APROVADO" : "REPROVADO")
            return [
                "\"\(item.name)\"",
                "\"\(item.outputURL?.lastPathComponent ?? "")\"",
                qc.preset,
                f(qc.target.integrated), f(qc.target.truePeak), f(qc.target.range),
                f(inM.integrated), f(inM.truePeak), f(inM.lra),
                f(outM?.integrated), f(outM?.truePeak), f(outM?.lra),
                status
            ].joined(separator: ";")
        }

        guard !rows.isEmpty else {
            showError(message: "Nenhum resultado de QC para exportar. Converta com normalização ativada.")
            return
        }

        let header = "Arquivo origem;Arquivo saída;Preset;Alvo I (LUFS);Alvo TP (dBTP);Alvo LRA;In I;In TP;In LRA;Out I;Out TP;Out LRA;Status"
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"
        let preamble = "Audio Converter — Relatório de QC de Loudness (ITU-R BS.1770);Gerado em;\(df.string(from: Date()))"
        let csv = ([preamble, "", header] + rows).joined(separator: "\n")

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "QC_Loudness_\(df.string(from: Date()).replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: ":", with: "-")).csv"
        panel.title = "Exportar relatório de QC"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try csv.data(using: .utf8)?.write(to: url)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                showError(message: "Falha ao salvar relatório: \(error.localizedDescription)")
            }
        }
    }

    private func showError(message: String) {
        errorMessage = message
        showError = true
    }
}
