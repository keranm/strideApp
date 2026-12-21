//
//  RouteConverter.swift
//  A recorded outdoor walk, turned into something the deck can walk.
//
//  This is the ten-step pipeline from `iOS.md`, and it is deliberately **pure
//  Foundation** — no HealthKit, no CoreLocation, no `HKWorkout`. Everything
//  here is a function from numbers to numbers.
//
//  That is not tidiness for its own sake. The pipeline has a correctness
//  question at almost every step (smooth before differentiating, hysteresis
//  before rate limiting, scale before quantising) and none of those can be
//  checked by looking at a phone screen. Kept free of the frameworks, the whole
//  thing compiles and runs on a Mac against synthetic hills with known answers
//  — see `tools/route_check.swift`. `RouteReader` does the HealthKit half and
//  hands plain numbers over the wall.
//
//  The one thing given up by dropping CoreLocation is `CLLocation.distance(from:)`,
//  which `iOS.md` names. Haversine on a spherical earth replaces it below. Over
//  the 1–30 m steps between consecutive GPS fixes the two differ by far less
//  than the accuracy of the fixes themselves, and the denominator of a grade
//  measured over a 25 m grid cannot tell the difference.
//

import Foundation

// MARK: - What comes in and what goes out

/// One GPS fix, stripped to the fields the conversion actually reads.
///
/// `RouteReader` builds these from `CLLocation`. Nothing downstream of the
/// resampling step ever sees latitude or longitude again — which is the
/// mechanism behind the privacy decision in `iOS.md`, *"lat/lon never leaves
/// the phone"*. It does not leave this file either.
struct RouteFix {
    let lat: Double
    let lon: Double
    let altitude: Double
    let horizontalAccuracy: Double
    let verticalAccuracy: Double
    let timestamp: Date
}

/// One stretch of deck at one gradient, measured in **metres travelled**, not
/// seconds elapsed. See `iOS.md`: replaying a route on a clock while walking
/// slower indoors than out hits the hill late and never finishes it.
struct RouteSegment: Equatable, Codable {
    let startM: Double
    let endM: Double
    let incline: Double

    var lengthM: Double { endM - startM }

    /// `[startM, endM, incline]`.
    ///
    /// Segments are stored and transmitted as bare triples rather than as
    /// objects with keys. A route is twenty to thirty of them and the keys
    /// would be most of the bytes — but the real reason is the far end: this
    /// has to be parsed by Kotlin on the console and by JavaScript in five
    /// separate UIs, and a triple needs no schema in any of them.
    var triple: [Double] { [startM, endM, incline] }

    init(startM: Double, endM: Double, incline: Double) {
        self.startM = startM
        self.endM = endM
        self.incline = incline
    }

    init?(triple t: [Double]) {
        guard t.count == 3 else { return nil }
        self.init(startM: t[0], endM: t[1], incline: t[2])
    }
}

/// A converted route: the profile, plus the numbers needed to judge whether the
/// conversion was any good.
struct RouteProfile {
    let segments: [RouteSegment]
    let distanceM: Double

    /// The compressed grade at each 25 m grid point — the last thing in the
    /// pipeline that is still a *number* rather than a deck instruction.
    ///
    /// Kept because the difficulty dial has to re-enter the pipeline here. It
    /// cannot be applied to `segments`: those have been quantised, and
    /// multiplying a quantised value re-rounds it, so 2% and 3% (one step
    /// apart) become 2% and 4% (two steps apart) at 120%. That discards
    /// hysteresis, the reversal dwell and the one-step comfort cap in a single
    /// multiplication, and it is felt on the belt as a lurch. Found there, on
    /// the first route anyone walked.
    ///
    /// A few hundred doubles for a long walk, and it means the dial works
    /// offline with no second copy of the maths.
    let grades: [Double]

    /// Total climb of the **final quantised plan** — the metres the walker will
    /// actually be made to climb, not the metres GPS thinks were climbed.
    let climbM: Double

    /// What the barometric altimeter recorded, when the workout carried it.
    /// This is the number to trust; `climbM` is the number to check.
    let barometricClimbM: Double?

    /// Set when step 10 rescaled the profile to match the barometer.
    let climbScale: Double

