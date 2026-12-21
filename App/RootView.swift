import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Hangouts", systemImage: "fork.knife") {
                HangoutsView()
            }
            Tab("People", systemImage: "person.2") {
                PeopleView()
            }
            Tab("Settings", systemImage: "gearshape") {
                SettingsView()
            }
        }
        .tint(Theme.Color.accent)
    }
}

#Preview {
    let (services, container) = AppServices.preview()
    RootView()
        .environment(services)
        .modelContainer(container)
}
