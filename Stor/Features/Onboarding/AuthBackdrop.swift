import SwiftUI

/// A slow-drifting wash from deep green, through a soft lift of lighter green, into the paper colour the buttons sit on.
/// Still when Reduce Motion is on.
struct AuthBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let green = Color(red: 0.07, green: 0.27, blue: 0.23)
    private let mid = Color(red: 0.10, green: 0.31, blue: 0.26)
    private let glow = Color(red: 0.36, green: 0.50, blue: 0.38)

    var body: some View {
        if reduceMotion {
            mesh(at: 0)
        } else {
            TimelineView(.animation) { context in
                mesh(at: context.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func mesh(at time: Double) -> some View {
        // Each point drifts a few percent on its own slow sine, so the colours slide without ever repeating in step.
        func drift(_ x: Float, _ y: Float, _ phase: Double) -> SIMD2<Float> {
            SIMD2(x + Float(sin(time / 6 + phase)) * 0.04, y + Float(cos(time / 7 + phase)) * 0.03)
        }
        // Only the middle row moves, so the green top and the paper bottom stay put.
        let points: [SIMD2<Float>] = [
            [0, 0], [0.5, 0], [1, 0],
            [0, drift(0, 0.62, 2).y], drift(0.5, 0.7, 0), [1, drift(1, 0.62, 4).y],
            [0, 1], [0.5, 1], [1, 1],
        ]
        return MeshGradient(
            width: 3, height: 3,
            points: points,
            colors: [
                green, green, green,
                mid, glow, mid,
                .storBackground, .storBackground, .storBackground,
            ],
            smoothsColors: true
        )
        .ignoresSafeArea()
    }
}

#Preview { AuthBackdrop() }
