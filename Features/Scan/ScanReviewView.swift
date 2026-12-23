import SplitKit
import SwiftUI

/// One scanned receipt: fix what was read, and tap each item to say who had it.
struct ScanReviewView: View {
    let model: ScanModel
    @Binding var receipt: ScanModel.Receipt

    @State private var open: UUID?
    @State private var showingPhoto = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: Theme.Space.s + 4) {
                    Button { showingPhoto = true } label: { ReceiptThumbnail(photo: receipt.pages.first) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Show the photo")
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        TextField("Where was it?", text: $receipt.title)
                            .font(Theme.Font.headline)
                            .accessibilityLabel("Where was it?")
                        TextField("Total", text: $receipt.totalText, prompt: Text(model.formatter.string(.zero)))
                            .font(Theme.Font.amountLarge)
                            .keyboardType(.decimalPad)
                            .accessibilityLabel("Total")
                    }
                }
            } footer: {
                Text("What was paid in all. Added a tip by hand? Put it in here.")
            }

            Section("Paid by") {
                ChipRow {
                    ForEach(model.members) { person in
                        let isOn = receipt.payerID == person.id
                        Button(person.displayName) { receipt.payerID = person.id }
                            .buttonStyle(.receiptChip(isOn: isOn))
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }

            Section {
                ForEach($receipt.items) { $item in row($item) }
                Button("Add an item", systemImage: "plus") {
                    let item = ScanModel.Item(title: "", amountText: "")
                    receipt.items.append(item)
                    open = item.id
                }
            } header: {
                Text("Who had what")
            } footer: {
                if let warning = model.warning(for: receipt) {
                    Text("\(warning). Compare it with the photo.").foregroundStyle(Theme.Color.negative)
                } else {
                    Text("Tap an item to say who had it. The rest is split by everyone. Tax and tip follow what each person had.")
                }
            }
        }
        .receiptForm()
        .animation(.snappy, value: open)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Check receipt")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPhoto) { PhotoSheet(photos: receipt.pages) }
    }

    @ViewBuilder
    private func row(_ item: Binding<ScanModel.Item>) -> some View {
        let isOpen = open == item.wrappedValue.id
        if isOpen {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack {
                    TextField("Item", text: item.title)
                        .font(Theme.Font.headline)
                        .accessibilityLabel("Item")
                    TextField("Price", text: item.amountText, prompt: Text(model.formatter.string(.zero)))
                        .font(Theme.Font.amount)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: Theme.Size.priceField)
                        .accessibilityLabel("Price")
                }
                ChipRow {
                    Button("Everyone") { item.wrappedValue.members = [] }
                        .buttonStyle(.receiptChip(isOn: item.wrappedValue.members.isEmpty))
                    ForEach(model.members) { person in
                        let isOn = item.wrappedValue.members.contains(person.id)
                        Button(person.displayName) {
                            if isOn { item.wrappedValue.members.remove(person.id) } else { item.wrappedValue.members.insert(person.id) }
                        }
                        .buttonStyle(.receiptChip(isOn: isOn))
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                .sensoryFeedback(.selection, trigger: item.wrappedValue.members)
                HStack {
                    Button("Remove", systemImage: "trash") {
                        let id = item.wrappedValue.id
                        open = nil
                        receipt.items.removeAll { $0.id == id }
                    }
                    .buttonStyle(.receiptChip())
                    Spacer()
                    Button("Done") { open = nil }
                        .buttonStyle(.receiptChip())
                }
            }
        } else {
            Button { open = item.wrappedValue.id } label: {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.wrappedValue.title.isEmpty ? String(localized: "Item") : item.wrappedValue.title)
                            .font(Theme.Font.headline)
                            .foregroundStyle(Theme.Color.textPrimary)
                        ReceiptCaption(model.who(had: item.wrappedValue),
                                       color: item.wrappedValue.members.isEmpty ? Theme.Color.textSecondary : Theme.Color.textPrimary)
                    }
                    Spacer(minLength: Theme.Space.s)
                    if let amount = model.formatter.money(from: item.wrappedValue.amountText) {
                        AmountText(money: amount, formatter: model.formatter)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Choose who had it")
        }
    }
}

/// Receipt photos, as wide as the screen. Pinch or scroll to read the small print.
struct PhotoSheet: View {
    let photos: [Data]

    @Environment(\.dismiss) private var dismiss
    @State private var zoom = 1.0
    @GestureState private var pinch = 1.0

    var body: some View {
        NavigationStack {
            GeometryReader { space in
                ScrollView([.vertical, .horizontal]) {
                    VStack(spacing: 0) {
                        ForEach(photos.indices, id: \.self) { index in
                            if let image = PhotoCache.image(photos[index]) {
                                Image(uiImage: image).resizable().scaledToFit()
                            }
                        }
                    }
                    .frame(width: space.size.width * min(max(zoom * pinch, 1), 4))
                }
                .gesture(MagnifyGesture()
                    .updating($pinch) { value, state, _ in state = value.magnification }
                    .onEnded { zoom = min(max(zoom * $0.magnification, 1), 4) })
            }
            .background(Theme.Color.surface)
            .navigationTitle("Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .accessibilityLabel("Photo of the receipt")
        }
    }
}
