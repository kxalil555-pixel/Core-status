import SwiftUI

// MARK: - Ranglar

private func loadColors(_ v: Double) -> (top: Color, bottom: Color, text: Color) {
    if v >= 80 {
        return (Color(red: 1.00, green: 0.36, blue: 0.38),
                Color(red: 0.93, green: 0.22, blue: 0.27),
                Color(red: 1.00, green: 0.32, blue: 0.34))
    } else if v >= 50 {
        return (Color(red: 1.00, green: 0.74, blue: 0.25),
                Color(red: 0.95, green: 0.55, blue: 0.12),
                Color(red: 1.00, green: 0.70, blue: 0.22))
    } else {
        return (Color(red: 0.30, green: 0.84, blue: 0.45),
                Color(red: 0.16, green: 0.62, blue: 0.31),
                Color(red: 0.25, green: 0.86, blue: 0.43))
    }
}

// MARK: - Bitta yadro ustuni

struct CoreBar: View {
    let index: Int
    let value: Double
    var trackHeight: CGFloat = 190

    var body: some View {
        let colors = loadColors(value)
        VStack(spacing: 10) {
            Text("\(Int(value.rounded()))")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(colors.text)
                .monospacedDigit()

            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.07))
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [colors.top, colors.bottom],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(height: max(6, trackHeight * CGFloat(value / 100)))
            }
            .frame(height: trackHeight)
            .animation(.easeOut(duration: 0.6), value: value)

            Text("C\(index)")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Karta

struct CoreCard: View {
    let cores: [Double]
    let average: Double
    var compact: Bool = false

    var body: some View {
        let avgColors = loadColors(average)
        VStack(spacing: compact ? 10 : 22) {
            HStack(spacing: compact ? 9 : 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: 0.10, green: 0.22, blue: 0.40))
                    Image(systemName: "cpu")
                        .font(.system(size: compact ? 15 : 20, weight: .semibold))
                        .foregroundColor(Color(red: 0.35, green: 0.62, blue: 1.0))
                }
                .frame(width: compact ? 34 : 44, height: compact ? 34 : 44)

                Text("Yadro yuklamasi")
                    .font(.system(size: compact ? 15 : 18, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Spacer(minLength: 4)

                HStack(spacing: 7) {
                    Circle()
                        .fill(avgColors.text)
                        .frame(width: 9, height: 9)
                    Text("O'rtacha \(Int(average.rounded()))%")
                        .font(.system(size: compact ? 14 : 16, weight: .bold, design: .rounded))
                        .foregroundColor(avgColors.text)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, compact ? 11 : 14)
                .padding(.vertical, compact ? 7 : 10)
                .background(Capsule().fill(avgColors.text.opacity(0.16)))
            }

            HStack(alignment: .bottom, spacing: compact ? 8 : 10) {
                ForEach(Array(cores.enumerated()), id: \.offset) { i, v in
                    CoreBar(index: i, value: v, trackHeight: compact ? 60 : 190)
                }
            }
        }
        .padding(compact ? 12 : 18)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.05, green: 0.10, blue: 0.18),
                             Color(red: 0.03, green: 0.05, blue: 0.09)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.5), radius: 20, x: 0, y: 10)
    }
}

// MARK: - Asosiy ekran

struct ContentView: View {
    @StateObject private var monitor = CPUMonitor()
    @StateObject private var pip = PiPManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.07, green: 0.08, blue: 0.10), Color.black],
                startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack {
                Spacer(minLength: 0)
                CoreCard(
                    cores: monitor.cores.isEmpty ? Array(repeating: 0.0, count: 6) : monitor.cores,
                    average: monitor.average)
                    .padding(.horizontal, 16)

                Button(action: { pip.toggle() }) {
                    Text(pip.isActive ? "Oynani yopish" : "Boshqa ilovalar ustida ko'rsatish")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 13)
                        .background(Capsule().fill(Color(red: 0.12, green: 0.45, blue: 0.95)))
                }
                .disabled(!pip.isPossible && !pip.isActive)
                .opacity((pip.isPossible || pip.isActive) ? 1 : 0.4)
                .padding(.top, 22)

                if let err = pip.lastError {
                    Text(err)
                        .font(.system(size: 13))
                        .foregroundColor(Color.red.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.top, 8)
                } else {
                    Text("Tugmani bosing, so'ng bosh ekranga chiqib istalgan ilovani oching.")
                        .font(.system(size: 13))
                        .foregroundColor(Color.white.opacity(0.45))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.top, 8)
                }
                Spacer(minLength: 0)
            }
        }
        .background(
            PiPLayerView(host: pip.hostView)
                .frame(width: 2, height: 2)
                .opacity(0.01),
            alignment: .topLeading)
        .onAppear {
            monitor.start()
            pip.setup(monitor: monitor)
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { monitor.start() } else if !pip.isActive { monitor.stop() }
        }
    }
}
