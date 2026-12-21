import Foundation
import Testing
@testable import Stride_Companion

/// The JSON in CONTRACT.md, decoded as the console will send it.
struct ContractTests {
    static let walkJSON = """
    {"summary": {"id": "6f1c2a8e-9b1d-4c3e-8f00-0a1b2c3d4e5f", "personId": "p1",
                 "startedAtMs": 1766300520000, "endedAtMs": 1766300560000, "activeS": 30,
                 "distanceM": 42, "climbM": 1, "boardKcal": 3, "avgHr": 0, "maxHr": 0,
                 "plan": "", "machine": "NordicTrack C 1750", "somethingNew": true},
     "events": [{"tS": 0, "type": "segment", "label": "Warm up"},
                {"tS": 20, "type": "pause"}, {"tS": 30, "type": "resume"}],
     "trace": {"columns": ["tS", "distanceM", "speedKph", "gradePct", "hrBpm", "extra"],
               "rows": [[0, 0, 5, 2, 0, 9], [1, 1.4, 5, 2, 0, 9], [2, 2.8, 5, 2, 0, 9]]}}
    """

    @Test func `a walk decodes, ignoring fields it doesn't know`() throws {
        let walk = try JSONDecoder().decode(WalkDetail.self, from: Data(Self.walkJSON.utf8))
        #expect(walk.summary.machine == "NordicTrack C 1750")
        #expect(walk.summary.title == "Manual workout")
        #expect(walk.events.map(\.type) == [.segment, .pause, .resume])
        let rows = try walk.trace.decodedRows()
        #expect(rows.count == 3)
        #expect(rows[2].distanceM == 2.8)
        #expect(rows[2].hrBpm == 0)
    }

    @Test func `trace columns are found by name, in any order`() throws {
        let trace = Trace(columns: ["gradePct", "hrBpm", "tS", "speedKph", "distanceM"], rows: [[4, 120, 7, 5.5, 100]])
        let row = try #require(try trace.decodedRows().first)
        #expect(row == TraceRow(tS: 7, distanceM: 100, speedKph: 5.5, gradePct: 4, hrBpm: 120))
    }

    @Test func `a trace without heart rate is fine; without distance it isn't`() throws {
        let noHr = Trace(columns: ["tS", "distanceM", "speedKph", "gradePct"], rows: [[0, 0, 5, 1]])
        #expect(try noHr.decodedRows().first?.hrBpm == 0)
        let noDistance = Trace(columns: ["tS", "speedKph", "gradePct"], rows: [[0, 5, 1]])
        #expect(throws: ConsoleError.self) { try noDistance.decodedRows() }
    }

    @Test func `profile nulls are sent, not left out`() throws {
        let json = String(decoding: try JSONEncoder().encode(ProfileUpdate(weightKg: 80, age: nil, restingHr: nil, maxHr: nil)), as: UTF8.self)
        #expect(json.contains("\"age\":null"))
        #expect(json.contains("\"weightKg\":80"))
    }

    @Test func `pairing status`() throws {
        #expect(try PairStatusBody(status: "waiting", token: nil).decoded() == .waiting)
        #expect(try PairStatusBody(status: "paired", token: "t").decoded() == .paired(token: "t"))
        #expect(throws: ConsoleError.self) { try PairStatusBody(status: "paired", token: nil).decoded() }
    }
}
