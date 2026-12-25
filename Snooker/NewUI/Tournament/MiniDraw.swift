//
//  MiniDraw.swift
//  Snooker
//
//  The bracket ring at button size: the real draw, coloured in as far as it
//  has been played.
//

import SwiftUI
import UIKit

struct MiniDraw: View {
    let draw: Draw
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height), hub = CGPoint(x: size.width / 2, y: size.height / 2)
            // Seats outermost, then the winners of each round but the final, which is the hub.
            let rings: [[Int?]] = [draw.seats.indices.map { draw.seats[$0] == nil ? nil : $0 }]
                + draw.rounds.dropLast().map { $0.nodes.map(\.winner) }
            let hubRadius = side * 0.13
            let step = (side / 2 - hubRadius) / CGFloat(rings.count)

            for (level, seats) in rings.enumerated() {
                let radius = side / 2 - step * (CGFloat(level) + 0.5)
                let sweep = 2 * Double.pi / Double(seats.count)
                let gap = min(sweep * 0.2, 1.2 / Double(radius))
                for (index, seat) in seats.enumerated() {
                    let start = -Double.pi / 2 + Double(index) * sweep
                    var arc = Path()
                    arc.addArc(center: hub, radius: radius, startAngle: .radians(start + gap / 2),
                               endAngle: .radians(start + sweep - gap / 2), clockwise: false)
                    context.stroke(arc, with: .color(color(of: seat)), lineWidth: step - 1.2)
                }
            }
            let center = CGRect(x: hub.x - hubRadius, y: hub.y - hubRadius, width: hubRadius * 2, height: hubRadius * 2).insetBy(dx: 0.8, dy: 0.8)
            context.fill(Path(ellipseIn: center), with: .color(color(of: draw.champion)))
        }
    }

    private func color(of seat: Int?) -> Color {
        guard let player = seat.flatMap({ draw.seats[$0] }) else { return Color(.systemGray4) }
        return Color(uiColor: player.style.fill(on: colorScheme == .dark ? .dark : .light))
    }
}

/// A UIKit view behind a SwiftUI one, for the bracket to zoom out of.
struct ZoomSource: UIViewRepresentable {
    final class Box { weak var view: UIView? }
    let box: Box

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        box.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { box.view = view }
}
