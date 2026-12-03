import SwiftUI
import UserNotifications

private enum Palette {
    static let background = Color(red: 0.04, green: 0.04, blue: 0.05)  // near-black
    static let text = Color(red: 0.93, green: 0.93, blue: 0.91)        // off-white
    static let muted = Color(red: 0.55, green: 0.55, blue: 0.57)       // light gray
}

struct ContentView: View {
    @State private var status = ""

    private var buildLabel: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "v\(version) (build \(build))"
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            VStack(spacing: 28) {
                Text("Hello World")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundColor(Palette.text)

                Button(action: sendTestNotification) {
                    Text("Send Test Notification")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(Palette.text)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Palette.muted, lineWidth: 1)
                        )
                }

                Text(status)
                    .font(.footnote)
                    .foregroundColor(Palette.muted)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 20)
                    .padding(.horizontal, 24)
            }

            VStack {
                Spacer()
                Text(buildLabel)
                    .font(.caption2)
                    .foregroundColor(Palette.muted)
                    .padding(.bottom, 8)
            }
        }
    }

    private func sendTestNotification() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            guard granted else {
                DispatchQueue.main.async {
                    status = error.map { "Permission error: \($0.localizedDescription)" }
                        ?? "Notifications are off. Enable them in Settings > RoliTest."
                }
                return
            }

            let content = UNMutableNotificationContent()
            content.title = "RoliTest"
            content.body = "Test notification works."
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
            let request = UNNotificationRequest(
                identifier: "rolitest.test.\(UUID().uuidString)",
                content: content,
                trigger: trigger
            )

            center.add(request) { addError in
                DispatchQueue.main.async {
                    status = addError.map { "Could not schedule: \($0.localizedDescription)" }
                        ?? "Scheduled. It arrives in about 5 seconds (you can lock the phone)."
                }
            }
        }
    }
}
