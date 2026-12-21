//
//  FormTargets.swift
//  What each measurement is aiming for, and which one to work on first.
//
//  The bands are the ones in the Antigravity report on your own clips, so the
//  app and that report agree. Trunk lean asks for more on a hill (5% and up).
//

import Foundation

nonisolated struct FormMetric: Identifiable, Sendable {
    enum Verdict: Sendable { case good, close, work }

    let id: String
    let name: String
    let value: Double
    let unit: String
    let target: ClosedRange<Double>
    /// How to say what's wrong, when it is.
    let low: String
    let high: String

    var verdict: Verdict {
        if target.contains(value) { return .good }
        let span = max(target.upperBound - target.lowerBound, 1)
        let off = value < target.lowerBound ? target.lowerBound - value : value - target.upperBound
        return off <= span * 0.5 ? .close : .work
    }

    /// How far outside the band, in band-widths: for choosing what to fix first.
    var miss: Double {
        let span = max(target.upperBound - target.lowerBound, 1)
        if value < target.lowerBound { return (target.lowerBound - value) / span }
        if value > target.upperBound { return (value - target.upperBound) / span }
        return 0
    }

    var advice: String? { verdict == .good ? nil : (value < target.lowerBound ? low : high) }

    var formatted: String {
        let n = abs(value) >= 100 || unit == "spm" ? String(format: "%.0f", value) : String(format: "%.1f", value)
        return unit == "°" ? (value > 0 ? "+" : "") + n + "°" : n
    }

    var targetText: String {
        let lo = String(format: "%g", target.lowerBound), hi = String(format: "%g", target.upperBound)
        return unit == "°" ? "\(lo)–\(hi)°" : "\(lo)–\(hi) \(unit)"
    }
}

nonisolated enum FormTargets {
    /// Ordered by what the report says to change first: cadence, then head.
    static func metrics(for r: FormReport) -> [FormMetric] {
        let hill = (r.gradePct ?? 0) >= 5
        return [
            FormMetric(id: "cadence", name: "Cadence", value: r.cadenceSpm, unit: "spm", target: 158...168,
                       low: "Quicker, lighter steps. Aim about 5% faster first.",
                       high: "Quick already. Make sure each step still pushes back."),
            FormMetric(id: "head", name: "Head", value: r.headDeg, unit: "°", target: -5...15,
                       low: "Chin is tucked back. Let it sit level.",
                       high: "Eyes on the wall ahead, not the console. Grow tall."),
            FormMetric(id: "shin", name: "Shin at landing", value: r.shinDeg, unit: "°", target: 0...5,
                       low: "Landing well behind the knee. Let the foot come through a little.",
                       high: "Reaching forward. Land with the foot under the knee."),
            FormMetric(id: "knee", name: "Knee bend at landing", value: r.kneeBendDeg, unit: "°", target: 16...22,
                       low: "Landing on a straight leg. Soften the knee as the foot meets the belt.",
                       high: "Sinking into each landing. A little firmer."),
            FormMetric(id: "trunk", name: "Trunk lean", value: r.trunkLeanDeg, unit: "°", target: hill ? 10...15 : 5...10,
                       low: hill ? "Lean into the hill from the ankles." : "A slight lean forward, from the ankles.",
                       high: "Leaning too far. Stand taller."),
            FormMetric(id: "bounce", name: "Bounce", value: r.bounceCm, unit: "cm", target: 6...8,
                       low: "Very flat. That's fine at walking pace.",
                       high: "Bouncing up. Think forward, not up. Quicker steps help."),
        ]
    }

    /// The one thing to work on: the biggest miss, cadence first on a tie.
    static func focus(for r: FormReport) -> FormMetric? {
        metrics(for: r).filter { $0.miss > 0 }.max { $0.miss < $1.miss }
    }
}
