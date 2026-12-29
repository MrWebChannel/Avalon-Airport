// Map
// Does: Draws Orbit: waiting actions circling the destination on three rings.
// Domain: WaitingAction, BTS3Ring
// Interactions: I-19

#if canImport(SwiftUI)
import SwiftUI
import Model

// BTS3 Orbit (build 14). Three rings named by who acts next: outer = outside providers, middle = orgs
// (crew and pilots), inner = captains and passengers. Each dot is a waiting action, coloured by its
// journey and labelled journey letter + flight number (e.g. D3). Angle = legs left, counted backward
// from LAND at 12 o'clock. Shared with Apple TV and Apple Watch.

/// One dot.
public struct OrbitDot: Identifiable, Hashable, Sendable {
    public var id: String
    public var label: String
    public var ring: BTS3Ring
    public var legsToLand: Int
    public var journeyIndex: Int
    /// Build 27: how long this action has waited. Longer waits drift faster, with a longer trail.
    public var waitingDays: Double

    public init(id: String, label: String, ring: BTS3Ring, legsToLand: Int, journeyIndex: Int, waitingDays: Double = 0) {
        self.id = id; self.label = label; self.ring = ring; self.legsToLand = legsToLand; self.journeyIndex = journeyIndex
        self.waitingDays = waitingDays
    }
}

/// The colors of the rings and journeys.
public enum OrbitColors {
    /// A ring's color.
    public static func ring(_ r: BTS3Ring) -> Color {
        switch r {
        case .outer: return AvalonPalette.slate
        case .middle: return AvalonPalette.teal
        case .inner: return AvalonPalette.gold
        }
    }

    /// Journey colours; none of them is a ring colour, so a dot never blends into its band.
    public static let journeys: [Color] = [
        Color(red: 0.40, green: 0.62, blue: 0.95),  // blue
        Color(red: 0.56, green: 0.50, blue: 0.93),  // purple
        Color(red: 0.85, green: 0.00, blue: 0.39),  // magenta
        Color(red: 0.99, green: 0.62, blue: 0.30),  // orange
        Color(red: 0.18, green: 0.78, blue: 0.36),  // green
        Color(red: 0.95, green: 0.40, blue: 0.40)   // coral
    ]

    /// A journey's color.
    public static func journey(_ index: Int) -> Color { journeys[((index % journeys.count) + journeys.count) % journeys.count] }
}

/// Build 27: broad coloured tracks shaped as ellipses, tilted slightly for depth, filling the space they're
/// given. Each dot sits inside its ring's track at its legs-to-land angle (LAND at the top) and drifts gently
/// along the track around that spot: faster, with a longer trail, the longer the action has waited. With
/// Reduce Motion on, dots stay still and the trail length alone shows the wait.
public struct OrbitView: View {
    public var dots: [OrbitDot]
    public var captain: String
    public var selectedId: String?
    public var onSelect: ((String) -> Void)?
    /// Width ÷ height of the ellipses.
    public var aspect: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(dots: [OrbitDot], captain: String, selectedId: String? = nil, aspect: CGFloat = 1.35,
                onSelect: ((String) -> Void)? = nil) {
        self.dots = dots; self.captain = captain; self.selectedId = selectedId; self.aspect = aspect; self.onSelect = onSelect
    }

    private static let tilt = -12.0 * Double.pi / 180

    private var maxLegs: Int { max(dots.map(\.legsToLand).max() ?? 4, 4) }
    private var stepDegrees: Double { min(45, 320 / Double(maxLegs)) }

    /// Centre line of each track, as a share of the outer half-axes.
    private func scale(_ ring: BTS3Ring) -> CGFloat {
        switch ring {
        case .outer: return 0.84
        case .middle: return 0.60
        case .inner: return 0.36
        }
    }

    private func count(_ ring: BTS3Ring) -> Int { dots.filter { $0.ring == ring }.count }

    /// A point on a ring's (untilted) ellipse at an angle from the top, then tilted around the centre.
    private func point(_ ring: BTS3Ring, degrees: Double, rx: CGFloat, ry: CGFloat, center: CGPoint) -> CGPoint {
        let t = degrees * .pi / 180
        let x = -rx * scale(ring) * CGFloat(sin(t))
        let y = -ry * scale(ring) * CGFloat(cos(t))
        let c = CGFloat(cos(Self.tilt)), s = CGFloat(sin(Self.tilt))
        return CGPoint(x: center.x + x * c - y * s, y: center.y + x * s + y * c)
    }

    private func homeDegrees(_ dot: OrbitDot) -> Double {
        let siblings = dots.filter { $0.ring == dot.ring && $0.legsToLand == dot.legsToLand }
        let n = siblings.firstIndex(of: dot) ?? 0
        let spread = Double(n) - Double(siblings.count - 1) / 2
        return Double(dot.legsToLand) * stepDegrees + spread * 9
    }

    /// Sway speed (radians per second) and trail length grow with the wait.
    private func speed(_ dot: OrbitDot) -> Double { 0.35 + min(dot.waitingDays, 14) * 0.12 }
    private func trail(_ dot: OrbitDot) -> Int { min(Int(dot.waitingDays / 2), 4) }
    private func phase(_ dot: OrbitDot) -> Double { Double(abs(dot.id.hashValue % 628)) / 100 }

