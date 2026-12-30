// Map
// Does: Draws the Altitude chart and the dials.
// Domain: JourneyInstruments
// Interactions: I-19

#if canImport(SwiftUI)
import SwiftUI
import Model

// Build 20: Altitude v2, the journey instrument panel (spec: "Journey instruments").
// Altitude = coordination complexity per Waypoint (FL1 green to FL5 red). Fog = what is going wrong.
// Dials split into thirds: Fuel (schedule buffer), Airspeed (everyone else's turnaround),
// Tachometer (the Captain's turnaround). Each instrument has one meaning; they are never added together.

/// One leg on the Altitude chart.
public struct InstrumentLeg: Identifiable, Hashable, Sendable {
    /// Whether the leg is behind, now or ahead.
    public enum State: String, Hashable, Sendable { case flown, current, ahead }
    public var id: String
    public var title: String
    /// 1...5
    public var level: Int
    /// "attorney, county office, you"
    public var hands: String
    public var state: State
    /// Causes of fog on this leg; empty = clear.
    public var fog: [String]

    public init(id: String, title: String, level: Int, hands: String, state: State, fog: [String]) {
        self.id = id; self.title = title; self.level = min(max(level, 1), 5); self.hands = hands
        self.state = state; self.fog = fog
    }
}

/// Green to red, by complexity.
public enum FlightLevelColors {
    /// The color for a level from 1 to 5.
    public static func color(_ level: Int) -> Color {
        switch level {
        case 1: return Color(red: 0.18, green: 0.78, blue: 0.36)
        case 2: return Color(red: 0.64, green: 0.84, blue: 0.36)
        case 3: return Color(red: 1.00, green: 0.86, blue: 0.29)
        case 4: return Color(red: 0.99, green: 0.62, blue: 0.30)
        default: return Color(red: 1.00, green: 0.39, blue: 0.39)
        }
    }
}

/// The chart of how complex each leg is.
public struct ComplexityChartView: View {
    public var legs: [InstrumentLeg]
    public var destination: String
    @State private var fogShownFor: String?

    public init(legs: [InstrumentLeg], destination: String) { self.legs = legs; self.destination = destination }

    private let margin: CGFloat = 56

    private func x(_ i: Int, _ size: CGSize) -> CGFloat {
        margin + (size.width - margin - 20) * CGFloat(i + 1) / CGFloat(legs.count + 1)
    }
    private func ground(_ size: CGSize) -> CGFloat { size.height * 0.80 }
    private func y(level: Int, _ size: CGSize) -> CGFloat {
        let top = size.height * 0.10
        let fl1 = size.height * 0.68
        return fl1 - (fl1 - top) * CGFloat(level - 1) / 4
    }
    private var currentIndex: Int? { legs.firstIndex { $0.state != .flown } }

