import SwiftUI

/// First run: what the app does in three lines, and one obvious way to start.
struct WelcomeView: View {
    let start: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                KittyMark(size: Theme.Size.heroMark)
                Text("Split the bill, not the friendship.")
                    .font(Theme.Font.largeTitle)
                    .foregroundStyle(Theme.Color.textPrimary)
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    step("person.2", "Pick who came", "Friends don't need the app.")
                    step("plus.circle", "Add what was bought", "Equal, fixed, or someone covering someone.")
                    step("checkmark.circle", "Tick off who paid", "Send a receipt, or remind them.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Space.m)
            .padding(.top, Theme.Space.l)
        }
        .background(Theme.Color.background)
        .safeAreaInset(edge: .bottom) {
            ReceiptActionBar {
                Button("Start a hangout", systemImage: "plus", action: start)
                    .buttonStyle(.receipt)
            }
        }
    }

    private func step(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Image(systemName: symbol)
                .font(Theme.Font.checkBox)
                .foregroundStyle(Theme.Color.accent)
                .frame(minWidth: Theme.Size.tapTarget, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.Font.headline).foregroundStyle(Theme.Color.textPrimary)
                Text(detail).font(Theme.Font.footnote).foregroundStyle(Theme.Color.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
