//
//  FormAnalysis.swift
//  Joint positions from a side-on clip, turned into the numbers a coach looks
//  at: cadence, shin angle and foot position at landing, knee bend, trunk
//  lean, head angle, bounce, elbow angle.
//
//  Pure Foundation and CoreGraphics, no Vision and no UIKit, so the same code
//  runs on a Mac against recorded clips (tools/form_check.swift) and can be
//  checked against the Antigravity report before it coaches anyone.
//
//  Definitions follow that report, so the numbers compare:
//  - shin angle at landing: knee to ankle against vertical, + when the ankle
//    is ahead of the knee (reaching out)
//  - knee bend at landing: 180° minus the hip–knee–ankle angle
//  - trunk lean: hip to shoulder against vertical, + leaning forward
//  - head: shoulder to ear against the trunk line, + when the head is forward
//  - bounce: how far the hips rise and fall within each step
//

import CoreGraphics
import Foundation

nonisolated enum Joint: String, CaseIterable, Codable, Sendable {
    case nose
    case leftEar, rightEar
    case leftShoulder, rightShoulder
    case leftElbow, rightElbow
    case leftWrist, rightWrist
    case leftHip, rightHip
    case leftKnee, rightKnee
    case leftAnkle, rightAnkle
}

/// One video frame's joints, in pixels of the upright image, y pointing down.
nonisolated struct PoseFrame: Sendable {
    let t: Double
    let points: [Joint: CGPoint]
    /// The picture's size in pixels, when known, so a still can be drawn over.
    var size: CGSize = .zero
}

/// One moment picked out to show you, with your joints, drawn against the aim.
nonisolated struct FormSnapshot: Codable, Sendable, Equatable {
    enum Kind: String, Codable, Sendable { case landing, posture }
    var kind: Kind
    var t: Double
    /// Pixels of a picture `width` × `height`, y down.
    var points: [Joint: CGPoint]
    var width: Double
    var height: Double
    /// +1 when you face right in the picture.
    var facing: Double
    /// The still, in the form folder, if one was kept.
    var file: String?
    /// "Early" or "Late" in a run; nil for a single look.
    var label: String?
    /// When in the run it was taken, and the belt speed then.
    var atS: Double?
    var beltKph: Double?
}

/// The angles in this one picture, measured the way the report measures them.
extension FormSnapshot {
    private nonisolated func ahead(_ p: CGPoint, of origin: CGPoint) -> Double { Double(p.x - origin.x) * facing }
    private nonisolated var side: FormAnalysis.Side { points[.leftAnkle] != nil ? .left : .right }

    nonisolated var shinDeg: Double? {
        guard let k = points[side.knee], let a = points[side.ankle] else { return nil }
        return FormAnalysis.degrees(atan2(ahead(a, of: k), Double(a.y - k.y)))
    }

    nonisolated var kneeBendDeg: Double? {
        guard let h = points[side.hip], let k = points[side.knee], let a = points[side.ankle] else { return nil }
        return 180 - FormAnalysis.angle(at: k, h, a)
    }

    nonisolated func footAheadCm(heightCm: Double) -> Double? {
        guard let h = points[side.hip], let k = points[side.knee], let a = points[side.ankle] else { return nil }
        let leg = FormAnalysis.dist(h, k) + FormAnalysis.dist(k, a)
        return leg > 0 ? ahead(a, of: h) * FormAnalysis.legShareOfHeight * heightCm / leg : nil
    }

    nonisolated var trunkLeanDeg: Double? {
        let f = PoseFrame(t: 0, points: points)
        guard let hip = FormAnalysis.hipMid(f), let sh = FormAnalysis.shoulderMid(f) else { return nil }
        return FormAnalysis.degrees(atan2(ahead(sh, of: hip), Double(hip.y - sh.y)))
    }

    nonisolated var headDeg: Double? {
        guard let trunk = trunkLeanDeg, let side = FormAnalysis.earSide(PoseFrame(t: 0, points: points)),
              let ear = points[side.ear], let s = points[side.shoulder] else { return nil }
        return FormAnalysis.degrees(atan2(ahead(ear, of: s), Double(s.y - ear.y))) - trunk
    }
}