    public var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                fogLayer(size)
                grid(size)
                axisLabel(size)
                pathLayer(size)
                leaders(size)
                points(size)
                labels(size)
                plane(size)
                fogCard(size)
            }
        }
        // Build 30: instruments stay dark in light mode.
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private func grid(_ size: CGSize) -> some View {
        ForEach(1...5, id: \.self) { level in
            let yy = y(level: level, size)
            Path { p in p.move(to: CGPoint(x: margin, y: yy)); p.addLine(to: CGPoint(x: size.width - 10, y: yy)) }
                .stroke(FlightLevelColors.color(level).opacity(0.55), lineWidth: 1)
            Text("FL\(level)").font(.caption2.monospaced().bold()).foregroundStyle(FlightLevelColors.color(level))
                .position(x: margin - 16, y: yy)
        }
        Path { p in p.move(to: CGPoint(x: margin, y: ground(size))); p.addLine(to: CGPoint(x: size.width - 10, y: ground(size))) }
            .stroke(Color.gray.opacity(0.5), lineWidth: 2)
        Text("GND").font(.caption2.monospaced()).foregroundStyle(.gray).position(x: margin - 16, y: ground(size))
    }

    private func axisLabel(_ size: CGSize) -> some View {
        Text("COMPLEXITY ↑")
            .font(.caption2.bold()).kerning(2).foregroundStyle(.secondary)
            .fixedSize()
            .rotationEffect(.degrees(-90))
            .position(x: 10, y: (y(level: 5, size) + y(level: 1, size)) / 2)
    }

    private func linePoints(_ size: CGSize) -> [CGPoint] {
        var pts = [CGPoint(x: margin + 6, y: ground(size))]
        for (i, leg) in legs.enumerated() { pts.append(CGPoint(x: x(i, size), y: y(level: leg.level, size))) }
        pts.append(CGPoint(x: size.width - 20, y: ground(size)))
        return pts
    }

    private func smooth(_ pts: [CGPoint], from a: Int, to b: Int) -> Path {
        Path { p in
            guard a < b, b < pts.count else { return }
            p.move(to: pts[a])
            for i in a..<b {
                let p0 = pts[i], p1 = pts[i + 1]
                let mx = (p0.x + p1.x) / 2
                p.addCurve(to: p1, control1: CGPoint(x: mx, y: p0.y), control2: CGPoint(x: mx, y: p1.y))
            }
        }
    }

    @ViewBuilder private func pathLayer(_ size: CGSize) -> some View {
        let pts = linePoints(size)
        let split = (currentIndex ?? legs.count) + 1   // point index of the current leg (0 is boarding)
        smooth(pts, from: 0, to: min(split, pts.count - 1))
            .stroke(AvalonPalette.teal, style: StrokeStyle(lineWidth: 5, lineCap: .round))
        smooth(pts, from: min(split, pts.count - 1), to: pts.count - 1)
            .stroke(Color.gray, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [9, 8]))
    }

    @ViewBuilder private func leaders(_ size: CGSize) -> some View {
        ForEach(Array(legs.enumerated()), id: \.element.id) { i, leg in
            Path { p in
                p.move(to: CGPoint(x: x(i, size), y: y(level: leg.level, size) + 12))
                p.addLine(to: CGPoint(x: x(i, size), y: ground(size) + 12))
            }
            .stroke(Color.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
        }
    }

    @ViewBuilder private func points(_ size: CGSize) -> some View {
        ForEach(Array(legs.enumerated()), id: \.element.id) { i, leg in
            let p = CGPoint(x: x(i, size), y: y(level: leg.level, size))
            switch leg.state {
            case .flown: Circle().fill(AvalonPalette.teal).frame(width: 16, height: 16).position(p)
            case .current:
                ZStack {
                    Circle().stroke(AvalonPalette.gold, lineWidth: 3).frame(width: 26, height: 26)
                    Circle().fill(AvalonPalette.gold).frame(width: 11, height: 11)
                }.position(p)
            case .ahead:
                Circle().fill(Color.black.opacity(0.4)).overlay(Circle().stroke(Color.gray, lineWidth: 2))
                    .frame(width: 16, height: 16).position(p)
            }
        }
        RoundedRectangle(cornerRadius: 5).stroke(AvalonPalette.gold, lineWidth: 3).frame(width: 24, height: 24)
            .position(x: size.width - 20, y: ground(size))
    }

    @ViewBuilder private func labels(_ size: CGSize) -> some View {
        let width = max((size.width - margin) / CGFloat(legs.count + 1), 70)
        ForEach(Array(legs.enumerated()), id: \.element.id) { i, leg in
            VStack(spacing: 2) {
                Text(leg.title).font(.caption.bold()).lineLimit(1)
                Text("FL\(leg.level) · \(leg.hands)").font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).lineLimit(2)
            }
            .frame(width: width)
            .position(x: x(i, size), y: ground(size) + 34)
        }
        Text("Land").font(.caption.bold()).foregroundStyle(AvalonPalette.gold)
            .position(x: size.width - 20, y: ground(size) + 26)
    }

    @ViewBuilder private func plane(_ size: CGSize) -> some View {
        if let c = currentIndex {
            Image(systemName: "airplane").font(.title2).foregroundStyle(AvalonPalette.gold)
                .position(x: x(c, size), y: y(level: legs[c].level, size) - 24)
        }
    }

    /// Haze behind the path; tap it for its causes.
    @ViewBuilder private func fogLayer(_ size: CGSize) -> some View {
        ForEach(Array(legs.enumerated()), id: \.element.id) { i, leg in
            if !leg.fog.isEmpty {
                let r = CGFloat(70 + 30 * min(leg.fog.count, 4))
                Ellipse()
                    .fill(RadialGradient(colors: [Color.gray.opacity(0.10 + 0.08 * Double(min(leg.fog.count, 4))), .clear],
                                         center: .center, startRadius: 0, endRadius: r))
                    .frame(width: r * 2, height: r * 1.5)
                    .position(x: x(i, size), y: y(level: leg.level, size))
                    .contentShape(Ellipse())
                    .onTapGesture { fogShownFor = (fogShownFor == leg.id) ? nil : leg.id }
                    .accessibilityLabel("Fog over \(leg.title): \(leg.fog.joined(separator: ", "))")
            }
        }
    }

    @ViewBuilder private func fogCard(_ size: CGSize) -> some View {
        if let id = fogShownFor, let i = legs.firstIndex(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 4) {
                Text("FOG OVER \(legs[i].title.uppercased())").font(.caption2.bold()).foregroundStyle(.secondary)
                ForEach(legs[i].fog, id: \.self) { Text("• \($0)").font(.caption) }
            }
            .padding(10)
            .frame(width: 240, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .position(x: min(max(x(i, size) + 130, 140), size.width - 130), y: max(y(level: legs[i].level, size) - 40, 50))
            .onTapGesture { fogShownFor = nil }
        }
    }
}

