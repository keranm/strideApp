//
//  form_check.swift
//  Runs the app's own form pipeline on a video, on a Mac:
//
//    swiftc -O -parse-as-library StrideCompanion/Form/FormAnalysis.swift StrideCompanion/Form/PoseExtractor.swift \
//           tools/form_check.swift -o /tmp/form_check
//    /tmp/form_check run.mov                 # the whole clip
//    /tmp/form_check run.mov 205 264         # seconds 205 to 264
//

import Foundation

@main
struct FormCheck {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count >= 2 else {
            print("usage: form_check <video> [from-seconds to-seconds] [--window seconds]")
            exit(2)
        }
        let url = URL(fileURLWithPath: args[1])
        let range: ClosedRange<Double>? = args.count >= 4 ? Double(args[2])!...Double(args[3])! : nil

        let started = Date()
        let frames = try await PoseExtractor.frames(from: url, range: range)
        let seconds = Date().timeIntervalSince(started)
        print("\(frames.count) frames with a person, read in \(String(format: "%.1f", seconds)) s")

        do {
            show(try FormAnalysis.analyse(frames, heightCm: nil), "whole")
        } catch {
            print("no report: \(error)")
        }
    }

    static func show(_ r: FormReport, _ label: String) {
        print(String(format: "%@  %5.1f spm  shin %+5.1f°  foot ahead %4.1f cm (%2.0f%% leg)  knee %4.1f°  trunk %+5.1f°  head %+5.1f°  bounce %4.1f cm  elbow %5.1f°  (%d steps)",
                     label, r.cadenceSpm, r.shinDeg, r.footAheadCm, r.footAheadPctLeg, r.kneeBendDeg,
                     r.trunkLeanDeg, r.headDeg, r.bounceCm, r.elbowDeg ?? 0, r.steps))
    }
}
