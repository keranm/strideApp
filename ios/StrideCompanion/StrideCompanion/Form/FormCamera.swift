//
//  FormCamera.swift
//  The camera, measured as it runs. Each frame goes to the pose model as it
//  arrives. No video is written: small stills are held in memory, the few a
//  report shows are kept on the phone, and the rest are dropped. Nothing
//  leaves the phone except a coaching line for the treadmill to say.
//
//  Two ways to use it:
//  - a run: it watches the whole run, measures every 15 seconds, and the
//    coach speaks up when your form drifts. It stops when the belt does.
//  - a look: ten seconds, one report.
//
//  Either starts itself: once your whole body is in view and your legs have
//  been moving for a couple of seconds, it counts down three beeps.
//

@preconcurrency import AVFoundation
import AudioToolbox
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Observation
import os

@Observable
final class FormCamera {
    enum Mode { case run, look }

    enum State: Equatable {
        case idle
        case denied
        case unavailable
        case ready
        /// Get on the belt; capture starts when this reaches 0.
        case countdown(Int)
        case capturing(secondsLeft: Int)
        /// A run under way.
        case coaching
        case measuring
        case done(FormReport)
        case failed(String)
    }

    let mode: Mode
    private(set) var state: State = .idle
    /// The latest joints, for the overlay that shows you're in frame. 0…1, y down.
    private(set) var joints: [Joint: CGPoint] = [:]
    /// How much of the body the model can see right now, 0…1.
    private(set) var visibility: Double = 0
    /// 0…1 towards starting by itself, for the ring on screen.
    private(set) var autoProgress: Double = 0

    // During a run, for the screen.
    private(set) var runSeconds = 0
    private(set) var latest: FormReport?
    private(set) var cadenceAim: Double?
    private(set) var lastCue: String?
    private(set) var stage = FormStage.warmUp

    /// Set by the screen before the camera starts.
    var heightCm: Double?
    var belt: () async -> LiveState? = { nil }
    var sendCue: (String, String) async -> CueReply? = { _, _ in nil }

    let session = AVCaptureSession()
    private let worker = Worker()
    private let voice = PhoneVoice()
    private let metronome = Metronome()
    private var run: Task<Void, Never>?
    private var stopRequested = false

    static let captureSeconds = 10
    static let windowSeconds = 15
    static let countdownSeconds = 5
    static let autoCountdownSeconds = 3
    /// How long you must be in view and moving before it starts itself.
    static let autoHoldSeconds = 2.0

    private var readySince: Date?
    private var reach: [(at: Date, value: Double)] = []
    private var autoFailures = 0

    init(mode: Mode) { self.mode = mode }

    // MARK: Setup

