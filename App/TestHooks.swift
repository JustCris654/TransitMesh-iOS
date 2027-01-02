#if DEBUG
    import Foundation
    import Synchronization

    /// What the UI tests ask with launch arguments.
    enum TestHooks {
        /// `-openPage <json of a Page>`: opens a page without a tap on the map.
        static var page: Page? {
            argument("-openPage").flatMap { try? JSONDecoder().decode(Page.self, from: Data($0.utf8)) }
        }

        /// `recordedAnswers` in the environment, the content of each file in base 64: the answers are those that the tests
        /// of Core use and not from the network. An app in the simulator may not read them from the folder of the project.
        nonisolated static let answers: [String: Data]? = ProcessInfo.processInfo.environment["recordedAnswers"]
            .flatMap { try? JSONDecoder().decode([String: Data].self, from: Data($0.utf8)) }

        /// `-answersOnce`: the server answers each question once, then it cannot be reached.
        nonisolated static let answersOnce = ProcessInfo.processInfo.arguments.contains("-answersOnce")

        /// `-cancelsRide`: the first ride of the open journey is canceled.
        nonisolated static let cancelsRide = ProcessInfo.processInfo.arguments.contains("-cancelsRide")

        /// `-cancelsRideLater`: only when it is asked for the second time, by a guidance that has started.
        nonisolated static let cancelsRideLater = ProcessInfo.processInfo.arguments.contains("-cancelsRideLater")

        /// `-noStops`: the timetables of the server have nothing any more.
        nonisolated static let noStops = ProcessInfo.processInfo.arguments.contains("-noStops")

        /// Where the app keeps its settings and writes instead of `folder`. With recorded answers each launch starts empty, and
        /// touches nothing of the real ones: the one recorded place would stay as all the places of its cell, and the next
        /// launch would open the last page of a test.
        static func folder(for folder: URL) -> URL {
            answers == nil ? folder : temporaryFolder.appending(path: folder.lastPathComponent)
        }

        private static let temporaryFolder = {
            let folder = URL.temporaryDirectory.appending(path: "test")
            if !ProcessInfo.processInfo.arguments.contains("-keepTestFiles") {
                try? FileManager.default.removeItem(at: folder)
            }
            return folder
        }()

        /// `nil`: those of the app.
        static let settings: UserDefaults? = {
            guard answers != nil else { return nil }
            UserDefaults.standard.removePersistentDomain(forName: "test")
            return UserDefaults(suiteName: "test")
        }()

        /// `nil`: the one of the app.
        static let session: URLSession? = {
            guard answers != nil else { return nil }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [RecordedServer.self]
            return URLSession(configuration: configuration)
        }()

        nonisolated static func argument(_ name: String) -> String? {
            let arguments = ProcessInfo.processInfo.arguments
            return arguments.firstIndex(of: name).flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
        }
    }

    private nonisolated final class RecordedServer: URLProtocol {
        private static let files = [
            // The one place of `board`: its message has the same form.
            "ListDepartures": "board", "GetTrip": "trip", "ListPlacesInBbox": "places-holding", "SearchStops": "search",
            "ListVehiclePositions": "vehicles", "Plan": "journeys", "GetPlaces": "places-holding", "GetInfo": "info",
            // Of the first journey of `journeys`.
            "RefreshItinerary": "refresh",
            "ListRoutes": "lines", "ListSharingVehicles": "shared-vehicles", "ListSharingStations": "sharing-stations",
        ]
        /// Of the address server.
        private static let addressFiles = ["autocomplete": "addresses-german", "reverse": "address-at"]

        private static let answered = Mutex<Set<String>>([])

        /// From the time of the recording to now, in whole minutes: the first departure of the board leaves soon. Or what the
        /// test says to be now, with `-now <RFC 3339>`, for answers of another day than the board.
        private static let shift: TimeInterval = {
            if let now = TestHooks.argument("-now").flatMap({ try? Date($0, strategy: .iso8601) }) {
                return now.distance(to: .now)
            }
            guard let board = message("board"), let range = board.firstRange(of: time),
                let first = try? Date(String(board[range]), strategy: .iso8601)
            else { return 0 }
            return (first.distance(to: .now) / 60).rounded() * 60 + 120
        }()

        private static var time: Regex<Substring> { /\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d[+-]\d\d:\d\d/ }

        override static func canInit(with request: URLRequest) -> Bool { true }
        override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}

        override func startLoading() {
            let method = request.url?.lastPathComponent ?? ""
            let isNew = Self.answered.withLock { $0.insert(method).inserted }
            guard isNew || !TestHooks.answersOnce, let answer = Self.answer(to: method, isFirst: isNew) else {
                client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
                return
            }
            guard let url = request.url,
                let response = HTTPURLResponse(
                    url: url, statusCode: 200, httpVersion: nil, headerFields: ["content-type": answer.type])
            else { return }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: answer.body)
            client?.urlProtocolDidFinishLoading(self)
        }

        private static func answer(to method: String, isFirst: Bool) -> (type: String, body: Data)? {
            if let addresses = addressFiles[method].flatMap({ TestHooks.answers?[$0] }) { return ("application/json", addresses) }
            // Empty messages, but for the place of the one stop that was asked, which is there and empty.
            let nothing = method == "GetPlaces" ? "\n\0" : ""
            // `-GetTrip <file>`: another answer than the usual one.
            let next = isFirst ? nil : TestHooks.argument("-\(method)Later")
            let file = next ?? TestHooks.argument("-\(method)") ?? files[method]
            // Not all of the sharing systems have open data: none is recorded.
            let isEmpty = TestHooks.noStops || method == "ListSharingSystems"
            guard var message = isEmpty ? nothing : file.flatMap(message) else { return nil }
            if method == "RefreshItinerary", TestHooks.cancelsRide || (TestHooks.cancelsRideLater && !isFirst),
                let state = message.firstRange(of: "\u{08}\u{01}")
            {
                // The state of a ride is a number of one byte.
                message.replaceSubrange(state, with: "\u{08}\u{03}")
            }
            // A time keeps its length, so the message stays valid.
            let current = message.replacing(time) { match in
                guard let date = try? Date(String(match.output), strategy: .iso8601) else { return String(match.output) }
                let style = Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: TimeZone(secondsFromGMT: 3600) ?? .gmt)
                return date.addingTimeInterval(shift).formatted(style)
            }
            return ("application/grpc-web+proto", frame(current, flags: 0) + frame("grpc-status:0\r\n", flags: 0x80))
        }

        /// The message in the first frame of a file, one character for each byte.
        private static func message(_ file: String) -> String? {
            guard let answer = TestHooks.answers?[file], answer.count > 23 else { return nil }
            let size = answer[1..<5].reduce(0) { $0 << 8 | Int($1) }
            // Without the header and the end of gzip, which Foundation does not know.
            let deflated = answer[15..<(5 + size - 8)]
            return (try? (Data(deflated) as NSData).decompressed(using: .zlib))
                .flatMap { String(data: $0 as Data, encoding: .isoLatin1) }
        }

        private static func frame(_ content: String, flags: UInt8) -> Data {
            let bytes = content.data(using: .isoLatin1) ?? Data()
            return Data([flags]) + withUnsafeBytes(of: UInt32(bytes.count).bigEndian) { Data($0) } + bytes
        }
    }
#endif
