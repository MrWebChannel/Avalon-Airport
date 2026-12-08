#if canImport(SwiftUI)
import SwiftUI
import Model

// BTS3 Orbit (build 14). Three rings named by who acts next: outer = outside providers, middle = orgs
// (crew and pilots), inner = captains and passengers. Each dot is a waiting action, coloured by its
// journey and labelled journey letter + flight number (e.g. D3). Angle = legs left, counted backward
// from LAND at 12 o'clock. Shared with Apple TV and Apple Watch.

public struct OrbitDot: Identifiable, Hashable, Sendable {
    public var id: String
    public var label: String
    public var ring: BTS3Ring
    public var legsToLand: Int
    public var journeyIndex: Int

    public init(id: String, label: String, ring: BTS3Ring, legsToLand: Int, journeyIndex: Int) {
        self.id = id; self.label = label; self.ring = ring; self.legsToLand = legsToLand; self.journeyIndex = journeyIndex
    }
}

public enum OrbitColors {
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

    public static func journey(_ index: Int) -> Color { journeys[((index % journeys.count) + journeys.count) % journeys.count] }
}

public struct OrbitView: View {
    public var dots: [OrbitDot]
    public var captain: String
    public var selectedId: String?
    public var onSelect: ((String) -> Void)?

    public init(dots: [OrbitDot], captain: String, selectedId: String? = nil, onSelect: ((String) -> Void)? = nil) {
        self.dots = dots; self.captain = captain; self.selectedId = selectedId; self.onSelect = onSelect
    }

    private var maxLegs: Int { max(dots.map(\.legsToLand).max() ?? 4, 4) }
    private var stepDegrees: Double { min(45, 320 / Double(maxLegs)) }

    private func radius(_ ring: BTS3Ring, _ side: CGFloat) -> CGFloat {
        switch ring {
        case .outer: return side * 0.40
        case .middle: return side * 0.285
        case .inner: return side * 0.17
        }
    }

    private func count(_ ring: BTS3Ring) -> Int { dots.filter { $0.ring == ring }.count }

    /// Dots at the same ring and distance fan out a little so none hides another.
    private func position(of dot: OrbitDot, side: CGFloat, center: CGPoint) -> CGPoint {
        let siblings = dots.filter { $0.ring == dot.ring && $0.legsToLand == dot.legsToLand }
        let n = siblings.firstIndex(of: dot) ?? 0
        let spread = Double(n) - Double(siblings.count - 1) / 2
        let degrees = Double(dot.legsToLand) * stepDegrees + spread * 9
        let theta = degrees * .pi / 180
        let r = radius(dot.ring, side)
        return CGPoint(x: center.x - r * CGFloat(sin(theta)), y: center.y - r * CGFloat(cos(theta)))
    }

    public var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                bands(side: side, center: center)
                landLine(side: side, center: center)
                ringLabels(side: side, center: center)
                dotLayer(side: side, center: center)
                hub(side: side).position(center)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Orbit: \(count(.outer)) waiting on outside providers, \(count(.middle)) on organizations, \(count(.inner)) on captains and passengers")
    }

    @ViewBuilder private func bands(side: CGFloat, center: CGPoint) -> some View {
        ForEach(BTS3Ring.allCases, id: \.self) { ring in
            Circle()
                .stroke(OrbitColors.ring(ring).opacity(0.28), lineWidth: side * 0.105)
                .frame(width: radius(ring, side) * 2, height: radius(ring, side) * 2)
                .position(center)
        }
    }

    @ViewBuilder private func landLine(side: CGFloat, center: CGPoint) -> some View {
        Path { p in
            p.move(to: CGPoint(x: center.x, y: center.y - side * 0.11))
            p.addLine(to: CGPoint(x: center.x, y: center.y - side * 0.46))
        }
        .stroke(AvalonPalette.gold, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
        Text("LAND")
            .font(.caption2.bold())
            .foregroundStyle(AvalonPalette.navy)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(AvalonPalette.gold, in: RoundedRectangle(cornerRadius: 5))
            .position(x: center.x, y: center.y - side * 0.475)
    }

    @ViewBuilder private func ringLabels(side: CGFloat, center: CGPoint) -> some View {
        ForEach(BTS3Ring.allCases, id: \.self) { ring in
            Text("\(ring.title.uppercased()) · \(count(ring))")
                .font(.system(size: max(side * 0.018, 8), weight: .heavy))
                .foregroundStyle(OrbitColors.ring(ring))
                .fixedSize()
                .position(x: center.x + side * 0.012, y: center.y - radius(ring, side))
                .offset(x: side * 0.12)
        }
    }

    @ViewBuilder private func dotLayer(side: CGFloat, center: CGPoint) -> some View {
        let d = max(side * 0.065, 22)
        ForEach(dots) { dot in
            let p = position(of: dot, side: side, center: center)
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
            .position(p)
            .accessibilityLabel("\(dot.label), \(dot.legsToLand) legs to land, \(dot.ring.title)")
        }
    }

    private func hub(side: CGFloat) -> some View {
        VStack(spacing: 2) {
            Text("CAPTAIN").font(.system(size: max(side * 0.02, 8), weight: .heavy)).foregroundStyle(AvalonPalette.gold)
            Text(captain).font(.system(size: max(side * 0.02, 8))).foregroundStyle(.white).lineLimit(1)
        }
        .frame(width: side * 0.17, height: side * 0.17)
        .background(AvalonPalette.navy, in: Circle())
    }
}
#endif