    func start() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { state = .denied; return }
        case .authorized: break
        default: state = .denied; return
        }
        // A run lasts half an hour or more: 30 frames a second keeps the phone cool.
        guard worker.configure(session, fps: mode == .run ? 30 : 60) else { state = .unavailable; return }
        worker.onJoints = { [weak self] joints, size in
            Task { @MainActor in self?.show(joints, size: size) }
        }
        let session = session
        await Task.detached { session.startRunning() }.value
        state = .ready
    }

    func stop() {
        run?.cancel()
        voice.stop()
        metronome.stop()
        let session = session
        Task.detached { session.stopRunning() }
    }

    private func show(_ points: [Joint: CGPoint], size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        joints = points.mapValues { CGPoint(x: $0.x / size.width, y: $0.y / size.height) }
        let needed: [Joint] = [.leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle,
                               .leftShoulder, .rightShoulder, .leftEar, .rightEar]
        visibility = Double(needed.filter { points[$0] != nil }.count) / Double(needed.count)
        watchForRunning(points)
    }

    /// Starts once you're in view and running. Running means the feet swing
    /// well ahead of and behind the hips: standing still doesn't count.
    private func watchForRunning(_ points: [Joint: CGPoint]) {
        let waiting: Bool = switch state {
        case .ready: true
        case .failed: autoFailures < 2
        default: false
        }
        guard waiting else { readySince = nil; autoProgress = 0; reach.removeAll(); return }

        let now = Date()
        reach.removeAll { now.timeIntervalSince($0.at) > 1.5 }
        let hip = FormAnalysis.mid(points[.leftHip], points[.rightHip])
        var leg: Double?
        for side in FormAnalysis.Side.allCases {
            if let h = points[side.hip], let k = points[side.knee], let a = points[side.ankle] {
                leg = FormAnalysis.dist(h, k) + FormAnalysis.dist(k, a)
                if let hip { reach.append((now, Double(a.x - hip.x))) }
            }
        }
        let swing = (reach.map(\.value).max() ?? 0) - (reach.map(\.value).min() ?? 0)
        let running = visibility >= 0.8 && (leg.map { swing > 0.5 * $0 } ?? false)

        guard running else { readySince = nil; autoProgress = 0; return }
        let since = readySince ?? now
        readySince = since
        autoProgress = min(1, now.timeIntervalSince(since) / Self.autoHoldSeconds)
        if autoProgress >= 1 {
            readySince = nil
            autoProgress = 0
            begin(countdown: Self.autoCountdownSeconds, auto: true)
        }
    }

    // MARK: Starting and stopping

    /// Start now, by hand: a longer countdown, to get on the belt.
    func capture() {
        autoFailures = 0
        begin(countdown: Self.countdownSeconds, auto: false)
    }

    /// End a run now; the report is made from what was seen so far.
    func finish() { stopRequested = true }

    func reset() { state = .ready }

    private func begin(countdown: Int, auto: Bool) {
        run?.cancel()
        stopRequested = false
        state = .countdown(countdown)
        run = Task {
            for n in stride(from: countdown, to: 0, by: -1) {
                state = .countdown(n)
                Sounds.tick()
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { state = .ready; return }
            }
            Sounds.go()
            switch mode {
            case .look: await look(auto: auto)
            case .run: await coach(auto: auto)
            }
        }
    }

    // MARK: A ten-second look

    private func look(auto: Bool) async {
        let beltAtStart = await belt()
        worker.begin(stills: true)
        for left in stride(from: Self.captureSeconds, to: 0, by: -1) {
            state = .capturing(secondsLeft: left)
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { _ = worker.end(); state = .ready; return }
        }
        let (frames, stills) = worker.end()
        Sounds.done()
        state = .measuring
        do {
            var report = try await Self.analyse(frames, heightCm: heightCm)
            if let b = beltAtStart, b.moving { report.beltKph = b.speedKph; report.gradePct = b.gradePct }
            report = FormStore.keep(stills, for: report)
            autoFailures = 0
            state = .done(report)
        } catch {
            if auto { autoFailures += 1 }
            state = .failed(Self.explain(error))
        }
    }

    // MARK: A coached run

    private func coach(auto: Bool) async {
        let started = Date()
        var coach = FormCoach()
        var windows: [(atS: Double, report: FormReport)] = []
        var cues: [FormCue] = []
        // Pictures by stretch; which ones belong to the run is only known at the end.
        var pictures: [Int: [Double: Data]] = [:]
        var unseen = 0, beltStopped = 0, index = 0
        runSeconds = 0; latest = nil; lastCue = nil; cadenceAim = nil; stage = .warmUp
        state = .coaching
        worker.begin(stills: false)

        while true {
            for _ in 0..<Self.windowSeconds {
                try? await Task.sleep(for: .seconds(1))
                runSeconds = Int(Date().timeIntervalSince(started))
                if Task.isCancelled || stopRequested { break }
            }
            if Task.isCancelled { _ = worker.end(); voice.stop(); state = .ready; return }

            // Stills only now and then: once a minute is plenty to choose from.
            index += 1
            let (frames, stills) = worker.swap(stills: index % 4 == 0)
            let atS = max(0, Date().timeIntervalSince(started) - Double(Self.windowSeconds))
            let live = await belt()
            beltStopped = live.map { $0.moving ? 0 : beltStopped + 1 } ?? 0

            if var r = try? await Self.analyse(frames, heightCm: heightCm) {
                unseen = 0
                if let live, live.moving { r.beltKph = live.speedKph; r.gradePct = live.gradePct; r.session = live.session }
                windows.append((atS, r))
                latest = r
                coach.observe(r)
                cadenceAim = coach.cadenceAim
                stage = coach.stage
                if stage != .run { metronome.stop() }
                let keep = Self.picked(stills, for: r)
                if !keep.isEmpty { pictures[windows.count - 1] = keep }
            } else {
                unseen += 1
            }

            let elapsed = Date().timeIntervalSince(started)
            if !stopRequested, let cue = coach.next(at: elapsed) {
                let reply = await sendCue(cue.line, cue.detail)
                if reply?.tryLater != true {
                    if reply?.voiced != true { voice.say(cue.line) }
                    coach.delivered(cue, at: elapsed)
                    cues.append(FormCue(atS: elapsed, metric: cue.metric, line: cue.line))
                    lastCue = cue.line
                    if let spm = cue.clickSpm {
                        // After the words, so the clicks don't talk over them.
                        Task {
                            try? await Task.sleep(for: .seconds(7))
                            if state == .coaching, stage == .run { metronome.start(spm: spm) }
                        }
                    }
                }
            }

            // The belt has stopped for half a minute, or you've been out of view for one.
            if stopRequested || beltStopped >= 2 || unseen >= 4 { break }
        }

        _ = worker.end()
        metronome.stop()
        Sounds.done()
        state = .measuring
        var snapshots: [FormSnapshot] = []
        var images: [Double: Data] = [:]
        let chosen = FormRun.pictured(windows.map(\.report), withStills: pictures.keys.sorted())
        for (index, label) in [(chosen.early, "Early"), (chosen.late, "Late")] {
            guard let index, let stills = pictures[index] else { continue }
            let window = windows[index]
            images.merge(stills) { a, _ in a }
            snapshots += (window.report.snapshots ?? []).filter { stills[$0.t] != nil }.map {
                var s = $0
                s.label = label
                s.atS = window.atS
                s.beltKph = window.report.beltKph
                return s
            }
        }
        guard let report = FormRun.combine(windows, cues: cues, snapshots: snapshots, startedAt: started) else {
            if auto { autoFailures += 1 }
            state = .failed("Couldn't see your running clearly enough to measure. Stand the phone side-on with your whole body in view.")
            return
        }
        autoFailures = 0
        state = .done(FormStore.keep(images, for: report))
    }

    /// Only the stills a report will show.
    private static func picked(_ stills: [Double: Data], for r: FormReport) -> [Double: Data] {
        var out: [Double: Data] = [:]
        for s in r.snapshots ?? [] { if let d = stills[s.t] { out[s.t] = d } }
        return out
    }

    private static func explain(_ error: Error) -> String {
        if case FormAnalysis.Problem.tooFewFrames = error {
            return "Couldn't see you for long enough. Stand the phone side-on with your whole body in view."
        }
        return "Couldn't find your steps. Make sure your feet are in view the whole time."
    }

    @concurrent
    private static func analyse(_ frames: [PoseFrame], heightCm: Double?) async throws -> FormReport {
        try FormAnalysis.analyse(frames, heightCm: heightCm)
    }
}