// MARK: - Dials

/// Where a dial's needle points, and its label.
public struct DialReading: Hashable, Sendable {
    /// Needle position, 0 = left end, 1 = right end.
    public var fraction: Double
    public var value: String
    public var detail: String
    public init(fraction: Double, value: String, detail: String) {
        self.fraction = min(max(fraction, 0), 1); self.value = value; self.detail = detail
    }
}

/// Which dial.
public enum DialKind: String, Sendable {
    case fuel, airspeed, tachometer
    /// Build 33: the Captain's own budget, display only.
    case tank

    public var title: String {
        switch self {
        case .tank: return "TANK · YOUR BUDGET"
        case .fuel: return "FUEL · SCHEDULE BUFFER"
        case .airspeed: return "AIRSPEED · EVERYONE ELSE"
        case .tachometer: return "TACHOMETER · YOU"
        }
    }

    /// Left to right.
    var segments: [Color] {
        switch self {
        case .fuel: return [AvalonPalette.red, Color(red: 1, green: 0.86, blue: 0.29), Color(red: 0.18, green: 0.78, blue: 0.36)]
        case .tank: return [AvalonPalette.red, Color(red: 1, green: 0.86, blue: 0.29), AvalonPalette.teal]
        case .airspeed: return [Color(red: 0.20, green: 0.25, blue: 0.33), Color(red: 0.39, green: 0.45, blue: 0.55), Color(red: 0.69, green: 0.69, blue: 0.69)]
        case .tachometer: return [Color(red: 1, green: 0.86, blue: 0.29), Color(red: 0.62, green: 0.75, blue: 0.96), Color(red: 0.40, green: 0.62, blue: 0.95)]
        }
    }

    var ends: (String, String) { self == .fuel || self == .tank ? ("E", "F") : ("slow", "fast") }
}

/// One dial.
public struct DialView: View {
    public var kind: DialKind
    public var reading: DialReading

    public init(kind: DialKind, reading: DialReading) { self.kind = kind; self.reading = reading }

    public var body: some View {
        HStack(spacing: 14) {
            dial.frame(width: 120, height: 68)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title).font(.caption2.bold()).foregroundStyle(.secondary)
                Text(reading.value).font(.title3.bold())
                Text(reading.detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AvalonPalette.navy, in: RoundedRectangle(cornerRadius: 22))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }

    private var dial: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let center = CGPoint(x: w / 2, y: h - 6)
            let r = min(w / 2, h) - 10
            ZStack {
                ForEach(0..<3, id: \.self) { k in
                    Path { p in
                        p.addArc(center: center, radius: r,
                                 startAngle: .degrees(180 + Double(k) * 60 + (k == 0 ? 0 : 2.5)),
                                 endAngle: .degrees(180 + Double(k + 1) * 60 - (k == 2 ? 0 : 2.5)),
                                 clockwise: false)
                    }
                    .stroke(kind.segments[k], lineWidth: 11)
                }
                let angle = Angle.degrees(180 + 180 * reading.fraction).radians
                Path { p in
                    p.move(to: center)
                    p.addLine(to: CGPoint(x: center.x + (r - 4) * CGFloat(cos(angle)), y: center.y + (r - 4) * CGFloat(sin(angle))))
                }
                .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Circle().fill(Color.white).frame(width: 9, height: 9).position(center)
                Text(kind.ends.0).font(.system(size: 8)).foregroundStyle(.secondary).position(x: 8, y: h - 2)
                Text(kind.ends.1).font(.system(size: 8)).foregroundStyle(.secondary).position(x: w - 10, y: h - 2)
            }
        }
    }
}
#endif
