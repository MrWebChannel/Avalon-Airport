// Map
// Does: Draws the route map, the altitude profile and the departures board.
// Domain: BoardingPass, Destination
// Interactions: I-19

#if canImport(SwiftUI)
import SwiftUI
import Model

// Journey pictures shared by iPhone, iPad and (from build 14) Apple TV: Route Map, Altitude Profile and
// Departures Board. They take plain values (JourneyLeg, DepartureRow) so they need no Engine.

/// Avalon's colors.
public enum AvalonPalette {
    public static let navy = Color(red: 0.05, green: 0.11, blue: 0.16)
    public static let navyLine = Color(red: 0.11, green: 0.18, blue: 0.26)
    public static let paper = Color(red: 0.96, green: 0.95, blue: 0.93)
    public static let gold = Color(red: 0.95, green: 0.65, blue: 0.25)
    public static let teal = Color(red: 0.16, green: 0.62, blue: 0.56)
    public static let slate = Color(red: 0.24, green: 0.35, blue: 0.50)
    public static let red = Color(red: 1.0, green: 0.39, blue: 0.39)
}

/// One stop on a journey, as the pictures need it.
public struct JourneyLeg: Identifiable, Hashable, Sendable {
    /// Where the leg is, for its color.
    public enum State: String, Hashable, Sendable { case flown, current, scheduled, delayed }
    public var id: String
    public var code: String
    public var title: String
    public var detail: String
    public var state: State
    /// "Waiting on ..." when something holds the leg.
    public var holdingParty: String?

    public init(id: String, code: String, title: String, detail: String, state: State, holdingParty: String? = nil) {
        self.id = id; self.code = code; self.title = title; self.detail = detail
        self.state = state; self.holdingParty = holdingParty
    }

    var isDone: Bool { state == .flown }
}

// MARK: - Route Map: flight arcs, solid = flown, dashed = still to fly

/// The legs as dots on a curved route.
public struct RouteMapView: View {
    public var legs: [JourneyLeg]
    public var destination: String
    /// Build 24: the waypoint whose card is showing (ringed), and what a tap on a waypoint does.
    public var selectedId: String?
    public var onSelect: ((String) -> Void)?

    public init(legs: [JourneyLeg], destination: String, selectedId: String? = nil, onSelect: ((String) -> Void)? = nil) {
        self.legs = legs; self.destination = destination; self.selectedId = selectedId; self.onSelect = onSelect
    }

    private var nodeCount: Int { legs.count + 1 }

    private func point(_ i: Int, in size: CGSize) -> CGPoint {
        let n = max(nodeCount - 1, 1)
        let x = size.width * (0.08 + 0.84 * CGFloat(i) / CGFloat(n))
        let y = size.height * (i % 2 == 0 ? 0.66 : 0.36)
        return CGPoint(x: x, y: y)
    }

    private var currentIndex: Int? { legs.firstIndex { !$0.isDone } }