    /// Fixes that survived cleaning, and grid points after resampling. Both are
    /// diagnostics: a route that arrives with 40 usable fixes out of 900 has a
    /// problem no amount of smoothing will fix.
    let usableFixes: Int
    let gridPoints: Int

    var changeCount: Int { segments.count }

    /// The profile as it will be walked at a given multiplier.
    ///
    /// Scales the grades and runs the *same* quantiser, so every guarantee the
    /// unscaled profile has, a scaled one has too. `1.0` returns the stored
    /// segments untouched rather than recomputing an identical answer.
    func at(difficulty: Double) -> [RouteSegment] {
        guard difficulty != 1.0, !grades.isEmpty else { return segments }
        return RouteConverter.plan(grades.map {
            RouteConverter.compress($0 * difficulty)
        }, spacing: RouteConverter.gridM)
    }

    /// The sanity check `iOS.md` names: *"a 5 km walk goes from 200 grid points
    /// to roughly 20–30 actual incline changes — under one change per minute
    /// over half an hour"*, and a final climb within ~15% of the barometer.
    var checkpoint: String {
        let perKm = distanceM > 0 ? Double(changeCount) / (distanceM / 1000) : 0
        var s = String(format: "%d changes over %.2f km (%.1f/km)",
                       changeCount, distanceM / 1000, perKm)
        if let b = barometricClimbM, b > 0 {
            let err = abs(climbM - b) / b * 100
            s += String(format: " · climb %.0f m vs %.0f m barometric (%.0f%%)",
                        climbM, b, err)
            if climbScale != 1 { s += String(format: " · rescaled ×%.2f", climbScale) }
        } else {
            s += String(format: " · climb %.0f m", climbM)
        }
        return s
    }
}

// MARK: - The deck

/// The physical limits, confirmed on the hardware and recorded in `iOS.md`.
enum Deck {
    /// −3% to +12%. Descents are real, just shallow — which is why step 6
    /// compresses rather than clips.
    static let minGrade = -3.0
    static let maxGrade = 12.0

    /// The incline granularity. `ha-treadmill.md`: *"one percent at a time, no
    /// more often than every three seconds"*.
    static let step = 1.0

    /// How far clear of the current incline a grade must go before the deck
    /// moves.
    ///
    /// Swept in `tools/route_check.swift`, which shows a cliff rather than a
    /// gentle trade: a clean 5% hill converts to 49–50 m of climb at 0.8 and
    /// below, and collapses to 40 m at 0.9 as the quantiser turns bistable.
    /// Chatter falls monotonically as the band widens. So the choice is the
    /// widest value on the safe side of the cliff — most chatter suppression
    /// for no bias in climb. Re-read that sweep if the resampler or the filter
    /// changes; it is the only thing holding this number up.
    static let deadband = 0.8

    /// How far the deck must hold its incline before it may reverse direction.
    ///
    /// The deadband alone is not enough, and the phone proved it: a real 5 km
    /// walk with 18 m of climb — an average grade of 0.36%, below the noise
    /// floor — converted to **61 incline changes**, roughly one a minute for an
    /// hour, over ground that is essentially level.
    ///
    /// The cause is not sample noise, which cell averaging already removes.
    /// GPS vertical error drifts with satellite geometry over tens of seconds,
    /// so it is strongly correlated in time, and a drift that persists over
    /// 100 m of walking cannot be told from terrain by any filter. What tells
    /// them apart is *shape*: terrain sustains, drift comes back. Hence a rule
    /// about reversals rather than another attempt to smooth.
    ///
    /// Swept in `tools/route_check.swift` against a drifting-noise model that
    /// reproduces the phone's result. Read that sweep before changing it: the
    /// number trades chatter against how promptly a summit turns into a
    /// descent.
    static let reversalDwellM = 250.0
}

// MARK: - The pipeline

enum RouteConverter {

    /// Distance between grid points, in metres.
    ///
    /// Not taste. At 5 km/h the belt covers ~1.4 m/s, so the deck's 3-second
    /// floor means it can only accept a new incline roughly every 4 m of
    /// travel. Sampling finer is wasted, and a gradient measured over 25 m is
    /// far steadier than one over 5 m.
    static let gridM = 25.0

