import Foundation

/// What I held at one moment, per asset.
struct Holding: Codable, Equatable {
    let name: String
    let count: Int
    let value: Int
    let rap: Int
}

struct WhatChangedBaseline: Codable {
    let checkedAt: Date
    let holdings: [String: Holding]   // keyed by asset ID
}

struct WhatChangedReport: Equatable {
    struct ValueChange: Equatable, Identifiable {
        let id: String
        let name: String
        let old: Int
        let new: Int
    }
    struct CountChange: Equatable, Identifiable {
        let id: String
        let name: String
        let copies: Int
    }

    var valueChanges: [ValueChange] = []
    /// Only RAP moves of 10% or more.
    var rapChanges: [ValueChange] = []
    var gained: [CountChange] = []
    var lost: [CountChange] = []

    var isEmpty: Bool { valueChanges.isEmpty && rapChanges.isEmpty && gained.isEmpty && lost.isEmpty }
}

enum WhatChanged {
    static let rapThresholdPercent = 10.0
    private static let file = "what_changed_baseline.json"

    static func loadBaseline() -> WhatChangedBaseline? { Disk.load(WhatChangedBaseline.self, from: file) }
    static func saveBaseline(_ baseline: WhatChangedBaseline) { Disk.save(baseline, to: file) }

    static func compare(old: [String: Holding], new: [String: Holding]) -> WhatChangedReport {
        var report = WhatChangedReport()
        for (id, now) in new {
            guard let before = old[id] else {
                report.gained.append(.init(id: id, name: now.name, copies: now.count))
                continue
            }
            if now.count > before.count { report.gained.append(.init(id: id, name: now.name, copies: now.count - before.count)) }
            if now.count < before.count { report.lost.append(.init(id: id, name: now.name, copies: before.count - now.count)) }
            if now.value != before.value {
                report.valueChanges.append(.init(id: id, name: now.name, old: before.value, new: now.value))
            }
            if before.rap > 0 {
                let pct = abs(Double(now.rap - before.rap)) / Double(before.rap) * 100
                if pct >= rapThresholdPercent {
                    report.rapChanges.append(.init(id: id, name: now.name, old: before.rap, new: now.rap))
                }
            }
        }
        for (id, before) in old where new[id] == nil {
            report.lost.append(.init(id: id, name: before.name, copies: before.count))
        }
        let byMove: (WhatChangedReport.ValueChange, WhatChangedReport.ValueChange) -> Bool = {
            abs($0.new - $0.old) > abs($1.new - $1.old)
        }
        report.valueChanges.sort(by: byMove)
        report.rapChanges.sort(by: byMove)
        report.gained.sort { $0.name < $1.name }
        report.lost.sort { $0.name < $1.name }
        return report
    }
}