/// Runs on the camera's own queue: configures the session, runs the pose
/// model on every frame, and collects frames while capturing.
private nonisolated final class Worker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "dev.stride.companion.form")
    private let lock = OSAllocatedUnfairLock(initialState: State())
    var onJoints: (@Sendable ([Joint: CGPoint], CGSize) -> Void)?

    private struct State {
        var collecting = false
        var wantStills = false
        var frames: [PoseFrame] = []
        /// A small JPEG of each frame collected, by time, until the report picks a few.
        var stills: [Double: Data] = [:]
        var lastOverlay = 0.0
    }
    private let images = CIContext()
    private static let stillScale = 0.75

    func configure(_ session: AVCaptureSession, fps: Int32) -> Bool {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .hd1280x720
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { return false }
        session.addOutput(output)
        if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90     // upright portrait buffers
        }
        Self.setFrameRate(camera, fps)
        return true
    }

    private static func setFrameRate(_ camera: AVCaptureDevice, _ fps: Int32) {
        guard let range = camera.activeFormat.videoSupportedFrameRateRanges.max(by: { $0.maxFrameRate < $1.maxFrameRate }),
              range.maxFrameRate >= Double(fps), (try? camera.lockForConfiguration()) != nil else { return }
        camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: fps)
        camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: fps)
        camera.unlockForConfiguration()
    }

    func begin(stills: Bool) {
        lock.withLock {
            $0.collecting = true
            $0.wantStills = stills
            $0.frames.removeAll(keepingCapacity: true)
            $0.stills = [:]
        }
    }

    /// Hand over what was collected and carry straight on collecting.
    func swap(stills: Bool) -> ([PoseFrame], [Double: Data]) {
        lock.withLock { s in
            defer { s.frames = []; s.stills = [:]; s.wantStills = stills }
            return (s.frames, s.stills)
        }
    }

    func end() -> ([PoseFrame], [Double: Data]) {
        lock.withLock { s in
            s.collecting = false
            defer { s.frames = []; s.stills = [:] }
            return (s.frames, s.stills)
        }
    }

    private func still(_ pixels: CVPixelBuffer) -> Data? {
        let image = CIImage(cvPixelBuffer: pixels)
            .transformed(by: CGAffineTransform(scaleX: Self.stillScale, y: Self.stillScale))
        return images.jpegRepresentation(of: image, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.7])
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixels = CMSampleBufferGetImageBuffer(sample) else { return }
        let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
        let t = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        let points = PoseExtractor.detect(in: pixels, orientation: .up, size: size) ?? [:]
        let wantStill = lock.withLock { $0.collecting && $0.wantStills }
        let jpeg = wantStill && !points.isEmpty ? still(pixels) : nil
        let overlay = lock.withLock { s -> Bool in
            if s.collecting, !points.isEmpty {
                s.frames.append(PoseFrame(t: t, points: points, size: size))
                if let jpeg { s.stills[t] = jpeg }
            }
            guard t - s.lastOverlay > 1.0 / 15 else { return false }
            s.lastOverlay = t
            return true
        }
        if overlay { onJoints?(points, size) }
    }
}

/// System sounds, so the countdown is heard from the belt, not read.
private enum Sounds {
    static func tick() { AudioServicesPlaySystemSound(1103) }
    static func go() { AudioServicesPlaySystemSound(1113) }
    static func done() { AudioServicesPlaySystemSound(1114) }
}