    /// Run the whole conversion.
    ///
    /// - Parameter barometricClimbM: the workout's own `HKMetadataKeyElevationAscended`.
    ///   Recent Apple Watches measure this with a barometer, which is far
    ///   better at *relative* elevation change than GPS is. When it disagrees
    ///   with the converted profile by more than `climbTolerance`, the profile
    ///   is scaled to match it and re-quantised.
    static func convert(_ fixes: [RouteFix],
                        barometricClimbM: Double? = nil) -> RouteProfile? {

        // 1 & 2
        let clean = usable(fixes)
        guard clean.count >= 2 else { return nil }
        let track = horizontalTrack(clean)
        guard let last = track.last, last.d >= gridM else { return nil }

        // 3
        let grid = resample(track, every: gridM)
        guard grid.count >= 3 else { return nil }

        // 4 & 5 — smooth the *altitude*, then differentiate. Never the other
        // way round: differentiating first and smoothing after amplifies
        // exactly the noise being removed.
        let smoothed = savitzkyGolay(grid)
        let raw = grades(smoothed, spacing: gridM)

        // 6
        let soft = raw.map(compress)

        // 7, 8, 9
        var segments = plan(soft, spacing: gridM)

        // 10 — validate against the barometer, and if the profile disagrees,
        // scale the *raw* grades and rebuild. Two orderings matter here.
        // Scaling the finished plan would multiply values that have already
        // been quantised, producing inclines the deck cannot accept and undoing
        // the hysteresis; scaling after compression would stretch grades that
        // have already been squeezed toward the deck's limits, so the correction
        // would land almost entirely on the gentle middle of the walk. The
        // error being corrected is in the GPS altitudes, which is upstream of
        // both.
        var scale = 1.0
        if let baro = barometricClimbM, baro > 0 {
            let got = climb(of: segments)
            if got > 0, abs(got - baro) / baro > climbTolerance {
                (scale, segments) = fit(raw, to: baro, fallback: segments)
            }
        }

        return RouteProfile(segments: segments,
                            distanceM: last.d,
                            grades: raw.map { $0 * scale },
                            climbM: climb(of: segments),
                            barometricClimbM: barometricClimbM,
                            climbScale: scale,
                            usableFixes: clean.count,
                            gridPoints: grid.count)
    }

    /// Disagree by more than this and the barometer wins.
    static let climbTolerance = 0.15

    // MARK: 1 — reject bad samples

    /// A fix with `verticalAccuracy <= 0` is not merely inaccurate; iOS uses it
    /// to mean *the altitude is invalid*. Passing those through puts arbitrary
    /// numbers into the altitude series, and one of them lands in a smoothing
    /// window seven points wide.
    ///
    /// The thresholds are the ones in `iOS.md` — 10 m vertical, 20 m
    /// horizontal. Both are loose on purpose: under trees a whole walk can sit
    /// at 8 m vertical accuracy, and rejecting it would leave nothing.
    static func usable(_ fixes: [RouteFix]) -> [RouteFix] {
        var out: [RouteFix] = []
        out.reserveCapacity(fixes.count)
        for f in fixes {
            guard f.verticalAccuracy > 0, f.verticalAccuracy <= 10,
                  f.horizontalAccuracy > 0, f.horizontalAccuracy <= 20,
                  f.altitude.isFinite else { continue }
            // Duplicate and non-monotonic timestamps. A route stitched from two
            // sources can arrive out of order, and cumulative distance over an
            // unsorted track counts every jump backwards as more walking.
            if let prev = out.last, f.timestamp <= prev.timestamp { continue }
            out.append(f)
        }
        return out
    }

    // MARK: 2 — cumulative horizontal distance

