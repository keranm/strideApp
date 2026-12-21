//
//  FormCaptureView.swift
//  The camera, a skeleton over you so you can see you're in frame, a spoken
//  countdown, ten seconds of looking, then the report.
//

@preconcurrency import AVFoundation
import SwiftUI

struct FormCaptureView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var camera = FormCamera()
    @State private var saved = false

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
            await camera.start()
            if model.healthProfile == nil { await model.reloadHealthProfile() }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            camera.stop()
        }
        .fullScreenCover(isPresented: Binding(get: { if case .done = camera.state { true } else { false } },
                                              set: { if !$0 { camera.reset() } })) {
            if case .done(let report) = camera.state {
                NavigationStack {
                    FormReportView(report: report, previous: model.form.reports.first) {
                        camera.stop()
                        dismiss()
                    }
                }
                .onAppear { if !saved { model.form.add(report); saved = true } }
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
                    Text("Stand the phone side-on, about 3 m away, with your whole body in view. Start, then get running: it counts down 5 seconds and looks for 10.")
                        .font(.subheadline).foregroundStyle(Color.ink).multilineTextAlignment(.center)
                }
                Button {
                    saved = false
                    camera.capture(heightCm: model.healthProfile?.heightCm) { await model.beltNow() }
                } label: {
                    Text("Start").font(.headline).frame(maxWidth: .infinity, minHeight: 54)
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
