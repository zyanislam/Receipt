import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Hangouts", systemImage: "receipt") {
                HangoutsView()
            }
            Tab("People", systemImage: "person.2") {
                PeopleView()
            }
            Tab("Settings", systemImage: "slider.horizontal.3") {
                SettingsView()
            }
        }
        .tint(Theme.Color.textPrimary)
        .background(Theme.Color.background)
    }
}

#Preview {
    let (services, container) = AppServices.preview()
    RootView()
        .environment(services)
        .modelContainer(container)
}