    /// Grade is rise over *horizontal* run, so the denominator must be
    /// altitude-free.
    ///
    /// The guard that matters is the small-step one. Standing at a crossing for
    /// ninety seconds, GPS wanders by a few metres a second; summed, that
    /// invents a hundred metres of walking that never happened, and every one
    /// of those metres is horizontal distance with no rise against it — a long
    /// artificial flat spliced into the middle of the route.
    ///
    /// `iOS.md` proposes a flat 1–2 m floor for that, and the harness in
    /// `tools/route_check.swift` shows it is not enough: ninety seconds of
    /// wander at a typical 5 m accuracy still invented 64 m. The threshold has
    /// to scale with the device's own statement of how wrong it might be —
    /// two fixes each good to ±5 m sit ~5 m apart while standing perfectly
    /// still, so anything smaller than that cannot be distinguished from noise.
    ///
    /// Real walking is unaffected even though a 1.4 m/s walker moves less than
    /// that between one-second fixes: the anchor only advances when a step is
    /// *accepted*, so genuine travel accumulates against a fixed point until it
    /// clears the threshold. Jitter, having no direction, never does.
    static func horizontalTrack(_ fixes: [RouteFix]) -> [(d: Double, alt: Double)] {
        guard let first = fixes.first else { return [] }
        var out: [(d: Double, alt: Double)] = [(0, first.altitude)]
        var total = 0.0
        var anchor = first
        for f in fixes.dropFirst() {
            let step = haversine(anchor, f)
            let floor = max(2, (anchor.horizontalAccuracy + f.horizontalAccuracy) / 2)
            if step >= floor {
                total += step
                anchor = f
            }
            // Kept either way. A fix that failed the distance test is still a
            // real altitude measurement, and the resampler averages every
            // sample that falls in a cell — so discarding these outright would
            // throw away most of the vertical signal to suppress the horizontal
            // noise. It is only the *distance* that must not advance.
            out.append((total, f.altitude))
        }
        return out
    }

    /// Great-circle distance in metres. See the file header for why this is
    /// here rather than `CLLocation.distance(from:)`.
    static func haversine(_ a: RouteFix, _ b: RouteFix) -> Double {
        let r = 6_371_000.0
        let p1 = a.lat * .pi / 180, p2 = b.lat * .pi / 180
        let dp = (b.lat - a.lat) * .pi / 180
        let dl = (b.lon - a.lon) * .pi / 180
        let h = sin(dp / 2) * sin(dp / 2)
              + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * r * asin(min(1, sqrt(h)))
    }

    // MARK: 3 — resample onto a fixed distance grid

    /// Altitude every `every` metres — the **mean** of every fix that falls in
    /// the cell, not an interpolation between the two nearest.
    ///
    /// The single most effective step in the pipeline: it makes every later
    /// step operate on evenly spaced samples, which is what makes a fixed-width
    /// smoothing filter and a central difference mean anything at all. GPS
    /// fixes arrive on a *time* grid, so a walk that slowed for a hill has its
    /// samples bunched exactly where the gradient is changing fastest.
    ///
    /// Averaging rather than interpolating is the correction the harness forced.
    /// A one-second fix stream lays down roughly eighteen samples in a 25 m
    /// cell; interpolation reads two of them and discards the rest, leaving
    /// enough residual noise that the differentiated grade wandered ±2% — wider
    /// than the whole hysteresis deadband, so the motor chattered on ground
    /// that was genuinely constant. Averaging n samples cuts that by √n, and it
    /// is the cheapest noise reduction available because the samples are
    /// already in hand.
    ///
    /// Interpolation remains the fallback for cells no fix landed in, which is
    /// what a sparse or power-saving route looks like.
    static func resample(_ track: [(d: Double, alt: Double)],
                         every: Double) -> [Double] {
        guard let last = track.last, last.d > 0 else { return [] }
        let cells = Int(last.d / every) + 1

        var sum = [Double](repeating: 0, count: cells)
        var n = [Int](repeating: 0, count: cells)
        for p in track {
            let i = min(cells - 1, max(0, Int((p.d / every).rounded())))
            sum[i] += p.alt
            n[i] += 1
        }

        var out = [Double](repeating: 0, count: cells)
        for i in 0..<cells where n[i] > 0 { out[i] = sum[i] / Double(n[i]) }

        // Empty cells: linear interpolation between the nearest filled
        // neighbours, and the nearest value itself at either end.
        var lastFilled = -1
        for i in 0..<cells where n[i] > 0 {
            if lastFilled >= 0 && i - lastFilled > 1 {
                let a = out[lastFilled], b = out[i]
                for k in (lastFilled + 1)..<i {
                    out[k] = a + (b - a) * Double(k - lastFilled) / Double(i - lastFilled)
                }
            } else if lastFilled < 0 && i > 0 {
                for k in 0..<i { out[k] = out[i] }
            }
            lastFilled = i
        }
        if lastFilled >= 0 && lastFilled < cells - 1 {
            for k in (lastFilled + 1)..<cells { out[k] = out[lastFilled] }
        }
        return out
    }