/// One stretch of a run, measured: what the run's charts are drawn from.
nonisolated struct FormSample: Codable, Sendable, Equatable {
    var atS: Double
    var cadenceSpm: Double
    var shinDeg: Double
    var kneeBendDeg: Double
    var trunkLeanDeg: Double
    var headDeg: Double
    var bounceCm: Double
    var beltKph: Double?
    var gradePct: Double?
    /// Warm-up, run or cool-down; nil in runs kept before this was worked out.
    var stage: FormStage?
}

/// Something the coach said during a run, and when.
nonisolated struct FormCue: Codable, Sendable, Equatable {
    var atS: Double
    var metric: String
    var line: String
}

nonisolated struct FormReport: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var recordedAt = Date()
    /// Seconds of clip that had a person in it.
    var seconds: Double
    var steps: Int
    var cadenceSpm: Double
    var shinDeg: Double
    var footAheadCm: Double
    /// Foot ahead of hip as a share of leg length: exact in pixels, no height needed.
    var footAheadPctLeg: Double
    var kneeBendDeg: Double
    var trunkLeanDeg: Double
    var headDeg: Double
    var bounceCm: Double
    var elbowDeg: Double?
    /// The height the centimetres were scaled from, and whether it came from Health.
    var heightCm: Double
    var heightFromHealth: Bool
    /// What the belt was doing, when the treadmill said.
    var beltKph: Double?
    var gradePct: Double?
    /// The treadmill's own stage ("warmup", "running", "cooldown"), when it said.
    var session: String?
    /// For a coached run: seconds of it that were the run itself.
    var runSeconds: Double?
    /// A typical landing and a typical moment of posture, to draw over.
    var snapshots: [FormSnapshot]?
    /// For a coached run: each stretch measured, and what the coach said.
    var timeline: [FormSample]?
    var cues: [FormCue]?

    var isRun: Bool { (timeline?.count ?? 0) > 1 }

    /// Belt speed ÷ cadence: the real length of each step.
    var stepLengthM: Double? {
        guard let beltKph, cadenceSpm > 0 else { return nil }
        return beltKph / 3.6 / (cadenceSpm / 60)
    }
}

