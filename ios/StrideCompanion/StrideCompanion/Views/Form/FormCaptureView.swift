//
//  FormCaptureView.swift
//  The camera, a skeleton over you so you can see you're in frame. It starts
//  by itself once you're running in view (or by hand) and beeps a countdown.
//  A run: it coaches until the belt stops. A look: ten seconds. Then the report.
//

@preconcurrency import AVFoundation
import SwiftUI

struct FormCaptureView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var camera: FormCamera

    init(mode: FormCamera.Mode) {
        _camera = State(initialValue: FormCamera(mode: mode))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: camera.session).ignoresSafeArea()
            Skeleton(joints: camera.joints).ignoresSafeArea().allowsHitTesting(false)

            VStack {
                HStack {
                    Button { camera.stop(); dismiss() } label: {
                        Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                            .background(.ultraThinMaterial, in: .circle)
                    }
                    Spacer()
                    InFrame(visibility: camera.visibility)
                }
                .padding(.horizontal, 20)
                Spacer()
                panel
                    .padding(20)
                    .background(.ultraThinMaterial, in: .rect(cornerRadius: 24))
                    .padding(16)
            }
        }
        .task {
            UIApplication.shared.isIdleTimerDisabled = true
            camera.belt = { [model] in await model.beltNow() }
            camera.sendCue = { [model] line, detail in await model.sendCue(line, detail: detail) }
            camera.heightCm = model.healthProfile?.heightCm
            await camera.start()
            if model.healthProfile == nil { await model.reloadHealthProfile() }
            camera.heightCm = model.healthProfile?.heightCm
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            camera.stop()
        }
        .fullScreenCover(isPresented: Binding(get: { if case .done = camera.state { true } else { false } },
                                              set: { if !$0 { camera.reset() } })) {
            if case .done(let report) = camera.state {
                NavigationStack {
                    FormReportView(report: report, previous: model.form.previous(to: report)) {
                        camera.stop()
                        dismiss()
                    }
                }
                .onAppear { if !model.form.reports.contains(where: { $0.id == report.id }) { model.form.add(report) } }
            }
        }
    }

    @ViewBuilder private var panel: some View {
        switch camera.state {
        case .idle:
            ProgressView().frame(maxWidth: .infinity, minHeight: 80)
        case .denied:
            message("Camera is off for Stride", "Turn it on in Settings → Stride → Camera.")
        case .unavailable:
            message("No camera", "This device has no back camera Stride can use.")
        case .ready, .failed:
            VStack(spacing: 12) {
                if case .failed(let why) = camera.state {
                    Text(why).font(.subheadline).foregroundStyle(Color.warm).multilineTextAlignment(.center)
                } else {
                    Text(camera.mode == .run
                         ? "Stand the phone side-on, about 3 m away, with your whole body in view, and plug it in if you can. It coaches you until the belt stops."
                         : "Stand the phone side-on, about 3 m away, with your whole body in view.")
                        .font(.subheadline).foregroundStyle(Color.ink).multilineTextAlignment(.center)
                }
                HStack(spacing: 12) {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.15), lineWidth: 4)
                        Circle().trim(from: 0, to: camera.autoProgress)
                            .stroke(Color.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.1), value: camera.autoProgress)
                        Image(systemName: "figure.run").font(.subheadline.weight(.semibold))
                    }
                    .frame(width: 36, height: 36)
                    Text(camera.autoProgress > 0 ? "Hold that pace…" : "Start running in view and it begins by itself")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.inkSoft)
                    Spacer(minLength: 0)
                }
                Button {
                    camera.capture()
                } label: {
                    Text("Start now").font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(Color(hex: 0x04122E))
                        .background(Color.accent, in: .rect(cornerRadius: 16))
                }
                .buttonStyle(PressStyle())
            }
        case .countdown(let n):
            VStack(spacing: 4) {
                Text("\(n)").font(.system(size: 64, weight: .bold).monospacedDigit()).contentTransition(.numericText(countsDown: true))
                Text("Get running").font(.headline).foregroundStyle(Color.inkSoft)
            }
            .frame(maxWidth: .infinity)
            .animation(Motion.out(0.25), value: n)
        case .capturing(let left):
            VStack(spacing: 4) {
                HStack(spacing: 8) { LiveDot(); Text("Looking").font(.headline) }
                Text("\(left) s").font(.system(size: 44, weight: .bold).monospacedDigit()).contentTransition(.numericText(countsDown: true))
            }
            .frame(maxWidth: .infinity)
            .animation(Motion.out(0.25), value: left)
        case .coaching:
            RunPanel(camera: camera)
        case .measuring:
            HStack(spacing: 10) { ProgressView(); Text("Measuring…").font(.headline) }
                .frame(maxWidth: .infinity, minHeight: 80)
        case .done:
            Color.clear.frame(height: 80)
        }
    }

    private func message(_ title: String, _ body: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.headline)
            Text(body).font(.subheadline).foregroundStyle(Color.inkSoft).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

