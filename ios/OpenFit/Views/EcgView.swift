import SwiftUI

/// Summary card on the Heart tab. Shows the newest raw ECG and links to the history.
struct EcgCard: View {
    let recordings: [EcgRecording]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label("ECG", systemImage: "waveform.path.ecg").font(.headline)
                Spacer()
                if let latest = recordings.first {
                    Text(latest.date.formatted(.relative(presentation: .named)))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let latest = recordings.first {
                NavigationLink {
                    EcgDetailView(record: latest)
                } label: {
                    HStack(spacing: 12) {
                        EcgWaveform(points: latest.points, showsGrid: false)
                            .frame(width: 92, height: 44)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Latest · \(Int((latest.validFraction * 100).rounded()))% contact")
                                .font(.subheadline.weight(.semibold))
                            Text("\(latest.points.count) samples · ~\(Int(latest.sampleRate.rounded())) Hz")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                if recordings.count > 1 {
                    NavigationLink("All \(recordings.count) ECG recordings") { EcgListView() }
                        .font(.caption.weight(.semibold))
                }
            } else {
                Text("No ECG yet. On the watch open OpenFit ECG, rest a finger of the other hand on the side button and hold still for 30 s, then Sync Now in this app.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .surface()
    }
}

/// Full-size waveform plot. Uses Canvas so all 15,000 samples can be drawn without
/// creating thousands of SwiftUI views. Gaps where the electrodes were not in contact
/// are left blank instead of being joined by a line.
struct EcgWaveform: View {
    let points: [EcgPoint]
    var showsGrid = true

    var body: some View {
        Canvas { context, size in
            let valid = points.filter(\.isContact)
            if let first = points.first, let last = points.last, last.seconds > first.seconds {
                if showsGrid && size.height > 60 {
                    var grid = Path()
                    for i in 1..<4 {
                        let y = size.height * CGFloat(i) / 4
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(grid, with: .color(.white.opacity(0.10)), lineWidth: 0.5)
                }
                if let maxAbs = valid.map({ abs($0.mv) }).max(), maxAbs > 0 {
                    let yMax = maxAbs * 1.1
                    let span = last.seconds - first.seconds
                    var path = Path()
                    var drawing = false
                    for p in points {
                        if !p.isContact { drawing = false; continue }
                        let x = CGFloat((p.seconds - first.seconds) / span) * size.width
                        let y = size.height / 2 - CGFloat(p.mv / yMax) * (size.height * 0.44)
                        if drawing {
                            path.addLine(to: CGPoint(x: x, y: y))
                        } else {
                            path.move(to: CGPoint(x: x, y: y))
                            drawing = true
                        }
                    }
                    context.stroke(path, with: .color(Color(red: 0.32, green: 0.92, blue: 0.55)),
                                   style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .accessibilityLabel("ECG waveform, 30 seconds, auto-scaled")
    }
}

struct EcgDetailView: View {
    let record: EcgRecording

    private var contactPercent: Int { Int((record.validFraction * 100).rounded()) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(record.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline).foregroundStyle(.secondary)

                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black)
                    EcgWaveform(points: record.points).padding(10)
                    if record.validCount == 0 {
                        Text("No electrode contact — no usable waveform")
                            .font(.caption).foregroundStyle(.white.opacity(0.75))
                            .multilineTextAlignment(.center).padding(.horizontal, 24)
                    }
                }
                .frame(height: 190)

                HStack(spacing: 8) {
                    stat("Duration", String(format: "%.1f s", record.duration))
                    stat("Contact", "\(contactPercent)%")
                    stat("Sample rate", "~\(Int(record.sampleRate.rounded())) Hz")
                }

                Text("\(record.validCount) of \(record.points.count) samples had electrode contact. This is the raw, auto-scaled single-lead signal recorded on the watch — it has not been clinically validated and is not a diagnosis.")
                    .font(.footnote).foregroundStyle(.secondary)

                ShareLink(item: record.url) {
                    Label("Export CSV", systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold))
                }
                .padding(.top, 4)

                Text("Not a medical device. This raw signal cannot diagnose arrhythmia, atrial fibrillation or a heart attack. If you feel unwell, seek medical care.")
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 8)
            }
            .padding(16)
        }
        .background(Color.canvas)
        .navigationTitle("ECG")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .surface(radius: 14)
    }
}

struct EcgListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List(model.ecg) { rec in
            NavigationLink {
                EcgDetailView(record: rec)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(rec.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.body.weight(.semibold))
                    Text("\(Int((rec.validFraction * 100).rounded()))% contact · \(rec.points.count) samples")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("ECG recordings")
        .navigationBarTitleDisplayMode(.inline)
    }
}