    public var body: some View {
        GeometryReader { geo in
            let rx = geo.size.width / 2 * 0.96
            let ry = min(geo.size.height / 2 * 0.92, rx / aspect * 1.05)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let band = min(rx, ry) * 0.21
            ZStack {
                bands(rx: rx, ry: ry, band: band, center: center)
                landLine(rx: rx, ry: ry, center: center)
                ringLabels(rx: rx, ry: ry, band: band, center: center)
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
                    let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                    // Build 28: one layer the size of the view, so every dot is placed in the same space.
                    ZStack(alignment: .topLeading) {
                        dotLayer(rx: rx, ry: ry, side: min(rx, ry) * 2, center: center, time: t)
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                hub(size: min(rx, ry) * 0.42).position(center)
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Orbit: \(count(.outer)) waiting on outside providers, \(count(.middle)) on organizations, \(count(.inner)) on captains and passengers")
    }

    @ViewBuilder private func bands(rx: CGFloat, ry: CGFloat, band: CGFloat, center: CGPoint) -> some View {
        ForEach(BTS3Ring.allCases, id: \.self) { ring in
            Ellipse()
                .stroke(OrbitColors.ring(ring).opacity(0.28), lineWidth: band)
                .frame(width: rx * scale(ring) * 2, height: ry * scale(ring) * 2)
                .rotationEffect(.radians(Self.tilt))
                .position(center)
        }
    }

    @ViewBuilder private func landLine(rx: CGFloat, ry: CGFloat, center: CGPoint) -> some View {
        let from = point(.inner, degrees: 0, rx: rx * 0.55, ry: ry * 0.55, center: center)
        let to = point(.outer, degrees: 0, rx: rx * 1.12, ry: ry * 1.12, center: center)
        Path { p in p.move(to: from); p.addLine(to: to) }
            .stroke(AvalonPalette.gold, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
        Text("LAND")
            .font(.caption2.bold())
            .foregroundStyle(AvalonPalette.navy)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(AvalonPalette.gold, in: RoundedRectangle(cornerRadius: 5))
            .position(to)
    }

    @ViewBuilder private func ringLabels(rx: CGFloat, ry: CGFloat, band: CGFloat, center: CGPoint) -> some View {
        ForEach(BTS3Ring.allCases, id: \.self) { ring in
            Text("\(ring.title.uppercased()) · \(count(ring))")
                .font(.system(size: max(min(rx, ry) * 0.045, 8), weight: .heavy))
                .foregroundStyle(OrbitColors.ring(ring))
                .fixedSize()
                .position(point(ring, degrees: -28, rx: rx, ry: ry, center: center))
        }
    }

    @ViewBuilder private func dotLayer(rx: CGFloat, ry: CGFloat, side: CGFloat, center: CGPoint, time: Double) -> some View {
        let d = max(side * 0.075, 22)
        // Trails first (underneath), then the dots, all as siblings in the same layer.
        ForEach(dots) { dot in
            ForEach(0..<trail(dot), id: \.self) { k in
                Circle()
                    .fill(OrbitColors.journey(dot.journeyIndex).opacity(0.45 - Double(k) * 0.1))
                    .frame(width: d * (0.5 - CGFloat(k) * 0.08), height: d * (0.5 - CGFloat(k) * 0.08))
                    .position(point(dot.ring, degrees: trailDegrees(dot, k, time), rx: rx, ry: ry, center: center))
            }
        }
        ForEach(dots) { dot in
            Button {
                onSelect?(dot.id)
            } label: {
                Text(dot.label)
                    .font(.system(size: d * 0.36, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: d, height: d)
                    .background(OrbitColors.journey(dot.journeyIndex), in: Circle())
                    .overlay(Circle().stroke(dot.id == selectedId ? Color.white : Color.clear, lineWidth: 3).padding(-4))
            }
            .buttonStyle(.plain)
            .position(point(dot.ring, degrees: swayDegrees(dot, time), rx: rx, ry: ry, center: center))
            .accessibilityLabel("\(dot.label), \(dot.legsToLand) legs to land, \(dot.ring.title), waiting \(Int(dot.waitingDays)) days")
        }
    }

    private func swayDegrees(_ dot: OrbitDot, _ time: Double) -> Double {
        let home = homeDegrees(dot)
        return reduceMotion ? home : home + 7 * sin(time * speed(dot) + phase(dot))
    }

    private func trailDegrees(_ dot: OrbitDot, _ k: Int, _ time: Double) -> Double {
        reduceMotion ? homeDegrees(dot) - Double(k + 1) * 4 : swayDegrees(dot, time - Double(k + 1) * 0.18)
    }

    private func hub(size: CGFloat) -> some View {
        VStack(spacing: 2) {
            Text("CAPTAIN").font(.system(size: max(size * 0.12, 8), weight: .heavy)).foregroundStyle(AvalonPalette.gold)
            Text(captain).font(.system(size: max(size * 0.12, 8))).foregroundStyle(.white).lineLimit(1)
        }
        .frame(width: size, height: size)
        .background(AvalonPalette.navy, in: Circle())
    }
}
#endif
