//
//  Theme.swift
//  The console's "original" palette, and the small pieces every screen shares.
//

import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    static let ground = Color(hex: 0x050B1F)
    static let card = Color(hex: 0x0A1533)
    static let raised = Color(hex: 0x0F1D44)
    static let ink = Color(hex: 0xEAF0FF)
    static let inkSecondary = Color(hex: 0x9FB0DB)
    static let inkSoft = Color(hex: 0xB6C3E6)
    static let accent = Color(hex: 0x39E0FF)
    static let warm = Color(hex: 0xFF9D3C)
    static let good = Color(hex: 0x30D158)
    static let alert = Color(hex: 0xFF5C7A)
    static let rule = Color(hex: 0x1E3068)
    static let dimBar = Color(hex: 0x2A3D70)
}

enum Motion {
    /// Strong ease-out for things arriving: cubic-bezier(0.23, 1, 0.32, 1).
    static func out(_ duration: Double = 0.3) -> Animation { .timingCurve(0.23, 1, 0.32, 1, duration: duration) }
    /// iOS drawer curve, for sheets and larger moves.
    static func drawer(_ duration: Double = 0.45) -> Animation { .timingCurve(0.32, 0.72, 0, 1, duration: duration) }
    /// Stagger between items arriving together.
    static let stagger = 0.045
}

// MARK: - Card

struct CardStyle: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: .rect(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.accent.opacity(0.09)))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardStyle(padding: padding)) }

    /// Settles in from 8 pt below, `index` steps after the first item.
    func rise(_ index: Int) -> some View { modifier(Rise(index: index)) }
}

struct Rise: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 8)
            .onAppear {
                withAnimation(Motion.out().delay(Double(index) * Motion.stagger)) { shown = true }
            }
    }
}

// MARK: - Feature tile

/// One of the generated feature icons, on its own navy tile.
struct FeatureTile: View {
    let name: String
    var size: CGFloat = 36

    /// The art sits in the middle of its square; each zoom makes it fill the tile.
    private var zoom: CGFloat {
        switch name {
        case "IconHealth": 1.8
        case "IconWatch": 1.22
        case "IconCamera": 1.55
        case "IconRoutes": 1.25
        case "IconTreadmill": 1.65
        case "IconMetronome": 1.5
        default: 1
        }
    }

    var body: some View {
        Image(name)
            .resizable()
            .scaledToFill()
            .scaleEffect(zoom)
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: size * 0.28))
            .overlay(RoundedRectangle(cornerRadius: size * 0.28).strokeBorder(Color.accent.opacity(0.12)))
            .accessibilityHidden(true)
    }
}

// MARK: - Live dot

/// Green when the treadmill answers, with a ring that leaves it now and then.
struct LiveDot: View {
    var color: Color = .good
    var live = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .background {
                if live && !reduceMotion {
                    TimelineView(.animation) { context in
                        let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2
                        let eased = 1 - pow(1 - phase, 3)
                        Circle()
                            .fill(color)
                            .scaleEffect(1 + 2.2 * eased)
                            .opacity(0.7 * (1 - eased))
                    }
                }
            }
    }
}

// MARK: - Sync badge

struct SyncBadge: View {
    let state: SyncState

    var body: some View {
        ZStack {
            switch state {
            case .syncing:
                Circle().fill(Color.accent.opacity(0.14))
                ProgressView().controlSize(.mini).tint(.accent)
            case .inHealth:
                Circle().fill(Color.good.opacity(0.16))
                Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Color.good)
            case .onPhone:
                Circle().fill(Color.raised)
                Image(systemName: "iphone").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.inkSecondary)
            case .failed:
                Circle().fill(Color.warm.opacity(0.16))
                Image(systemName: "exclamationmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Color.warm)
            }
        }
        .frame(width: 24, height: 24)
        .transition(.scale(scale: 0.92).combined(with: .opacity))
        .animation(Motion.out(0.26), value: state)
        .accessibilityElement()
        .accessibilityLabel(label)
    }

    private var label: String {
        switch state {
        case .syncing: "Syncing"
        case .inHealth: "In Apple Health"
        case .onPhone: "Saved on this phone"
        case .failed: "Not saved to Health"
        }
    }
}

// MARK: - Sparkline

/// A walk's incline, drawn left to right the first time it appears.
struct Sparkline: View {
    let values: [Double]
    var color: Color = .accent
    var delay: Double = 0
    @State private var drawn: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let lo = values.min() ?? 0, hi = max((values.max() ?? 1), lo + 1)
            Path { path in
                guard values.count > 1 else { return }
                for (i, v) in values.enumerated() {
                    let x = geo.size.width * CGFloat(i) / CGFloat(values.count - 1)
                    let y = geo.size.height * (1 - CGFloat((v - lo) / (hi - lo))) * 0.9 + geo.size.height * 0.05
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .trim(from: 0, to: drawn)
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
        .onAppear {
            if reduceMotion { drawn = 1 } else { withAnimation(Motion.out(0.9).delay(delay)) { drawn = 1 } }
        }
    }
}

// MARK: - Formatting

enum Format {
    static func km(_ m: Double) -> String { String(format: "%.1f", m / 1000) }
    static func duration(_ s: Double) -> String {
        let total = Int(s.rounded())
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
    }
    static func day(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        if let days = Calendar.current.dateComponents([.day], from: date, to: .now).day, days < 7 {
            return date.formatted(.dateTime.weekday(.abbreviated))
        }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}