    public var body: some View {
        GeometryReader { geo in
            ZStack {
                AvalonPalette.navy
                grid(geo.size)
                arcs(geo.size)
                stops(geo.size)
                destinationMark(geo.size)
                plane(geo.size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: onSelect == nil ? .combine : .contain)
        .accessibilityLabel("Route map to \(destination)")
        // Build 30: instruments stay dark when the app follows a light system appearance.
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private func grid(_ size: CGSize) -> some View {
                Path { p in
                    for k in 1..<5 {
                        let y = size.height * CGFloat(k) / 5
                        p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y))
                        let x = size.width * CGFloat(k) / 5
                        p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                    }
                }
                .stroke(AvalonPalette.navyLine, lineWidth: 1)
    }

    @ViewBuilder private func arcs(_ size: CGSize) -> some View {
                ForEach(0..<max(nodeCount - 1, 0), id: \.self) { i in
                    let a = point(i, in: size)
                    let b = point(i + 1, in: size)
                    let flown = legs[i].isDone
                    Path { p in
                        p.move(to: a)
                        p.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2, y: min(a.y, b.y) - size.height * 0.16))
                    }
                    .stroke(flown ? AvalonPalette.teal : Color.gray.opacity(0.7),
                            style: StrokeStyle(lineWidth: flown ? 4 : 3, lineCap: .round, dash: flown ? [] : [8, 8]))
                }
    }

    @ViewBuilder private func stops(_ size: CGSize) -> some View {
                ForEach(Array(legs.enumerated()), id: \.element.id) { i, leg in
                    let p = point(i, in: size)
                    if leg.id == selectedId {
                        Circle().fill(AvalonPalette.gold.opacity(0.25)).frame(width: 48, height: 48).position(p)
                        Circle().stroke(Color.white, lineWidth: 2).frame(width: 38, height: 38).position(p)
                    }
                    node(for: leg).position(p)
                    if let onSelect {
                        Circle().fill(Color.white.opacity(0.001)).frame(width: 56, height: 56)
                            .contentShape(Circle())
                            .onTapGesture { onSelect(leg.id) }
                            .position(p)
                            .accessibilityLabel("\(leg.code) \(leg.title)")
                            .accessibilityAddTraits(.isButton)
                    }
                    VStack(spacing: 2) {
                        Text(leg.code).font(.caption2.monospaced()).foregroundStyle(.white.opacity(0.6))
                        Text(leg.title).font(.caption.bold()).foregroundStyle(.white)
                            .multilineTextAlignment(.center).lineLimit(2)
                        if let holding = leg.holdingParty, !leg.isDone {
                            Text(holding).font(.caption2).foregroundStyle(AvalonPalette.gold)
                                .multilineTextAlignment(.center).lineLimit(2)
                        }
                    }
                    .frame(width: max(min(size.width / CGFloat(nodeCount) * 1.3, 160), 70))
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect?(leg.id) }
                    .position(x: p.x, y: p.y + (i % 2 == 0 ? 44 : -48))
                }
    }

    @ViewBuilder private func destinationMark(_ size: CGSize) -> some View {
                let dest = point(nodeCount - 1, in: size)
                RoundedRectangle(cornerRadius: 6)
                    .stroke(AvalonPalette.gold, lineWidth: 2)
                    .frame(width: 26, height: 26)
                    .position(dest)
                Text(destination).font(.caption.bold()).foregroundStyle(AvalonPalette.gold)
                    .multilineTextAlignment(.center).lineLimit(2)
                    .frame(width: 120)
                    .position(x: dest.x, y: dest.y + ((nodeCount - 1) % 2 == 0 ? 40 : -40))
    }

    @ViewBuilder private func plane(_ size: CGSize) -> some View {
                if let c = currentIndex {
                    let p = point(c, in: size)
                    Image(systemName: "airplane")
                        .font(.title2)
                        .foregroundStyle(AvalonPalette.gold)
                        .rotationEffect(.degrees(-30))
                        .position(x: p.x, y: p.y - 26)
                }
    }

    @ViewBuilder private func node(for leg: JourneyLeg) -> some View {
        switch leg.state {
        case .flown:
            Circle().fill(AvalonPalette.teal).frame(width: 18, height: 18)
        case .current:
            ZStack {
                Circle().stroke(AvalonPalette.gold, lineWidth: 3).frame(width: 26, height: 26)
                Circle().fill(AvalonPalette.gold).frame(width: 12, height: 12)
            }
        case .delayed:
            ZStack {
                Circle().stroke(AvalonPalette.red, lineWidth: 3).frame(width: 26, height: 26)
                Circle().fill(AvalonPalette.red).frame(width: 12, height: 12)
            }
        case .scheduled:
            Circle().fill(AvalonPalette.navyLine).frame(width: 18, height: 18)
                .overlay(Circle().stroke(Color.gray, lineWidth: 2))
        }
    }
}

// MARK: - Altitude Profile: climb, cruise, descent, landing

/// The journey as a climb and descent.
public struct AltitudeProfileView: View {
    public var legs: [JourneyLeg]
    public var destination: String

    public init(legs: [JourneyLeg], destination: String) {
        self.legs = legs; self.destination = destination
    }

