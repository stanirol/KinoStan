import SwiftUI
import SwiftData
import UIKit

@main
struct DomyosCoachApp: App {
    @AppStorage("sessionActive") private var sessionActive = false

    var body: some Scene {
        WindowGroup {
            RootView()
                .onAppear(perform: applyIdleTimerPolicy)
                .onChange(of: sessionActive) { _, _ in applyIdleTimerPolicy() }
        }
        .modelContainer(for: WorkoutSession.self)
    }

    private func applyIdleTimerPolicy() {
        UIApplication.shared.isIdleTimerDisabled = sessionActive
    }
}
