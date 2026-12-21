//
//  FormCamera.swift
//  The camera, measured as it runs. Each frame goes to the pose model and only
//  the joint positions are kept: no video is written, so there is nothing to
//  delete and nothing that could leave the phone.
//

@preconcurrency import AVFoundation
import AudioToolbox
import CoreGraphics
import Foundation
import ImageIO
import Observation
import os

@Observable
final class FormCamera {
    enum State: Equatable {
        case idle
        case denied
        case unavailable
        case ready
        /// Get on the belt; capture starts when this reaches 0.
        case countdown(Int)
        case capturing(secondsLeft: Int)
        case measuring
        case done(FormReport)
        case failed(String)
    }

    private(set) var state: State = .idle
    /// The latest joints, for the overlay that shows you're in frame. 0…1, y down.
    private(set) var joints: [Joint: CGPoint] = [:]
    /// How much of the body the model can see right now, 0…1.
    private(set) var visibility: Double = 0

    let session = AVCaptureSession()
    private let worker = Worker()
    private var run: Task<Void, Never>?

    static let captureSeconds = 10
    static let countdownSeconds = 5

    // MARK: Setup

    func start() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { state = .denied; return }
        case .authorized: break
        default: state = .denied; return
        }
        guard worker.configure(session) else { state = .unavailable; return }
        worker.onJoints = { [weak self] joints, size in
            Task { @MainActor in self?.show(joints, size: size) }
        }
        let session = session
        await Task.detached { session.startRunning() }.value
        state = .ready
    }

    func stop() {
        run?.cancel()
        let session = session
        Task.detached { session.stopRunning() }
    }

    private func show(_ points: [Joint: CGPoint], size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        joints = points.mapValues { CGPoint(x: $0.x / size.width, y: $0.y / size.height) }
        let needed: [Joint] = [.leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle,
                               .leftShoulder, .rightShoulder, .leftEar, .rightEar]
        visibility = Double(needed.filter { points[$0] != nil }.count) / Double(needed.count)
    }

    // MARK: A ten-second look

    func capture(heightCm: Double?, belt: @escaping () async -> (kph: Double, grade: Double)?) {
        run?.cancel()
        run = Task {
            for n in stride(from: Self.countdownSeconds, to: 0, by: -1) {
                state = .countdown(n)
                Sounds.tick()
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { state = .ready; return }
            }
            Sounds.go()
            let beltAtStart = await belt()
            worker.begin()
            for left in stride(from: Self.captureSeconds, to: 0, by: -1) {
                state = .capturing(secondsLeft: left)
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { _ = worker.end(); state = .ready; return }
            }
            let frames = worker.end()
            Sounds.done()
            state = .measuring
            do {
                var report = try await Self.analyse(frames, heightCm: heightCm)
                report.beltKph = beltAtStart?.kph
                report.gradePct = beltAtStart?.grade
                state = .done(report)
            } catch FormAnalysis.Problem.tooFewFrames {
                state = .failed("Couldn't see you for long enough. Stand the phone side-on with your whole body in view.")
            } catch {
                state = .failed("Couldn't find your steps. Make sure your feet are in view the whole time.")
            }
        }
    }

    func reset() { state = .ready }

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
        var frames: [PoseFrame] = []
        var lastOverlay = 0.0
    }

    func configure(_ session: AVCaptureSession) -> Bool {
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
        Self.preferHighFrameRate(camera)
        return true
    }

    /// 60 frames a second where the camera can, for a sharper read of each landing.
    private static func preferHighFrameRate(_ camera: AVCaptureDevice) {
        guard let range = camera.activeFormat.videoSupportedFrameRateRanges.max(by: { $0.maxFrameRate < $1.maxFrameRate }),
              range.maxFrameRate >= 60, (try? camera.lockForConfiguration()) != nil else { return }
        camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 60)
        camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 60)
        camera.unlockForConfiguration()
    }

    func begin() { lock.withLock { $0.collecting = true; $0.frames.removeAll(keepingCapacity: true) } }

    func end() -> [PoseFrame] {
        lock.withLock { s in
            s.collecting = false
            defer { s.frames = [] }
            return s.frames
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixels = CMSampleBufferGetImageBuffer(sample) else { return }
        let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
        let t = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        let points = PoseExtractor.detect(in: pixels, orientation: .up, size: size) ?? [:]
        let overlay = lock.withLock { s -> Bool in
            if s.collecting, !points.isEmpty { s.frames.append(PoseFrame(t: t, points: points)) }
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
