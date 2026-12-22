import SwiftUI
import Testing
import UIKit
@testable import Stride_Companion

/// The photo under the lines has to turn up on the first look, not only when
/// the report is opened again.
@MainActor
struct FormPictureTests {
    @Test func `the photo appears by itself once it has loaded`() async throws {
        let frames = FormAnalysisTests.runner(spm: 150).map {
            PoseFrame(t: $0.t, points: $0.points, size: CGSize(width: 1000, height: 1280))
        }
        var report = try FormAnalysis.analyse(frames, heightCm: 175)
        let red = UIGraphicsImageRenderer(size: CGSize(width: 500, height: 640)).image {
            UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 500, height: 640))
        }
        let jpeg = try #require(red.jpegData(compressionQuality: 0.8))
        report = FormStore.keep(Dictionary((report.snapshots ?? []).map { ($0.t, jpeg) }) { a, _ in a }, for: report)
        defer { for s in report.snapshots ?? [] { if let f = s.file { try? FileManager.default.removeItem(at: FormStore.still(f)) } } }
        let snap = try #require(report.snapshots?.last)

        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 560)
        window.rootViewController = UIHostingController(rootView: FormSnapshotView(snapshot: snap, report: report))
        window.isHidden = false
        defer { window.isHidden = true }

        var share = 0.0
        for _ in 0..<20 where share < 0.2 {
            try await Task.sleep(for: .milliseconds(150))
            share = redShare(of: window)
        }
        #expect(share > 0.2, "only \(share) of the card is the photo")
    }

    /// How much of the window is the test photo's red.
    private func redShare(of window: UIWindow) -> Double {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let shot = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let w = 78, h = 112
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(shot.cgImage!, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        let red = stride(from: 0, to: px.count, by: 4).filter { px[$0] > 120 && px[$0 + 1] < 60 && px[$0 + 2] < 60 }.count
        return Double(red) / Double(w * h)
    }
}
