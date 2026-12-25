import SplitKit
import SwiftUI

/// Goes through what the app isn't sure about, one thing at a time, next to that line of the photo.
struct ScanQuestionsView: View {
    let model: ScanModel
    @Binding var receipt: ScanModel.Receipt

    @Environment(\.dismiss) private var dismiss
    @State private var skipped: Set<String> = []
    @State private var showingPhoto = false

    private var left: [ScanModel.Question] { model.questions(for: receipt).filter { !skipped.contains($0.id) } }

    var body: some View {
        NavigationStack {
            Form {
                if let question = left.first {
                    switch question {
                    case .total: total
                    case .shop: shop
                    case .item(let id): if let value = receipt.items.first(where: { $0.id == id }) { item($receipt.items.following(value)) }
                    case .gap(let gap): self.gap(gap)
                    }
                    Section {
                        Button("Skip") { skipped.insert(question.id) }
                            .accessibilityHint("Leaves it as it is")
                    }
                }
            }
            .receiptForm()
            .animation(.snappy, value: left.first?.id)
            .navigationTitle(left.count > 1 ? "\(left.count) things to check" : "Last thing to check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("Photo", systemImage: "photo") { showingPhoto = true } }
            }
            .onChange(of: left.isEmpty) { _, isDone in if isDone { dismiss() } }
            .sheet(isPresented: $showingPhoto) { PhotoSheet(photos: receipt.pages) }
        }
    }

    // MARK: Items

    @ViewBuilder
    private func item(_ item: Binding<ScanModel.Item>) -> some View {
        let value = item.wrappedValue
        Section {
            LineStrip(strip: value.strip)
            ItemFields(title: item.title, amountText: item.amountText, formatter: receipt.formatter)
            if case .name(let suggestion?) = value.doubt { maybe(suggestion, for: item.title) }
        } header: {
            Text(value.doubt == .price ? "Is this price right?" : "What does this say?")
        } footer: {
            Text(value.doubt == .price ? "The items don't add up yet, and this line was hard to read." : "I'm not sure this name is right.")
        }
        // A new question gets fields of its own.
        .id(value.id)
        Section {
            Button("That's right") { item.wrappedValue.doubt = nil }
                .disabled(receipt.price(of: value) == nil)
            Button("This isn't an item", role: .destructive) { receipt.items.removeAll { $0.id == value.id } }
        }
    }

    @ViewBuilder
    private var shop: some View {
        Section {
            LineStrip(strip: receipt.titleStrip)
            TextField("Where was it?", text: $receipt.title)
            if case .name(let suggestion?) = receipt.titleDoubt { maybe(suggestion, for: $receipt.title) }
        } header: {
            Text("Is this the place?")
        } footer: {
            Text("Its name was hard to read.")
        }
        Section {
            Button("That's right") { receipt.titleDoubt = nil }
        }
    }

    @ViewBuilder
    private func maybe(_ suggestion: String, for title: Binding<String>) -> some View {
        if suggestion != title.wrappedValue {
            HStack {
                Text("Maybe").foregroundStyle(Theme.Color.textSecondary)
                Button(suggestion) { title.wrappedValue = suggestion }.buttonStyle(.receiptChip())
            }
        }
    }

    // MARK: Sums

    private var total: some View {
        Section("What was the total?") {
            TotalField(text: $receipt.totalText, formatter: receipt.formatter)
        }
    }

    @ViewBuilder
    private func gap(_ gap: Money) -> some View {
        let amount = receipt.formatter.string(gap.isNegative ? -gap : gap)
        Section {
            LabeledContent("Items") { AmountText(money: receipt.items.compactMap(receipt.price).sum(), formatter: receipt.formatter) }
            LabeledContent("Printed on the receipt") { AmountText(money: receipt.printedItems ?? .zero, formatter: receipt.formatter) }
        } header: {
            Text(gap.isPositive ? "\(amount) is missing" : "The items are \(amount) too much")
        } footer: {
            Text(gap.isPositive ? "Maybe a line couldn't be read." : "Maybe a price was read wrong, or something was counted twice.")
        }
        Section {
            if gap.isPositive {
                Button("Add the missing item") {
                    receipt.items.append(.init(title: "", amountText: receipt.formatter.editingString(gap), doubt: .name(suggestion: nil)))
                }
                Button("It's tax, tip or something else") { receipt.acceptsGap = true }
            } else {
                Button("It's a discount") { receipt.acceptsGap = true }
                Button("I'll check the prices") { dismiss() }
            }
        }
    }
}

/// Typed separately, so the question isn't answered by the first digit.
private struct TotalField: View {
    @Binding var text: String
    let formatter: MoneyFormatter
    @State private var typed = ""

    var body: some View {
        TextField("Total", text: $typed, prompt: Text(formatter.string(.zero)))
            .font(Theme.Font.amountLarge)
            .keyboardType(.decimalPad)
        Button("Done") { text = typed }
            .disabled(formatter.money(from: typed)?.isPositive != true)
    }
}

/// One line cut out of the photo.
struct LineStrip: View {
    let strip: Data?

    var body: some View {
        if let strip, let image = PhotoCache.image(strip) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: Theme.Size.lineStrip)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.avatar))
                .accessibilityLabel("This line on the photo")
        }
    }
}