nonisolated enum FormAnalysis {
    enum Problem: Error, Equatable {
        case tooFewFrames
        case noSteps
    }

    /// Ignore a joint below this Vision confidence.
    static let minConfidence: Float = 0.3
    /// Hip-to-ankle length as a share of standing height.
    static let legShareOfHeight = 0.49
    static let defaultHeightCm = 175.0

    static func analyse(_ frames: [PoseFrame], heightCm: Double?) throws -> FormReport {
        let frames = frames.filter { $0.points[.leftHip] != nil || $0.points[.rightHip] != nil }
        guard frames.count >= 30, let first = frames.first, let last = frames.last else { throw Problem.tooFewFrames }

        let facing = facingSign(frames)
        func fwd(_ p: CGPoint, from origin: CGPoint) -> Double { Double(p.x - origin.x) * facing }

        // Leg length in pixels: the scale for everything measured in centimetres.
        var legs: [Double] = []
        for f in frames {
            for side in Side.allCases {
                if let h = f.points[side.hip], let k = f.points[side.knee], let a = f.points[side.ankle] {
                    legs.append(dist(h, k) + dist(k, a))
                }
            }
        }
        let leg = median(legs) ?? 1
        let height = heightCm ?? defaultHeightCm
        let cmPerPx = legShareOfHeight * height / leg

        // The foot furthest forward of the hips, frame by frame. It peaks once
        // a step, whichever leg it is, so left/right mix-ups don't matter.
        var reach: [(t: Double, value: Double, side: Side, index: Int)] = []
        for (i, f) in frames.enumerated() {
            guard let hip = hipMid(f) else { continue }
            var best: (Double, Side)?
            for side in Side.allCases {
                if let a = f.points[side.ankle] {
                    let v = fwd(a, from: hip)
                    if best == nil || v > best!.0 { best = (v, side) }
                }
            }
            if let best { reach.append((f.t, best.0, best.1, i)) }
        }
        let smooth = movingAverage(reach.map(\.value), radius: 1)
        let minGap = 0.25                      // 240 steps a minute is the ceiling
        let prominence = 0.15 * leg
        var peaks: [Int] = []                  // indexes into `reach`
        for i in 1..<max(smooth.count - 1, 1) where smooth[i] >= smooth[i - 1] && smooth[i] > smooth[i + 1] {
            // Must stand clear of the dip either side, or it's tracking noise.
            let lo = reach.firstIndex { $0.t >= reach[i].t - minGap * 2 } ?? 0
            let hi = reach.lastIndex { $0.t <= reach[i].t + minGap * 2 } ?? smooth.count - 1
            let floor = smooth[lo...hi].min() ?? smooth[i]
            guard smooth[i] - floor >= prominence else { continue }
            if let prev = peaks.last, reach[i].t - reach[prev].t < minGap {
                if smooth[i] > smooth[prev] { peaks[peaks.count - 1] = i }
                continue
            }
            peaks.append(i)
        }
        guard peaks.count >= 4 else { throw Problem.noSteps }

        let intervals = zip(peaks, peaks.dropFirst()).map { reach[$1].t - reach[$0].t }
        let typical = median(intervals) ?? 0.4
        let steady = intervals.filter { $0 > typical * 0.6 && $0 < typical * 1.6 }
        let cadence = 60 / (steady.isEmpty ? typical : steady.reduce(0, +) / Double(steady.count))

        // Landing: the ankle's lowest point just after its furthest reach.
        var shins: [Double] = [], aheads: [Double] = [], knees: [Double] = []
        var landingFrames: [(shin: Double, index: Int, side: Side)] = []
        for p in peaks {
            let side = reach[p].side
            let window = frames.indices.filter { frames[$0].t >= reach[p].t - 0.04 && frames[$0].t <= reach[p].t + 0.10 }
            guard let landing = window.max(by: {
                (frames[$0].points[side.ankle]?.y ?? -.infinity) < (frames[$1].points[side.ankle]?.y ?? -.infinity)
            }) else { continue }
            let f = frames[landing]
            guard let h = f.points[side.hip], let k = f.points[side.knee], let a = f.points[side.ankle] else { continue }
            let shin = degrees(atan2(fwd(a, from: k), Double(a.y - k.y)))
            shins.append(shin)
            landingFrames.append((shin, landing, side))
            aheads.append(fwd(a, from: h))
            knees.append(180 - angle(at: k, h, a))
        }

        // Posture, every frame.
        var trunks: [Double] = [], heads: [Double] = [], elbows: [Double] = []
        var postureFrames: [(trunk: Double, head: Double, index: Int)] = []
        for (index, f) in frames.enumerated() {
            guard let hip = hipMid(f), let sh = shoulderMid(f) else { continue }
            let trunk = atan2(fwd(sh, from: hip), Double(hip.y - sh.y))
            trunks.append(degrees(trunk))
            if let side = earSide(f), let ear = f.points[side.ear], let s = f.points[side.shoulder] {
                let neck = atan2(fwd(ear, from: s), Double(s.y - ear.y))
                heads.append(degrees(neck - trunk))
                postureFrames.append((degrees(trunk), degrees(neck - trunk), index))
            }
            for side in Side.allCases {
                if let s = f.points[side.shoulder], let e = f.points[side.elbow], let w = f.points[side.wrist] {
                    elbows.append(angle(at: e, s, w))
                }
            }
        }

        // Bounce: the hips' rise and fall between one landing and the next.
        var bounces: [Double] = []
        for (a, b) in zip(peaks, peaks.dropFirst()) {
            let ys = frames[reach[a].index...reach[b].index].compactMap { hipMid($0).map { Double($0.y) } }
            if let lo = ys.min(), let hi = ys.max() { bounces.append(hi - lo) }
        }

        // The landing nearest the typical shin angle, and the moment nearest the
        // typical lean and head: what you usually do, not the odd step.
        let medShin = median(shins) ?? 0, medTrunk = median(trunks) ?? 0, medHead = median(heads) ?? 0
        func snapshot(_ kind: FormSnapshot.Kind, _ i: Int, only side: Side? = nil) -> FormSnapshot {
            let f = frames[i]
            var points = f.points
            if let side {
                // Draw only the landing leg, so the two aren't confused.
                let other: Side = side == .left ? .right : .left
                points[other.knee] = nil
                points[other.ankle] = nil
            }
            return FormSnapshot(kind: kind, t: f.t, points: points, width: f.size.width, height: f.size.height, facing: facing)
        }
        var snapshots: [FormSnapshot] = []
        if let best = landingFrames.min(by: { abs($0.shin - medShin) < abs($1.shin - medShin) }) {
            snapshots.append(snapshot(.landing, best.index, only: best.side))
        }
        if let best = postureFrames.min(by: { abs($0.trunk - medTrunk) + abs($0.head - medHead) < abs($1.trunk - medTrunk) + abs($1.head - medHead) }) {
            snapshots.append(snapshot(.posture, best.index))
        }

        return FormReport(
            seconds: last.t - first.t,
            steps: peaks.count,
            cadenceSpm: cadence,
            shinDeg: median(shins) ?? 0,
            footAheadCm: (median(aheads) ?? 0) * cmPerPx,
            footAheadPctLeg: (median(aheads) ?? 0) / leg * 100,
            kneeBendDeg: median(knees) ?? 0,
            trunkLeanDeg: median(trunks) ?? 0,
            headDeg: median(heads) ?? 0,
            bounceCm: (median(bounces) ?? 0) * cmPerPx,
            elbowDeg: median(elbows),
            heightCm: height,
            heightFromHealth: heightCm != nil,
            snapshots: snapshots)
    }

    // MARK: - Helpers

    enum Side: CaseIterable {
        case left, right
        var hip: Joint { self == .left ? .leftHip : .rightHip }
        var knee: Joint { self == .left ? .leftKnee : .rightKnee }
        var ankle: Joint { self == .left ? .leftAnkle : .rightAnkle }
        var shoulder: Joint { self == .left ? .leftShoulder : .rightShoulder }
        var elbow: Joint { self == .left ? .leftElbow : .rightElbow }
        var wrist: Joint { self == .left ? .leftWrist : .rightWrist }
        var ear: Joint { self == .left ? .leftEar : .rightEar }
    }

    /// +1 when the runner faces +x in the image: the nose is ahead of the ears.
    static func facingSign(_ frames: [PoseFrame]) -> Double {
        var votes = 0
        for f in frames {
            guard let nose = f.points[.nose] else { continue }
            let ears = [f.points[.leftEar], f.points[.rightEar]].compactMap { $0 }
            guard !ears.isEmpty else { continue }
            let earX = ears.map(\.x).reduce(0, +) / CGFloat(ears.count)
            votes += nose.x > earX ? 1 : -1
        }
        return votes >= 0 ? 1 : -1
    }

    static func hipMid(_ f: PoseFrame) -> CGPoint? { mid(f.points[.leftHip], f.points[.rightHip]) }
    static func shoulderMid(_ f: PoseFrame) -> CGPoint? { mid(f.points[.leftShoulder], f.points[.rightShoulder]) }

    /// The side whose ear is seen, preferring the one with its shoulder too.
    static func earSide(_ f: PoseFrame) -> Side? {
        Side.allCases.first { f.points[$0.ear] != nil && f.points[$0.shoulder] != nil }
    }

    static func mid(_ a: CGPoint?, _ b: CGPoint?) -> CGPoint? {
        switch (a, b) {
        case let (a?, b?): CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        case let (a?, nil): a
        case let (nil, b?): b
        default: nil
        }
    }

    static func dist(_ a: CGPoint, _ b: CGPoint) -> Double { Double(hypot(a.x - b.x, a.y - b.y)) }

    /// The angle at `vertex` between the lines to `a` and `b`, in degrees.
    static func angle(at vertex: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double {
        let v1 = (Double(a.x - vertex.x), Double(a.y - vertex.y))
        let v2 = (Double(b.x - vertex.x), Double(b.y - vertex.y))
        let dot = v1.0 * v2.0 + v1.1 * v2.1
        let n = hypot(v1.0, v1.1) * hypot(v2.0, v2.1)
        return n > 0 ? degrees(acos(max(-1, min(1, dot / n)))) : 0
    }

    static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }

    static func median(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    static func movingAverage(_ xs: [Double], radius: Int) -> [Double] {
        xs.indices.map { i in
            let lo = max(0, i - radius), hi = min(xs.count - 1, i + radius)
            return xs[lo...hi].reduce(0, +) / Double(hi - lo + 1)
        }
    }
}
