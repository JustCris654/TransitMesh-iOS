import Domain
import Foundation
import Guidance
import UIKit

/// All that the guide gets on one journey and what it says, in a file. A guidance that went wrong in the street can then be
/// played again. Only for who switches it on in the settings: it says where they were.
///
/// A line is written as soon as it is there: the system can stop the app at any moment.
final class GuidanceTrack {
    static let settingsKey = "recordsGuidance"
    private static var isWanted: Bool { AppServices.settings.bool(forKey: settingsKey) }

    /// Of its file.
    let name: String
    /// `nil` once it has ended.
    private var lines: AsyncStream<TrackLine>.Continuation?
    private var step: TrackLine.Step?
    private var batteryAt = Date.distantPast

    /// `nil` when nobody wants it, or there is no room.
    init?(_ guide: Guide, to destination: String?) {
        let start = ServiceTime(instant: guide.now, offset: TimeZone.current.secondsFromGMT(for: guide.now))
        name = "Viaggio \(Self.stamp(start)).jsonl"
        let head = TrackLine.Head(startedAt: start, destination: destination, app: Bundle.main.version)
        guard Self.isWanted, let file = try? Self.newFile(name, with: head) else { return nil }
        lines = Self.lines(to: file)
        add(.start(guide.journey, guide.request), at: guide.now, guide)
    }

    /// The one of an earlier launch. `guide`: after its first tick, of a state that was saved at `savedAt`. `nil` when it was
    /// deleted, or has ended.
    init?(_ name: String, goingOn guide: Guide, from savedAt: Date) {
        self.name = name
        guard Self.isWanted else {
            end()
            return nil
        }
        guard let file = try? FileHandle(forWritingTo: Self.url(name)),
            (try? file.seekToEnd()) != nil
        else { return nil }
        lines = Self.lines(to: file)
        add(.resume(from: savedAt), at: guide.now, guide)
    }

    /// `guide`, `messages`: what the input has made of it.
    func add(_ input: TrackLine.Input?, at time: Date, _ guide: Guide, _ messages: [Message] = []) {
        guard let lines else { return }
        guard Self.isWanted else { return end() }
        var line = TrackLine(at: time, input: input)
        if !messages.isEmpty { line.said = messages.map { .init(level: "\($0.level)", message: $0) } }
        let step = TrackLine.Step(phase: guide.phase, leg: guide.leg, loss: guide.loss)
        if step != self.step { (self.step, line.step) = (step, step) }
        if time.timeIntervalSince(batteryAt) >= 300 {
            batteryAt = time
            UIDevice.current.isBatteryMonitoringEnabled = true
            line.battery = .init(
                level: UIDevice.current.batteryLevel, isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled)
        }
        lines.yield(line)
    }

    /// For good: the file can only be read from now on. With the recording off for a while and on again, a later launch
    /// would go on after a hole, and what is played then is not the journey that was made.
    func end() {
        lines?.finish()
        lines = nil
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o444], ofItemAtPath: Self.url(name).path(percentEncoded: false))
    }

    // MARK: The file

    private static func url(_ name: String) -> URL { AppServices.tracksFolder.appending(path: name) }

    /// "2026-12-25 07.41.05".
    private static func stamp(_ time: ServiceTime) -> String {
        time.instant.formatted(
            Date.VerbatimFormatStyle(
                format: """
                    \(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \
                    \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits).\(second: .twoDigits)
                    """, timeZone: time.timeZone, calendar: Calendar(identifier: .gregorian)))
    }

    private static func newFile(_ name: String, with head: TrackLine.Head) throws -> FileHandle {
        var folder = AppServices.tracksFolder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // They stay on this phone: not in the copy of iCloud, nor in that of a Mac.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        let url = url(name)
        try (JSONEncoder().encode(head) + newLine).write(to: url)
        let file = try FileHandle(forWritingTo: url)
        try file.seekToEnd()
        return file
    }

    private nonisolated static let newLine = Data("\n".utf8)

    /// They are written one after the other, off the main thread, until the track ends.
    private static func lines(to file: FileHandle) -> AsyncStream<TrackLine>.Continuation {
        let (lines, continuation) = AsyncStream.makeStream(of: TrackLine.self)
        Task { await write(lines, to: file) }
        return continuation
    }

    @concurrent
    private nonisolated static func write(_ lines: AsyncStream<TrackLine>, to file: FileHandle) async {
        let encoder = JSONEncoder()
        for await line in lines {
            // Without room on the phone the guidance goes on.
            guard let data = try? encoder.encode(line) else { continue }
            try? file.write(contentsOf: data + newLine)
        }
        try? file.close()
    }
}
