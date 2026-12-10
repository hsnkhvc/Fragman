import SwiftUI

@main
struct FragmanApp: App {
    @State private var store = ProjectStore()
    @State private var shop = StoreManager()
    @State private var renderer = RenderCoordinator()

    init() {
        AppActivity.startObserving()
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(store)
                .environment(shop)
                .environment(renderer)
                .preferredColorScheme(.dark)
                .tint(Theme.gold)
        }
    }
}

enum Theme {
    static let gold = Color(red: 0.96, green: 0.77, blue: 0.36)
    static let ember = Color(red: 0.85, green: 0.38, blue: 0.18)

    static let background = LinearGradient(
        colors: [Color(red: 0.07, green: 0.05, blue: 0.04), Color(red: 0.16, green: 0.09, blue: 0.05), .black],
        startPoint: .top,
        endPoint: .bottom
    )

    static func serif(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}