    /// 0 = on the ground, 1 = cruising.
    static func altitude(_ x: CGFloat) -> CGFloat {
        /// Eases the curve at takeoff and landing.
        func smooth(_ t: CGFloat) -> CGFloat { let c = min(max(t, 0), 1); return c * c * (3 - 2 * c) }
        if x < 0.08 { return 0 }
        if x < 0.32 { return smooth((x - 0.08) / 0.24) }
        if x < 0.68 { return 1 }
        if x < 0.92 { return 1 - smooth((x - 0.68) / 0.24) }
        return 0
    }

    private func fraction(_ i: Int) -> CGFloat {
        let n = legs.count + 1
        return 0.06 + 0.88 * CGFloat(i) / CGFloat(max(n - 1, 1))
    }

    private var currentFraction: CGFloat {
        if let c = legs.firstIndex(where: { !$0.isDone }) { return fraction(c) }
        return 1
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                delayBands(geo.size)
                groundLine(geo.size)
                profile(from: 0, to: currentFraction, size: geo.size)
                    .stroke(AvalonPalette.teal, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                profile(from: currentFraction, to: 1, size: geo.size)
                    .stroke(Color.gray, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [8, 8]))
                markers(geo.size)
                planeAndDestination(geo.size)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Altitude profile to \(destination)")
    }

    private func ground(_ size: CGSize) -> CGFloat { size.height * 0.82 }
    private func cruise(_ size: CGSize) -> CGFloat { size.height * 0.22 }
    private func y(_ f: CGFloat, _ size: CGSize) -> CGFloat {
        ground(size) - (ground(size) - cruise(size)) * Self.altitude(f)
    }

    /// Each delayed leg names its bottleneck.
    @ViewBuilder private func delayBands(_ size: CGSize) -> some View {
        let w = size.width * 0.88 / CGFloat(max(legs.count, 1)) * 0.6
        let top = cruise(size)
        let bottom = ground(size)
        ForEach(Array(legs.enumerated()), id: \.element.id) { i, leg in
            if leg.state == .delayed {
                Rectangle()
                    .fill(AvalonPalette.gold.opacity(0.18))
                    .frame(width: w, height: bottom - top + 30)
                    .position(x: size.width * fraction(i), y: (bottom + top) / 2)
                Text(leg.holdingParty ?? "Delayed")
                    .font(.caption2.bold())
                    .foregroundStyle(AvalonPalette.gold)
                    .multilineTextAlignment(.center)
                    .frame(width: max(w, 90))
                    .position(x: size.width * fraction(i), y: top - 28)
            }
        }
    }

    private func groundLine(_ size: CGSize) -> some View {
        Path { p in
            p.move(to: CGPoint(x: 0, y: ground(size)))
            p.addLine(to: CGPoint(x: size.width, y: ground(size)))
        }
        .stroke(Color.gray.opacity(0.4), lineWidth: 2)
    }

    @ViewBuilder private func markers(_ size: CGSize) -> some View {
        let labelWidth = max(size.width / CGFloat(legs.count + 1), 60)
        ForEach(Array(legs.enumerated()), id: \.element.id) { i, leg in
            let f = fraction(i)
            let pt = CGPoint(x: size.width * f, y: y(f, size))
            Circle()
                .fill(dotColor(leg))
                .overlay(Circle().stroke(leg.isDone ? Color.clear : Color.gray, lineWidth: 2))
                .frame(width: 14, height: 14)
                .position(pt)
            Text(leg.title)
                .font(.caption2)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(width: labelWidth)
                .position(x: pt.x, y: min(pt.y + 26, ground(size) + 22))
        }
    }

    private func dotColor(_ leg: JourneyLeg) -> Color {
        if leg.isDone { return AvalonPalette.teal }
        return leg.state == .delayed ? AvalonPalette.red : Color.white
    }