    // MARK: 4 — smooth the altitude

    /// Savitzky–Golay: a moving least-squares polynomial fit, order 2.
    ///
    /// Chosen over a moving average because it preserves crests. A hill's
    /// summit is exactly where a symmetric average is most wrong — it averages
    /// the approach and the descent and flattens the top — and the summit is
    /// the part of a route a walker remembers.
    ///
    /// Window 7 at 25 m spacing is 175 m of road, which is the scale of a real
    /// undulation rather than of GPS noise.
    ///
    /// Edges shrink the window symmetrically rather than reflecting or padding
    /// the series. A reflected edge invents a mirror-image hill just past the
    /// end of the walk; a shrinking window simply smooths less where there is
    /// less to smooth with. At half-width 1 a quadratic passes exactly through
    /// three points, so the value is returned unchanged — correct, not a
    /// special case.
    static func savitzkyGolay(_ y: [Double]) -> [Double] {
        // Quadratic smoothing coefficients, normalised.
        let w5: [Double] = [-3, 12, 17, 12, -3].map { $0 / 35 }
        let w7: [Double] = [-2, 3, 6, 7, 6, 3, -2].map { $0 / 21 }
        guard y.count >= 5 else { return y }

        var out = y
        for i in y.indices {
            let half = min(i, y.count - 1 - i, 3)
            let w: [Double]
            switch half {
            case 3: w = w7
            case 2: w = w5
            default: continue           // 0 and 1 are returned unchanged
            }
            var acc = 0.0
            for (k, c) in w.enumerated() { acc += c * y[i - half + k] }
            out[i] = acc
        }
        return out
    }

    // MARK: 5 — differentiate

    /// `grade% = 100 × Δaltitude / Δdistance`, central differences.
    ///
    /// Central rather than forward because a forward difference reports the
    /// gradient of the ground *ahead* of the walker as the gradient underneath
    /// them, shifting the whole profile half a grid step early.
    static func grades(_ alt: [Double], spacing: Double) -> [Double] {
        guard alt.count >= 2 else { return [] }
        var out = [Double](repeating: 0, count: alt.count)
        for i in alt.indices {
            if i == 0 {
                out[i] = 100 * (alt[1] - alt[0]) / spacing
            } else if i == alt.count - 1 {
                out[i] = 100 * (alt[i] - alt[i - 1]) / spacing
            } else {
                out[i] = 100 * (alt[i + 1] - alt[i - 1]) / (2 * spacing)
            }
        }
        return out
    }

    // MARK: 6 — compress into the deck's range, don't clip

    /// A hard clamp turns a −9% descent into a cliff edge at −3% and every
    /// steep pitch into the same featureless wall at +12%. `tanh` saturates
    /// smoothly and — the actual point — is very close to the identity near
    /// zero, so the gentle grades that make up most of a walk are reproduced
    /// faithfully and only the extremes bend.
    static func compress(_ g: Double) -> Double {
        g < 0 ? Deck.minGrade * tanh(g / Deck.minGrade)
              : Deck.maxGrade * tanh(g / Deck.maxGrade)
    }

    // MARK: 7, 8, 9 — quantise with hysteresis, rate limit, merge