/// "Whole body in view", from how many of the joints that matter are seen.
private struct InFrame: View {
    let visibility: Double
    var body: some View {
        let good = visibility >= 0.8
        HStack(spacing: 6) {
            Image(systemName: good ? "checkmark.circle.fill" : "figure.stand").foregroundStyle(good ? Color.good : Color.warm)
            Text(good ? "In view" : "Move into view")
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 12).frame(height: 36)
        .background(.ultraThinMaterial, in: .capsule)
        .animation(Motion.out(0.2), value: good)
    }
}

/// Lines between the joints, drawn over the camera.
private struct Skeleton: View {
    let joints: [Joint: CGPoint]
    private static let bones: [(Joint, Joint)] = [
        (.leftShoulder, .rightShoulder), (.leftHip, .rightHip),
        (.leftShoulder, .leftHip), (.rightShoulder, .rightHip),
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
        (.leftEar, .leftShoulder), (.rightEar, .rightShoulder),
    ]

    var body: some View {
        Canvas { context, size in
            // The preview fills the screen (aspect fill) from a 9:16 picture.
            let scale = max(size.width / 9, size.height / 16)
            let w = 9 * scale, h = 16 * scale
            let ox = (size.width - w) / 2, oy = (size.height - h) / 2
            func at(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * w, y: oy + p.y * h) }
            var path = Path()
            for (a, b) in Self.bones {
                if let pa = joints[a], let pb = joints[b] { path.move(to: at(pa)); path.addLine(to: at(pb)) }
            }
            context.stroke(path, with: .color(.accent), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            for p in joints.values {
                context.fill(Path(ellipseIn: CGRect(x: at(p).x - 5, y: at(p).y - 5, width: 10, height: 10)), with: .color(.white))
            }
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.preview.session = session
        view.preview.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}
}

/// During a run: the clock, your cadence against the aim, and the last thing the coach said.
private struct RunPanel: View {
    let camera: FormCamera

    private var title: String {
        switch camera.stage {
        case .warmUp: "Warming up"
        case .run: "Coaching"
        case .easy: "Easing off"
        case .coolDown: "Cooling down"
        case .offBelt: "Off the belt"
        }
    }

    private var note: String? {
        switch camera.stage {
        case .warmUp: "Coaching starts once you're running."
        case .run: camera.cadenceAim == nil ? "Settle in. Your cadence aim comes once this pace is steady." : nil
        case .easy, .offBelt: "Coaching picks up again when you do."
        case .coolDown: "Nothing to work on now. Your report comes when the belt stops."
        }
    }

    /// Only judged once there's an aim to judge it by.
    private func cadenceColour(_ spm: Double) -> Color {
        guard camera.stage == .run, let aim = camera.cadenceAim else { return .ink }
        return spm >= aim - 1 ? .good : .warm
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 8) { LiveDot(); Text(title).font(.headline) }
                Spacer()
                Text(Duration.seconds(camera.runSeconds).formatted(.time(pattern: .minuteSecond)))
                    .font(.system(size: 22, weight: .bold).monospacedDigit())
            }
            if let r = camera.latest {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(Int(r.cadenceSpm.rounded()))")
                        .font(.system(size: 44, weight: .bold).monospacedDigit())
                        .foregroundStyle(cadenceColour(r.cadenceSpm))
                        .contentTransition(.numericText())
                    Text("steps/min").font(.subheadline.weight(.semibold)).foregroundStyle(Color.inkSoft)
                    Spacer()
                    if camera.stage == .run, let aim = camera.cadenceAim {
                        Text("aim \(Int(aim))").font(.subheadline.weight(.semibold)).foregroundStyle(Color.inkSoft)
                    }
                }
                .animation(Motion.out(0.25), value: r.cadenceSpm)
                if let note { Text(note).font(.footnote).foregroundStyle(Color.inkSoft) }
            } else {
                Text("First reading in a few seconds…").font(.subheadline).foregroundStyle(Color.inkSoft)
            }
            if let cue = camera.lastCue {
                Label(cue, systemImage: "quote.bubble")
                    .font(.footnote).foregroundStyle(Color.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button { camera.finish() } label: {
                Text("Finish").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(Color.ink)
                    .background(Color.white.opacity(0.12), in: .rect(cornerRadius: 16))
            }
            .buttonStyle(PressStyle())
        }
    }
}
