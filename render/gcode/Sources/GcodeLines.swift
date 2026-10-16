// Port of :render:gcode GcodeLines.kt of the Android version.

import Foundation

/// The G-code the preview shows, as GCodeViewer::SequentialView::GCodeWindow
/// reads it: the file, with where each of its lines ends
/// (GCodeProcessorResult::lines_ends, the offset after every line break), so a
/// few lines are read at a time. Lines are numbered from 1, as the moves'
/// gcode_id number them.
public final class GcodeLines: Sendable {
    private let file: URL
    private let ends: [Int64]

    private init(file: URL, ends: [Int64]) {
        self.file = file
        self.ends = ends
    }

    /// How many lines the file has.
    public var count: Int { ends.count }

    /// The lines [from] to [to], both included, each as the file holds it, with its line break.
    public func read(_ from: Int, _ to: Int) -> [String] {
        if from < 1 || to > ends.count || from > to { return [] }
        let start = startOf(from)
        // RandomAccessFile.readFully(): a file shorter than its lines ends the read.
        guard let input = try? FileHandle(forReadingFrom: file) else { return [] }
        defer { try? input.close() }
        let length = Int(ends[to - 1] - start)
        guard (try? input.seek(toOffset: UInt64(start))) != nil,
              let bytes = try? input.read(upToCount: length), bytes.count == length else { return [] }
        return (from...to).map { id in
            let offset = Int(startOf(id) - start)
            let line = bytes.subdata(in: offset..<(offset + Int(ends[id - 1] - startOf(id))))
            // String(bytes, UTF_8) replaces what is not UTF-8.
            return String(decoding: line, as: UTF8.self)
        }
    }

    private func startOf(_ id: Int) -> Int64 { id == 1 ? 0 : ends[id - 2] }

    /// Reads where the lines of the G-code at [path] end; null when it cannot be read.
    public static func open(_ path: String) async -> GcodeLines? {
        await Task.detached {
            let file = URL(fileURLWithPath: path)
            guard let input = try? FileHandle(forReadingFrom: file) else { return nil }
            defer { try? input.close() }
            var ends: [Int64] = []
            ends.reserveCapacity(initialLines)
            var position: Int64 = 0
            while true {
                let read: Data?
                do { read = try input.read(upToCount: bufferSize) } catch { return nil }
                // InputStream.read() gives -1 at the end of the file, FileHandle nil.
                guard let buffer = read, !buffer.isEmpty else { break }
                buffer.withUnsafeBytes { bytes in
                    for index in 0..<bytes.count where bytes[index] == lineFeed {
                        ends.append(position + Int64(index) + 1)
                    }
                }
                position += Int64(buffer.count)
            }
            return GcodeLines(file: file, ends: ends)
        }.value
    }

    private static let lineFeed = UInt8(ascii: "\n")
    private static let bufferSize = 1 << 16
    private static let initialLines = 1 << 12
}
