//
//  FormSnapshotView.swift
//  A still of you, with what you did drawn in orange and the aim in dashed
//  green, so the gap is seen rather than read.
//
//  Landing: your shin against a near-upright one, and a plumb line from the
//  hip showing how far ahead the foot lands. Posture: your trunk and neck
//  against the target lean with the ear stacked over the shoulder.
//

import SwiftUI

struct FormSnapshotView: View {
    let snapshot: FormSnapshot
    let report: FormReport
    @State private var image: UIImage?
    @State private var missing = false

    /// The targets, against what's in this picture rather than the run's average.
    private var metrics: [String: FormMetric] {
        var r = report
        if let v = snapshot.shinDeg { r.shinDeg = v }
        if let v = snapshot.kneeBendDeg { r.kneeBendDeg = v }
        if let v = snapshot.trunkLeanDeg { r.trunkLeanDeg = v }
        if let v = snapshot.headDeg { r.headDeg = v }
        return Dictionary(uniqueKeysWithValues: FormTargets.metrics(for: r).map { ($0.id, $0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Legend()
            }
            // The lines wait for the photo: on their own, on black, they mean nothing.
            // Reading `image` here, not only inside the drawing, is what redraws it when it arrives.
            ZStack {
                if let image {
                    Canvas { context, size in draw(&context, size, image) }
                } else if missing {
                    Text("Photo not available").font(.footnote).foregroundStyle(Color.inkSecondary)
                } else {
                    ProgressView()
                }
            }
                .frame(maxWidth: .infinity)
                .frame(height: 360)
                .background(Color.black, in: .rect(cornerRadius: 14))
                .clipShape(.rect(cornerRadius: 14))
                .accessibilityLabel(accessibility)
            if let moment { Text(moment).font(.footnote).foregroundStyle(Color.inkSecondary) }
            FlowChips(chips: chips)
        }
        .card(padding: 14)
        .task(id: snapshot.file) {
            guard let name = snapshot.file else { missing = true; return }
            image = await Self.load(FormStore.still(name))
            missing = image == nil
        }
    }

    private var title: String {
        let kind = snapshot.kind == .landing ? "Landing" : "Posture"
        return snapshot.label.map { "\(kind) · \($0)" } ?? kind
    }

    /// "4:15 into the run, 8.0 km/h"
    private var moment: String? {
        guard let atS = snapshot.atS else { return nil }
        let time = Duration.seconds(atS).formatted(.time(pattern: .minuteSecond))
        return snapshot.beltKph.map { String(format: "At %@, %.1f km/h", time, $0) } ?? "At \(time)"
    }

    @concurrent
    private static func load(_ url: URL) async -> UIImage? {
        UIImage(contentsOfFile: url.path)?.preparingForDisplay()
    }

    // MARK: Drawing

    /// The part of the picture with you in it, as a rectangle in picture pixels.
    private var crop: CGRect {
        let xs = snapshot.points.values.map(\.x), ys = snapshot.points.values.map(\.y)
        guard let minY = ys.min(), let maxY = ys.max(), let minX = xs.min(), let maxX = xs.max() else {
            return CGRect(x: 0, y: 0, width: snapshot.width, height: snapshot.height)
        }
        let body = maxY - minY
        let top = minY - body * 0.22, bottom = maxY + body * 0.12
        let h = bottom - top
        let w = max(h * 0.75, (maxX - minX) * 1.3)
        return CGRect(x: (minX + maxX) / 2 - w / 2, y: top, width: w, height: h)
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, _ image: UIImage) {
        let c = crop
        let scale = min(size.width / c.width, size.height / c.height)
        let ox = (size.width - c.width * scale) / 2 - c.minX * scale
        let oy = (size.height - c.height * scale) / 2 - c.minY * scale
        func at(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * scale, y: oy + p.y * scale) }
        let px = snapshot.points

        context.draw(Image(uiImage: image),
                     in: CGRect(x: ox, y: oy, width: snapshot.width * scale, height: snapshot.height * scale))
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.25)))

        // The rest of you, faint, for context.
        var bones = Path()
        for (a, b) in Self.bones {
            if let pa = px[a], let pb = px[b] { bones.move(to: at(pa)); bones.addLine(to: at(pb)) }
        }
        context.stroke(bones, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))

        let you = StrokeStyle(lineWidth: 6, lineCap: .round)
        let aim = StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [9, 7])
        let f = snapshot.facing

        func line(_ a: CGPoint, _ b: CGPoint, _ style: StrokeStyle, _ colour: Color) {
            var p = Path(); p.move(to: at(a)); p.addLine(to: at(b))
            context.stroke(p, with: .color(colour), style: style)
        }
        func dot(_ p: CGPoint, _ colour: Color, _ r: CGFloat = 6) {
            let q = at(p)
            context.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2)), with: .color(colour))
        }
        /// A point `length` from `origin`, at `deg` from vertical, + towards where you face, going down when `down`.
        func toward(_ origin: CGPoint, _ length: Double, _ deg: Double, down: Bool) -> CGPoint {
            let r = deg * .pi / 180
            return CGPoint(x: origin.x + f * length * sin(r), y: origin.y + (down ? 1 : -1) * length * cos(r))
        }

        switch snapshot.kind {
        case .landing:
            let side: FormAnalysis.Side = px[.leftAnkle] != nil ? .left : .right
            guard let hip = px[side.hip] ?? FormAnalysis.mid(px[.leftHip], px[.rightHip]),
                  let knee = px[side.knee], let ankle = px[side.ankle] else { return }
            // Plumb line from the hip, and how far ahead of it the foot came down.
            line(hip, CGPoint(x: hip.x, y: ankle.y + 10), StrokeStyle(lineWidth: 1.5, dash: [4, 5]), .white.opacity(0.8))
            line(CGPoint(x: hip.x, y: ankle.y), ankle, StrokeStyle(lineWidth: 3, lineCap: .round), .warm.opacity(0.9))
            // Where the shin would be at the aim: near upright, foot under the knee.
            let shinLength = FormAnalysis.dist(knee, ankle)
            line(knee, toward(knee, shinLength, 2.5, down: true), aim, .good)
            dot(toward(knee, shinLength, 2.5, down: true), .good, 5)
            line(knee, ankle, you, .warm)
            dot(ankle, .warm)
            dot(knee, .white, 5)

        case .posture:
            guard let hip = FormAnalysis.mid(px[.leftHip], px[.rightHip]),
                  let shoulder = FormAnalysis.mid(px[.leftShoulder], px[.rightShoulder]) else { return }
            let trunkLength = FormAnalysis.dist(hip, shoulder)
            let trunkAim = metrics["trunk"].map { ($0.target.lowerBound + $0.target.upperBound) / 2 } ?? 7.5
            let idealShoulder = toward(hip, trunkLength, trunkAim, down: false)
            line(hip, idealShoulder, aim, .good)
            line(hip, shoulder, you, .warm)
            if let side = FormAnalysis.earSide(PoseFrame(t: 0, points: px)), let ear = px[side.ear] {
                let neckLength = FormAnalysis.dist(px[side.shoulder] ?? shoulder, ear)
                // Ear stacked over the shoulder: the head in line with the trunk, give or take 5°.
                let idealEar = toward(idealShoulder, neckLength, trunkAim + 5, down: false)
                line(idealShoulder, idealEar, aim, .good)
                dot(idealEar, .good, 7)
                line(px[side.shoulder] ?? shoulder, ear, you, .warm)
                dot(ear, .warm, 7)
            }
            dot(hip, .white, 5)
        }
    }

    // MARK: Words under the picture

    private var chips: [Chip] {
        let m = metrics
        switch snapshot.kind {
        case .landing:
            var out: [Chip] = []
            if let shin = m["shin"] { out.append(Chip(metric: shin, label: "Shin")) }
            out.append(Chip(text: String(format: "Foot lands %.0f cm ahead of hip", snapshot.footAheadCm(heightCm: report.heightCm) ?? report.footAheadCm),
                            colour: (snapshot.shinDeg ?? report.shinDeg) <= 5 ? .good : .warm))
            if let knee = m["knee"] { out.append(Chip(metric: knee, label: "Knee bend")) }
            return out
        case .posture:
            return [m["trunk"].map { Chip(metric: $0, label: "Lean") }, m["head"].map { Chip(metric: $0, label: "Head") }].compactMap { $0 }
        }
    }

    private var accessibility: String {
        chips.map(\.text).joined(separator: ". ")
    }

    static let bones: [(Joint, Joint)] = [
        (.leftShoulder, .rightShoulder), (.leftHip, .rightHip),
        (.leftShoulder, .leftHip), (.rightShoulder, .rightHip),
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
    ]
}

private struct Chip: Identifiable {
    let id = UUID()
    let text: String
    let colour: Color

    init(text: String, colour: Color) { self.text = text; self.colour = colour }
    init(metric: FormMetric, label: String) {
        text = "\(label) \(metric.formatted) · aim \(metric.targetText)"
        colour = metric.verdict.colour
    }
}

private struct FlowChips: View {
    let chips: [Chip]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(chips) { chip in
                HStack(spacing: 6) {
                    Circle().fill(chip.colour).frame(width: 8, height: 8)
                    Text(chip.text).font(.footnote.weight(.semibold)).foregroundStyle(Color.inkSoft)
                }
            }
        }
    }
}

private struct Legend: View {
    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 5) {
                Capsule().fill(Color.warm).frame(width: 16, height: 4)
                Text("You")
            }
            HStack(spacing: 5) {
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { _ in Capsule().fill(Color.good).frame(width: 4, height: 3) }
                }
                Text("Aim")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.inkSoft)
    }
}
