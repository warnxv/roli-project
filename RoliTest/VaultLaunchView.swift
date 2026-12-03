import SwiftUI

/// Cold-launch animation: the vault door fades in, the wheel turns, bolts retract, the door swings open.
/// Data loading runs meanwhile; if it isn't done, the wheel keeps spinning (at most 2 s extra).
struct VaultLaunchView: View {
    /// Starts loading; returns when done.
    let load: () async -> Void
    let onFinished: () -> Void

    private static let boltCount = 8
    @State private var doorOpacity = 0.0
    @State private var wheelAngle = 0.0
    @State private var retracted = Array(repeating: false, count: boltCount)
    @State private var doorAngle = 0.0
    @State private var backdrop = 1.0
    @State private var doorFade = 1.0
    @State private var loaded = false

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width * 0.62, 280)
            ZStack {
                Theme.background.opacity(backdrop).ignoresSafeArea()
                VaultDoor(size: size, wheelAngle: wheelAngle, retracted: retracted)
                    .frame(width: size * 1.2, height: size * 1.2)
                    .rotation3DEffect(.degrees(doorAngle), axis: (x: 0, y: 1, z: 0),
                                      anchor: .leading, perspective: 0.55)
                    .opacity(doorOpacity * doorFade)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(backdrop > 0.05)
        .task { await run() }
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private func run() async {
        Task {
            await load()
            loaded = true
        }

        // 1. Fade in.
        withAnimation(.easeOut(duration: 0.3)) { doorOpacity = 1 }
        await pause(0.25)

        // 2. Wheel half turn.
        withAnimation(.easeInOut(duration: 0.5)) { wheelAngle = 180 }
        await pause(0.45)

        // 3. Bolts retract one after another.
        for i in 0..<Self.boltCount {
            withAnimation(.easeIn(duration: 0.12)) { retracted[i] = true }
            await pause(0.035)
        }
        await pause(0.1)
        Haptics.clunk(0.8)

        // Hold on a slowly turning wheel while data is still loading (max 2 s).
        var waited = 0.0
        while !loaded && waited < 2 {
            withAnimation(.linear(duration: 0.25)) { wheelAngle += 45 }
            await pause(0.25)
            waited += 0.25
        }

        // 4. Door swings open on its left hinge, revealing the home grid.
        Haptics.clunk(1)
        withAnimation(.easeInOut(duration: 0.55)) { doorAngle = -100 }
        withAnimation(.easeOut(duration: 0.5).delay(0.1)) { backdrop = 0 }
        withAnimation(.easeOut(duration: 0.3).delay(0.3)) { doorFade = 0 }
        await pause(0.6)
        onFinished()
    }
}

/// Line-art vault door drawn from shapes.
private struct VaultDoor: View {
    let size: CGFloat
    let wheelAngle: Double
    let retracted: [Bool]

    var body: some View {
        let ring = size / 2
        ZStack {
            // Bolts sit behind the door edge and slide inward to unlock.
            ForEach(0..<retracted.count, id: \.self) { i in
                Capsule()
                    .fill(Theme.muted)
                    .frame(width: size * 0.06, height: size * 0.13)
                    .offset(y: -(retracted[i] ? ring * 0.86 : ring * 1.06))
                    .rotationEffect(.degrees(Double(i) / Double(retracted.count) * 360 + 22.5))
            }
            Circle().fill(Theme.background).frame(width: size * 0.97, height: size * 0.97)
            Circle().stroke(Theme.text, lineWidth: size * 0.035).frame(width: size, height: size)
            Circle().stroke(Theme.muted, lineWidth: size * 0.01).frame(width: size * 0.76, height: size * 0.76)

            // Center wheel handle.
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    VStack(spacing: 0) {
                        Circle().fill(Theme.text).frame(width: size * 0.075, height: size * 0.075)
                        Rectangle().fill(Theme.text).frame(width: size * 0.022, height: size * 0.2)
                        Spacer().frame(height: size * 0.2 + size * 0.075)
                    }
                    .rotationEffect(.degrees(Double(i) * 120))
                }
                Circle().stroke(Theme.text, lineWidth: size * 0.028).frame(width: size * 0.15, height: size * 0.15)
                Circle().fill(Theme.text).frame(width: size * 0.045, height: size * 0.045)
            }
            .rotationEffect(.degrees(wheelAngle))
        }
        .frame(width: size, height: size)
    }
}
