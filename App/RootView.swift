import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppServices.self) private var services
    @Query private var hangouts: [Hangout]

    var body: some View {
        @Bindable var router = services.router
        TabView(selection: $router.screen) {
            Tab("Hangouts", systemImage: "receipt", value: Router.Screen.hangouts) {
                HangoutsView()
            }
            Tab("People", systemImage: "person.2", value: Router.Screen.people) {
                PeopleView()
            }
            Tab("Settings", systemImage: "slider.horizontal.3", value: Router.Screen.settings) {
                SettingsView()
            }
        }
        .tint(Theme.Color.textPrimary)
        .background(Theme.Color.background)
        .sheet(isPresented: $router.showsActivity) { ActivityView().tint(Theme.Color.textPrimary) }
        .sheet(item: $router.checking) { target in
            NavigationStack {
                PicksPage(billID: target.billID)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { router.checking = nil } } }
            }
            .tint(Theme.Color.textPrimary)
            .id(target.id)
        }
        .sheet(item: $router.settling) { target in
            NavigationStack {
                Group {
                    if let hangout = hangouts.first(where: { $0.id == target.hangoutID }) {
                        SettleView(hangout: hangout)
                    } else {
                        ContentUnavailableView("This hangout was deleted", systemImage: "receipt")
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { router.settling = nil } }
                }
            }
            .tint(Theme.Color.textPrimary)
        }
    }
}

#Preview {
    let (services, container) = AppServices.preview()
    RootView()
        .environment(services)
        .modelContainer(container)
}