    /// Turn a per-grid-point grade series into the segments the deck will walk.
    ///
    /// **Hysteresis is the step that matters**, and it is not the same as
    /// rounding. Rounding a profile that hovers at 2.5% gives 2, 3, 2, 3 — the
    /// motor chatters forever over ground that is essentially constant. So the
    /// rule is a deadband against the *current* incline: move only when the
    /// grade has gone a full step clear of where the deck already is. Standing
    /// at 2%, it takes 3.0% to go up and 1.0% to come down.
    ///
    /// Then the comfort limit. The hardware allows 1% every 3 s, but a walker
    /// feels anything more than 1% at a time as a step in the ground, so the
    /// incline moves at most one step per grid point. At 25 m and 5 km/h that
    /// is one step per ~18 s, comfortably inside the motor's floor — and it is
    /// what a real hill does anyway, since you ramp into it.
    static func plan(_ grades: [Double], spacing: Double,
                     deadband: Double = Deck.deadband,
                     dwell: Double = Deck.reversalDwellM) -> [RouteSegment] {
        guard !grades.isEmpty else { return [] }

        var current = (grades[0] / Deck.step).rounded() * Deck.step
        current = min(max(current, Deck.minGrade), Deck.maxGrade)

        var lastDirection = 0
        var lastChangeAt = -Double.greatestFiniteMagnitude

        var out: [RouteSegment] = []
        for (i, g) in grades.enumerated() {
            let here = Double(i) * spacing

            var want = 0
            if g >= current + deadband { want = 1 }
            else if g <= current - deadband { want = -1 }

            if want != 0 {
                // The distinction that makes a route feel like ground instead
                // of a machine hunting: a hill is a *sustained* excursion, and
                // chatter is a change that comes straight back. So continuing
                // in the same direction is free — that is a ramp into a climb,
                // and it must stay free or the comfort cap above could never
                // walk the deck up a real hill one step at a time. Reversing is
                // what has to be earned, by holding the current incline for a
                // distance first.
                let reversing = lastDirection != 0 && want != lastDirection
                if !reversing || here - lastChangeAt >= dwell {
                    current += Double(want) * Deck.step
                    lastDirection = want
                    lastChangeAt = here
                }
            }
            current = min(max(current, Deck.minGrade), Deck.maxGrade)

            let start = Double(i) * spacing
            // 9 — merge equal segments. Done as we go rather than as a pass
            // afterwards; the result is identical and there is no intermediate
            // array of 200 single-point segments to reason about.
            if let prev = out.last, prev.incline == current {
                out[out.count - 1] = RouteSegment(startM: prev.startM,
                                                  endM: start + spacing,
                                                  incline: current)
            } else {
                out.append(RouteSegment(startM: start,
                                        endM: start + spacing,
                                        incline: current))
            }
        }
        return out
    }

    // MARK: 10 — the number to check everything against

    /// Find the scale factor whose **quantised** profile climbs closest to the
    /// barometer, by sweeping candidates and rebuilding each one.
    ///
    /// A single `baro / measured` correction is the obvious implementation and
    /// it does not work, because the thing being corrected is quantised to 1%
    /// afterwards. On a uniform 2.7% hill the achievable climbs are a ladder —
    /// 2% or 3%, nothing between — so a 1.33× correction moved the grade from
    /// 2.7% to 3.6%, which still rounds to 3%, and the profile came out
    /// byte-identical while reporting that it had been rescaled. Sweeping
    /// evaluates the ladder instead of assuming it is continuous, and on that
    /// same hill it finds the 1.5× that reaches the next rung.
    ///
    /// Bounded at half and double. Beyond that the disagreement is not a scale
    /// error — it is a route whose GPS altitudes are unusable — and stretching
    /// it further would invent a hill to satisfy a number.
    private static func fit(_ raw: [Double], to baro: Double,
                            fallback: [RouteSegment]) -> (Double, [RouteSegment]) {
        var bestScale = 1.0
        var bestPlan = fallback
        var bestErr = abs(climb(of: fallback) - baro)

        for k in 0...60 {
            let s = 0.5 * pow(4.0, Double(k) / 60)          // 0.5 … 2.0
            let candidate = plan(raw.map { compress($0 * s) }, spacing: gridM)
            let err = abs(climb(of: candidate) - baro)
            // Strict improvement, so a tie keeps the scale nearest 1.
            if err < bestErr - 1e-9 {
                bestErr = err
                bestScale = s
                bestPlan = candidate
            }
        }
        return (bestScale, bestPlan)
    }

    /// Metres climbed by the finished plan: rise is gradient × run, summed over
    /// the segments that go up. Descents do not subtract — this is *ascent*,
    /// the same quantity the watch's barometer reports.
    static func climb(of segments: [RouteSegment]) -> Double {
        segments.reduce(0) { acc, s in
            s.incline > 0 ? acc + s.lengthM * s.incline / 100 : acc
        }
    }
}
