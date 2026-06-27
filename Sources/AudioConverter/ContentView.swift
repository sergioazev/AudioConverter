import SwiftUI
import UniformTypeIdentifiers

// MARK: - Main View

struct ContentView: View {
    @StateObject private var vm = ConverterViewModel()

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(vm: vm)
            Divider()
            FileListPanel(vm: vm)
            Divider()
            ControlsPanel(vm: vm)
        }
        .background(Color(NSColor.windowBackgroundColor))
        .alert("Erro", isPresented: $vm.showError) {
            Button("OK") {}
        } message: {
            Text(vm.errorMessage)
        }
    }
}

// MARK: - Header

struct HeaderBar: View {
    @ObservedObject var vm: ConverterViewModel

    var body: some View {
        HStack(spacing: 12) {
            // Logo / title
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.linearGradient(
                        colors: [.blue, .purple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Audio Converter")
                        .font(.headline)
                        .fontWeight(.semibold)
                    Text("Converta áudio para qualquer formato")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Stats
            if !vm.files.isEmpty {
                HStack(spacing: 16) {
                    StatPill(label: "Arquivos", value: "\(vm.files.count)")
                    StatPill(label: "Concluídos", value: "\(vm.doneCount)", color: .green)
                    if vm.failedCount > 0 {
                        StatPill(label: "Erros", value: "\(vm.failedCount)", color: .red)
                    }
                }
            }

            // Action buttons
            if !vm.files.isEmpty {
                Button(action: vm.clearAll) {
                    Label("Limpar", systemImage: "trash")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(height: 56)
    }
}

struct StatPill: View {
    let label: String
    let value: String
    var color: Color = .secondary

    var body: some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(.subheadline, design: .monospaced))
                .fontWeight(.semibold)
                .foregroundStyle(color)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - File List

struct FileListPanel: View {
    @ObservedObject var vm: ConverterViewModel

    var body: some View {
        ZStack {
            if vm.files.isEmpty {
                DropZoneEmpty(vm: vm)
            } else {
                FileListContent(vm: vm)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDrop(of: [.audio, .fileURL], isTargeted: $vm.isDropTargeted) { providers in
            vm.handleDrop(providers: providers)
        }
    }
}

struct DropZoneEmpty: View {
    @ObservedObject var vm: ConverterViewModel

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    vm.isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.3),
                    style: StrokeStyle(lineWidth: 2, dash: [8, 4])
                )
                .padding(20)
                .animation(.easeInOut(duration: 0.2), value: vm.isDropTargeted)

            VStack(spacing: 16) {
                Image(systemName: vm.isDropTargeted ? "arrow.down.circle.fill" : "music.note.list")
                    .font(.system(size: 52))
                    .foregroundStyle(vm.isDropTargeted ? Color.accentColor : Color.secondary)
                    .scaleEffect(vm.isDropTargeted ? 1.1 : 1.0)
                    .animation(.spring(duration: 0.3), value: vm.isDropTargeted)

                VStack(spacing: 6) {
                    Text("Arraste arquivos de áudio aqui")
                        .font(.title3)
                        .fontWeight(.medium)
                    Text("MP3 · WAV · AIFF · AAC · FLAC · OGG · WMA · M4A · e mais")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button("Selecionar Arquivos...") {
                    vm.openFilePicker()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
        }
    }
}

struct FileListContent: View {
    @ObservedObject var vm: ConverterViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Column headers
            HStack(spacing: 0) {
                Text("Arquivo")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Formato")
                    .frame(width: 60, alignment: .leading)
                Text("Duração")
                    .frame(width: 80, alignment: .trailing)
                Text("Status")
                    .frame(width: 180, alignment: .leading)
                    .padding(.leading, 12)
                Text("")
                    .frame(width: 28)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            List {
                ForEach(vm.files) { item in
                    FileRow(item: item) {
                        vm.remove(item: item)
                    }
                    .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            // Drop more files hint
            if !vm.isConverting {
                HStack {
                    Image(systemName: "plus.circle")
                        .font(.caption)
                    Text("Arraste mais arquivos para adicionar")
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .padding(.vertical, 6)
            }
        }
    }
}

struct FileRow: View {
    @ObservedObject var item: AudioFileItem
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            // File icon + name
            HStack(spacing: 8) {
                Image(systemName: "music.note")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                        .font(.system(.callout))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let qc = item.qc {
                        HStack(spacing: 4) {
                            Image(systemName: "waveform")
                                .font(.system(size: 9))
                            Text(qc.summary)
                                .font(.system(.caption2, design: .monospaced))
                        }
                        .foregroundStyle(qc.statusColor)
                        .lineLimit(1)
                    } else if let outURL = item.outputURL {
                        Text(outURL.lastPathComponent)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Format badge
            Text(item.ext)
                .font(.caption2)
                .fontWeight(.medium)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .frame(width: 60, alignment: .leading)

            // Duration
            Text(item.durationLabel)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 80, alignment: .trailing)

            // Status
            HStack(spacing: 6) {
                if case .converting(let p) = item.status {
                    ProgressView(value: p)
                        .progressViewStyle(.linear)
                        .frame(width: 80)
                        .tint(.accentColor)
                } else {
                    Image(systemName: item.status.icon)
                        .font(.caption)
                        .foregroundStyle(item.status.color)
                }
                Text(item.status.label)
                    .font(.caption)
                    .foregroundStyle(item.status.color)
                    .lineLimit(1)
            }
            .frame(width: 180, alignment: .leading)
            .padding(.leading, 12)

            // Remove button
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .frame(width: 28)
            .opacity(item.status == .waiting || item.status == .done || item.status == .skipped ? 1 : 0)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(rowBackground)
        )
    }

    var rowBackground: Color {
        switch item.status {
        case .done:   return Color.green.opacity(0.06)
        case .failed: return Color.red.opacity(0.06)
        default:      return Color.clear
        }
    }
}

// MARK: - Controls Panel

struct ControlsPanel: View {
    @ObservedObject var vm: ConverterViewModel

    var body: some View {
        VStack(spacing: 10) {
            NormalizationBar(vm: vm)
            Divider()
            HStack(alignment: .top, spacing: 20) {
                // Format
                VStack(alignment: .leading, spacing: 4) {
                    Label("Formato de saída", systemImage: "arrow.right.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    FormatPicker(selection: $vm.outputFormat)
                }

                Divider().frame(height: 56)

                // Quality
                VStack(alignment: .leading, spacing: 4) {
                    Label("Qualidade", systemImage: "slider.horizontal.3")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if vm.outputFormat.isLossless {
                        SampleRatePicker(selection: $vm.sampleRate)
                    } else {
                        BitratePicker(selection: $vm.bitrate)
                    }
                }

                Divider().frame(height: 56)

                // Options
                VStack(alignment: .leading, spacing: 4) {
                    Label("Opções", systemImage: "gearshape")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Toggle("Abrir pasta ao concluir", isOn: $vm.openFinderOnDone)
                        .font(.callout)
                        .toggleStyle(.checkbox)
                }

                Divider().frame(height: 56)

                // Output folder
                VStack(alignment: .leading, spacing: 4) {
                    Label("Pasta de saída", systemImage: "folder")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Text(vm.outputDirLabel)
                            .font(.callout)
                            .lineLimit(1)
                            .truncationMode(.head)
                            .frame(maxWidth: 160, alignment: .leading)
                        Button("Alterar...") {
                            vm.pickOutputDir()
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                    }
                    if (vm.outputFormat.requiresFFmpeg || vm.normalizeEnabled) && !vm.ffmpegAvailable {
                        Label("ffmpeg necessário · brew install ffmpeg", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                }

                Spacer()

                // Convert button
                VStack(spacing: 6) {
                    if vm.isConverting {
                        Button(action: vm.cancelConversion) {
                            Label("Cancelar", systemImage: "stop.fill")
                                .frame(width: 130)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .tint(.red)

                        ProgressView(value: vm.overallProgress)
                            .frame(width: 130)
                            .tint(.accentColor)
                        Text(vm.progressLabel)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Button(action: vm.startConversion) {
                            Label("Converter", systemImage: "arrow.triangle.2.circlepath")
                                .frame(width: 130)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(vm.files.isEmpty || vm.convertButtonDisabled)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(NSColor.controlBackgroundColor))
    }
}

// MARK: - Normalization / Loudness Bar

struct NormalizationBar: View {
    @ObservedObject var vm: ConverterViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Toggle(isOn: $vm.normalizeEnabled) {
                    Label("Normalizar loudness (QC)", systemImage: "waveform.badge.magnifyingglass")
                        .font(.callout)
                        .fontWeight(.medium)
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                if vm.normalizeEnabled {
                    Divider().frame(height: 22)

                    // Preset menu
                    Picker("", selection: $vm.loudnessPreset) {
                        ForEach(LoudnessPreset.allCases) { p in
                            Text(p.title).tag(p)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 200)

                    // Target readout
                    TargetReadout(target: vm.activeTarget, subtitle: vm.loudnessPreset.subtitle)

                    Spacer()

                    Toggle("Verificar QC", isOn: $vm.qcVerify)
                        .toggleStyle(.checkbox)
                        .font(.callout)
                        .help("Re-mede o arquivo final (BS.1770) e marca aprovado/reprovado")

                    if vm.hasQCResults {
                        Button(action: vm.exportQCReport) {
                            Label("Relatório QC", systemImage: "square.and.arrow.up")
                                .font(.caption)
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                    }
                } else {
                    Text("Padrões de broadcast e streaming · EBU R128 / ITU-R BS.1770")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }

            // Custom target fields
            if vm.normalizeEnabled && vm.loudnessPreset == .custom {
                CustomTargetFields(vm: vm)
            }
        }
    }
}

struct TargetReadout: View {
    let target: LoudnessTarget
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 8) {
                badge(String(format: "%.0f LUFS", target.integrated), color: .blue)
                badge(String(format: "%.1f dBTP", target.truePeak), color: .purple)
                badge(String(format: "LRA %.0f", target.range), color: .teal)
            }
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(.caption2, design: .monospaced))
            .fontWeight(.semibold)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

struct CustomTargetFields: View {
    @ObservedObject var vm: ConverterViewModel

    var body: some View {
        HStack(spacing: 16) {
            field("Integrado (LUFS)", value: $vm.customI, range: -36...0, step: 0.5)
            field("True Peak (dBTP)", value: $vm.customTP, range: -9...0, step: 0.5)
            field("LRA (LU)", value: $vm.customLRA, range: 1...30, step: 1)
            Spacer()
        }
        .padding(.leading, 4)
    }

    func field(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("", value: value, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 58)
            Stepper("", value: value, in: range, step: step)
                .labelsHidden()
        }
    }
}

// MARK: - Format Picker

struct FormatPicker: View {
    @Binding var selection: OutputFormat

    var body: some View {
        HStack(spacing: 6) {
            ForEach(OutputFormat.allCases) { fmt in
                Button {
                    selection = fmt
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: fmt.icon)
                            .font(.system(size: 14))
                        Text(fmt.rawValue)
                            .font(.caption2)
                            .fontWeight(.medium)
                    }
                    .frame(width: 60, height: 42)
                }
                .buttonStyle(.plain)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(selection == fmt ? Color.accentColor : Color.secondary.opacity(0.12))
                )
                .foregroundStyle(selection == fmt ? .white : .primary)
            }
        }
    }
}

struct BitratePicker: View {
    @Binding var selection: Bitrate

    var body: some View {
        Picker("", selection: $selection) {
            ForEach(Bitrate.allCases) { b in
                Text(b.label).tag(b)
            }
        }
        .pickerStyle(.menu)
        .frame(width: 200)
    }
}

struct SampleRatePicker: View {
    @Binding var selection: SampleRate

    var body: some View {
        Picker("", selection: $selection) {
            ForEach(SampleRate.allCases) { sr in
                Text(sr.label).tag(sr)
            }
        }
        .pickerStyle(.menu)
        .frame(width: 200)
    }
}
