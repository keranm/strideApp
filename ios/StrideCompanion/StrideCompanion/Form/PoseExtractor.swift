//
//  PoseExtractor.swift
//  A video file in, a list of PoseFrames out, using Apple's body-pose model.
//  Runs on the phone and on a Mac, so the Mac can check it against recorded clips.
//
//  Apple's model gives ears, shoulders, elbows, wrists, hips, knees and ankles
//  but no heel or toe, so foot strike is read from the shin angle and where
//  the ankle lands, not from the foot itself.
//

import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import Vision

nonisolated enum PoseExtractor {
    enum Problem: Error { case noVideo }

    /// Every frame in `range` (seconds), in pixels of the upright picture.
    @concurrent
    static func frames(from url: URL, range: ClosedRange<Double>? = nil,
                       progress: (@Sendable (Double) -> Void)? = nil) async throws -> [PoseFrame] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw Problem.noVideo }
        let (natural, transform) = try await track.load(.naturalSize, .preferredTransform)
        let duration = try await asset.load(.duration).seconds
        let orientation = Self.orientation(of: transform)
        let upright = orientation.isSideways ? CGSize(width: natural.height, height: natural.width) : natural

        let reader = try AVAssetReader(asset: asset)
        if let range {
            reader.timeRange = CMTimeRange(start: CMTime(seconds: range.lowerBound, preferredTimescale: 600),
                                           end: CMTime(seconds: min(range.upperBound, duration), preferredTimescale: 600))
        }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? Problem.noVideo }

        let total = range.map { min($0.upperBound, duration) - $0.lowerBound } ?? duration
        let start = range?.lowerBound ?? 0
        var frames: [PoseFrame] = []
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            let t = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            if let points = detect(in: pixels, orientation: orientation, size: upright) {
                frames.append(PoseFrame(t: t, points: points, size: upright))
            }
            if total > 0 { progress?(min(1, (t - start) / total)) }
        }
        return frames
    }

    /// Joints in one picture, or nil when nobody is in it.
    static func detect(in pixels: CVPixelBuffer, orientation: CGImagePropertyOrientation, size: CGSize) -> [Joint: CGPoint]? {
        let request = VNDetectHumanBodyPoseRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: orientation, options: [:])
        do { try handler.perform([request]) } catch { return nil }
        // The person most confidently seen: on a treadmill, the runner.
        guard let body = request.results?.max(by: { $0.confidence < $1.confidence }),
              let found = try? body.recognizedPoints(.all) else { return nil }
        var out: [Joint: CGPoint] = [:]
        for (joint, name) in names {
            guard let p = found[name], p.confidence >= FormAnalysis.minConfidence else { continue }
            // Vision is 0…1 with y up; analysis wants pixels with y down, so angles aren't squashed.
            out[joint] = CGPoint(x: p.location.x * size.width, y: (1 - p.location.y) * size.height)
        }
        return out.isEmpty ? nil : out
    }

    private static let names: [Joint: VNHumanBodyPoseObservation.JointName] = [
        .nose: .nose, .leftEar: .leftEar, .rightEar: .rightEar,
        .leftShoulder: .leftShoulder, .rightShoulder: .rightShoulder,
        .leftElbow: .leftElbow, .rightElbow: .rightElbow,
        .leftWrist: .leftWrist, .rightWrist: .rightWrist,
        .leftHip: .leftHip, .rightHip: .rightHip,
        .leftKnee: .leftKnee, .rightKnee: .rightKnee,
        .leftAnkle: .leftAnkle, .rightAnkle: .rightAnkle,
    ]

    /// How a phone video's pixels must be turned to stand upright.
    static func orientation(of t: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (t.a, t.b, t.c, t.d) {
        case (0, 1, -1, 0): .right       // portrait
        case (0, -1, 1, 0): .left        // portrait, upside down
        case (-1, 0, 0, -1): .down       // landscape, upside down
        default: .up
        }
    }
}

extension CGImagePropertyOrientation {
    nonisolated var isSideways: Bool { self == .left || self == .right || self == .leftMirrored || self == .rightMirrored }
}
