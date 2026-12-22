import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppServices.self) private var services
    @Query private var hangouts: [Hangout]

    var body: some View {
        @Bindable var router = services.router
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
        .sheet(isPresented: $router.showsActivity) { ActivityView().tint(Theme.Color.textPrimary) }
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