    @ViewBuilder private func planeAndDestination(_ size: CGSize) -> some View {
        if currentFraction < 1 {
            Image(systemName: "airplane")
                .font(.title2)
                .foregroundStyle(AvalonPalette.gold)
                .position(x: size.width * currentFraction, y: y(currentFraction, size) - 22)
        }
        Text(destination)
            .font(.caption.bold())
            .foregroundStyle(AvalonPalette.gold)
            .multilineTextAlignment(.trailing)
            .frame(width: 140, alignment: .trailing)
            .position(x: size.width - 74, y: ground(size) + 24)
    }

    private func profile(from a: CGFloat, to b: CGFloat, size: CGSize) -> Path {
        Path { p in
            guard b > a else { return }
            let steps = 80
            for s in 0...steps {
                let f = a + (b - a) * CGFloat(s) / CGFloat(steps)
                let pt = CGPoint(x: size.width * f, y: y(f, size))
                if s == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
    }
}

// MARK: - Departures Board: every leg across journeys, split-flap style

/// One line on the departures board.
public struct DepartureRow: Identifiable, Hashable, Sendable {
    /// Its color.
    public enum Tone: String, Hashable, Sendable { case onTime, boarding, delayed, scheduled, landed }
    public var id: String
    public var time: String
    public var code: String
    public var leg: String
    public var airline: String
    public var journey: String
    public var status: String
    public var tone: Tone
    /// Shown under a delayed row: what it is waiting on.
    public var bottleneck: String?

    public init(id: String, time: String, code: String, leg: String, airline: String, journey: String,
                status: String, tone: Tone, bottleneck: String? = nil) {
        self.id = id; self.time = time; self.code = code; self.leg = leg; self.airline = airline
        self.journey = journey; self.status = status; self.tone = tone; self.bottleneck = bottleneck
    }
}

/// The departures board.
public struct DeparturesBoardView: View {
    public var rows: [DepartureRow]
    /// Fewer columns, for iPhone.
    public var compact: Bool

    public init(rows: [DepartureRow], compact: Bool = false) {
        self.rows = rows; self.compact = compact
    }

    private func color(_ tone: DepartureRow.Tone) -> Color {
        switch tone {
        case .onTime: return AvalonPalette.teal
        case .boarding: return AvalonPalette.gold
        case .delayed: return AvalonPalette.red
        case .scheduled: return Color.white.opacity(0.75)
        case .landed: return Color.gray
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 12) {
                        Text(row.time)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(AvalonPalette.navyLine, in: RoundedRectangle(cornerRadius: 4))
                            .frame(width: 86, alignment: .leading)
                        Text(row.code).frame(width: 80, alignment: .leading)
                        Text(row.leg).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        if !compact {
                            Text(row.airline).lineLimit(1).frame(width: 190, alignment: .leading)
                            Text(row.journey).lineLimit(1).frame(width: 190, alignment: .leading)
                        }
                        Text(row.status).bold().foregroundStyle(color(row.tone))
                            .lineLimit(1).frame(width: compact ? 96 : 130, alignment: .leading)
                    }
                    if let bottleneck = row.bottleneck {
                        Text(bottleneck)
                            .font(.caption.monospaced())
                            .foregroundStyle(.white.opacity(0.55))
                            .padding(.leading, 98)
                    }
                }
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(row.tone == .landed ? Color.gray : Color.white)
                .padding(.vertical, 10)
                Divider().overlay(AvalonPalette.navyLine)
            }
            if rows.isEmpty {
                Text("No legs yet. Start a journey from the Hub.")
                    .font(.callout.monospaced())
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.vertical, 20)
            }
        }
        .padding(20)
        .background(AvalonPalette.navy, in: RoundedRectangle(cornerRadius: 20))
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("TIME").frame(width: 86, alignment: .leading)
            Text("FLIGHT").frame(width: 80, alignment: .leading)
            Text("LEG").frame(maxWidth: .infinity, alignment: .leading)
            if !compact {
                Text("AIRLINE").frame(width: 190, alignment: .leading)
                Text("JOURNEY").frame(width: 190, alignment: .leading)
            }
            Text("STATUS").frame(width: compact ? 96 : 130, alignment: .leading)
        }
        .font(.caption.monospaced().bold())
        .foregroundStyle(AvalonPalette.gold)
        .padding(.bottom, 10)
    }
}
#endif
