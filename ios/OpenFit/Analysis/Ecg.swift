import Foundation

/// One sample of the raw single-lead ECG written by OpenFit's watch-side ECG screen.
/// `seconds` is relative to the start of the measurement; `mv` is the value delivered
/// by Samsung's Health Sensor SDK (ValueKey.EcgSet.ECG_MV).
struct EcgPoint: Identifiable {
    let id: Int
    let seconds: Double
    let mv: Double
    let leadOff: Int

    var isContact: Bool { leadOff == 0 }
}

/// A 30-second ECG measurement, loaded from Documents/Recordings/<session>/ecg-*.csv.
struct EcgRecording: Identifiable {
    let id: String
    let session: String
    let fileName: String
    let url: URL
    let date: Date
    let points: [EcgPoint]

    var validCount: Int { points.reduce(0) { $0 + ($1.isContact ? 1 : 0) } }
    var validFraction: Double { points.isEmpty ? 0 : Double(validCount) / Double(points.count) }
    var duration: Double { (points.last?.seconds ?? 0) - (points.first?.seconds ?? 0) }
    var sampleRate: Double { duration > 0 ? Double(max(points.count - 1, 0)) / duration : 0 }
}

enum EcgStore {
    /// Reads every `<root>/<session>/ecg-*.csv` file, newest first.
    static func load(root: URL) -> [EcgRecording] {
        let fm = FileManager.default
        let sessions = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        var result: [EcgRecording] = []
        for dir in sessions {
            let isDir = (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir else { continue }
            let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            for file in files where file.pathExtension.lowercased() == "csv" && file.lastPathComponent.hasPrefix("ecg-") {
                if let rec = parse(file, session: dir.lastPathComponent) { result.append(rec) }
            }
        }
        return result.sorted { $0.date > $1.date }
    }

    /// CSV columns written by the watch: ts,mv,lead_off,seq. The watch writes a uniformly
    /// sampled 500 Hz timebase (2 ms per row), even though the SDK delivers 5 or 10
    /// ECG samples per callback that all share one raw timestamp.
    private static func parse(_ url: URL, session: String) -> EcgRecording? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let lines = text.split(whereSeparator: \.isNewline)
        guard lines.count > 1 else { return nil }
        var points: [EcgPoint] = []
        points.reserveCapacity(lines.count - 1)
        var firstTs: Double?
        for line in lines.dropFirst() {
            let f = line.split(separator: ",", omittingEmptySubsequences: false)
            guard f.count >= 3,
                  let ts = Double(f[0]),
                  let mv = Double(f[1]),
                  let lead = Int(f[2]) else { continue }
            if firstTs == nil { firstTs = ts }
            let seconds = (ts - (firstTs ?? ts)) / 1000.0
            points.append(EcgPoint(id: points.count, seconds: seconds, mv: mv, leadOff: lead))
        }
        guard let t0 = firstTs, let last = points.last, last.seconds > 0 else { return nil }
        return EcgRecording(
            id: "\(session)/\(url.lastPathComponent)",
            session: session,
            fileName: url.lastPathComponent,
            url: url,
            date: Date(timeIntervalSince1970: t0 / 1000.0),
            points: points)
    }
}
