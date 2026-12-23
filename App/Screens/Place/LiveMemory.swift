import Domain
import Foundation

/// The last live time of each departure.
///
/// Operators take a run out of their real-time data around its departure. Without a memory the time of a late run
/// would jump back to the timetable, or its row would disappear, while the traveller is getting on.
nonisolated struct LiveMemory {
    private var live: [Departure.ID: (departure: Departure, seenAt: Date)] = [:]

    /// The board with the live times of the last two minutes in place of those of the timetable.
    mutating func complete(_ board: DepartureBoard) -> DepartureBoard {
        live = live.filter { board.receivedAt.timeIntervalSince($0.value.seenAt) < Refresh.liveLimit }
        for departure in board.departures {
            if departure.state.isLive {
                live[departure.id] = (departure, board.receivedAt)
            } else if departure.state == .canceled {
                live[departure.id] = nil
            }
        }
        var complete = board
        complete.departures = board.departures.filter { live[$0.id] == nil } + live.values.map(\.departure)
        complete.departures.sort { $0.time.best < $1.time.best }
        return complete
    }
}
