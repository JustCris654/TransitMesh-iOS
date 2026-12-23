import Domain
import Foundation
import os

extension ServiceTime {
    /// RFC 3339, such as `2026-12-23T10:21:00+01:00`. By hand because an answer can hold
    /// thousands of them, and because the formatters of Foundation lose the offset.
    init(rfc3339 text: String) throws {
        guard let time = Self.parse(text.utf8Span.span) else { throw BackendError.broken("time \"\(text)\"") }
        self = time
    }

    private static func parse(_ text: Span<UInt8>) -> ServiceTime? {
        func number(at start: Int, digits: Int) -> Int? {
            var value = 0
            for index in start..<start + digits {
                guard index < text.count, case let digit = text[index] &- UInt8(ascii: "0"), digit <= 9 else { return nil }
                value = value * 10 + Int(digit)
            }
            return value
        }
        func has(_ character: Unicode.Scalar, at index: Int) -> Bool {
            index < text.count && text[index] == UInt8(ascii: character)
        }

        guard let year = number(at: 0, digits: 4), has("-", at: 4),
            let month = number(at: 5, digits: 2), 1...12 ~= month, has("-", at: 7),
            let day = number(at: 8, digits: 2), 1...31 ~= day, has("T", at: 10),
            let hour = number(at: 11, digits: 2), hour < 24, has(":", at: 13),
            let minute = number(at: 14, digits: 2), minute < 60, has(":", at: 16),
            let second = number(at: 17, digits: 2), second <= 60
        else { return nil }

        var end = 19
        var fraction = 0.0
        if has(".", at: end) {
            end += 1
            var unit = 0.1
            while let digit = number(at: end, digits: 1) {
                fraction += Double(digit) * unit
                unit /= 10
                end += 1
            }
        }

        var offset = 0
        if has("Z", at: end) {
            end += 1
        } else {
            guard has("+", at: end) || has("-", at: end),
                let hours = number(at: end + 1, digits: 2), hours < 24, has(":", at: end + 3),
                let minutes = number(at: end + 4, digits: 2), minutes < 60
            else { return nil }
            offset = (hours * 60 + minutes) * (has("-", at: end) ? -60 : 60)
            end += 6
        }
        guard end == text.count else { return nil }

        let seconds = days(year: year, month: month, day: day) * 86_400 + hour * 3600 + minute * 60 + second - offset
        return ServiceTime(instant: Date(timeIntervalSince1970: Double(seconds) + fraction), offset: offset)
    }

    /// Days from 1970-01-01 in the Gregorian calendar. The year starts in March, so that the leap day is the last one.
    private static func days(year: Int, month: Int, day: Int) -> Int {
        let shifted = month > 2 ? year : year - 1
        let dayOfYear = (153 * ((month + 9) % 12) + 2) / 5 + day - 1
        return 365 * shifted + shifted / 4 - shifted / 100 + shifted / 400 + dayOfYear - 719_468
    }
}

extension [Coordinate] {
    /// An encoded polyline with 5 decimals. A damaged one has no points: the times that come with it are still good.
    init(polyline: String) {
        do {
            try self.init(decoding: polyline)
        } catch {
            log.error("left out a line: \(String(describing: error), privacy: .public)")
            self = []
        }
    }

    private init(decoding polyline: String) throws {
        self = []
        var values = (0, 0)
        var bytes = polyline.utf8.makeIterator()

        func delta(first: UInt8) throws -> Int {
            var bits = 0
            var shift = 0
            var next: UInt8? = first
            while let byte = next, 63...126 ~= byte, shift < 35 {
                let group = Int(byte - 63)
                bits |= (group & 0x1F) << shift
                shift += 5
                if group < 0x20 { return bits & 1 == 0 ? bits >> 1 : ~(bits >> 1) }
                next = bytes.next()
            }
            throw BackendError.broken("polyline")
        }

        while let first = bytes.next() {
            values.0 += try delta(first: first)
            guard let second = bytes.next() else { throw BackendError.broken("polyline") }
            values.1 += try delta(first: second)
            append(try Coordinate(lat: Double(values.0) / 1e5, lon: Double(values.1) / 1e5))
        }
    }
}

extension Coordinate {
    init(lat: Double, lon: Double) throws {
        guard -90...90 ~= lat, -180...180 ~= lon else { throw BackendError.broken("coordinate \(lat) \(lon)") }
        self.init(latitude: lat, longitude: lon)
    }
}
