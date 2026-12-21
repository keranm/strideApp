//
//  Energy.swift
//  Active energy from belt speed and grade: the ACSM treadmill equations.
//
//  The board reports calories, but it doesn't know who is walking. The phone
//  does, so it works energy out from your weight, second by second.
//
//  ACSM's Guidelines for Exercise Testing and Prescription, metabolic equations:
//    walking  VO2 = 0.1·S + 1.8·S·G + 3.5
//    running  VO2 = 0.2·S + 0.9·S·G + 3.5
//  S is speed in m/min, G is grade as a fraction, VO2 in ml/kg/min. 3.5 is the
//  resting part, which we drop: Health's active energy excludes resting energy.
//  ACSM gives walking up to about 6 km/h and running from about 8 km/h; between
//  them we blend linearly. Declines are treated as flat, because the
//  equations aren't valid downhill.
//

import Foundation

nonisolated enum Energy {
    static let walkingUpToKph = 6.0
    static let runningFromKph = 8.0
    /// kcal per litre of oxygen.
    static let kcalPerLitreO2 = 5.0

    /// Net (active) oxygen cost, ml/kg/min.
    static func netVO2(speedKph: Double, gradePct: Double) -> Double {
        guard speedKph > 0 else { return 0 }
        let s = speedKph * 1000 / 60
        let g = max(gradePct, 0) / 100
        let walking = 0.1 * s + 1.8 * s * g
        let running = 0.2 * s + 0.9 * s * g
        switch speedKph {
        case ..<walkingUpToKph: return walking
        case runningFromKph...: return running
        default:
            let k = (speedKph - walkingUpToKph) / (runningFromKph - walkingUpToKph)
            return walking + (running - walking) * k
        }
    }

    /// Active kcal for one second at this speed and grade.
    static func kcalPerSecond(speedKph: Double, gradePct: Double, weightKg: Double) -> Double {
        netVO2(speedKph: speedKph, gradePct: gradePct) * weightKg / 1000 * kcalPerLitreO2 / 60
    }
}
