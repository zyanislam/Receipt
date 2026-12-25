import SplitKit
import SwiftUI

/// One scanned receipt: what the app is sure of, what it isn't, and who had what.
struct ScanReviewView: View {
    let model: ScanModel
    @Binding var receipt: ScanModel.Receipt
    /// Takes or picks more photos of this receipt.
    let addPhotos: (_ usingCamera: Bool) -> Void

    @State private var open: UUID?
    @State private var showingPhoto = false
    @State private var asking = false

    var body: some View {
        Form {
            if receipt.separate.count > 1 { separateSection } else { statusSection }

            Section {
                HStack(spacing: Theme.Space.s + 4) {
                    Button { showingPhoto = true } label: { ReceiptThumbnail(photo: receipt.pages.first) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(receipt.pages.count == 1 ? "Show the photo" : "Show the \(receipt.pages.count) photos")
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        TextField("Where was it?", text: $receipt.title)
                            .font(Theme.Font.headline)
                            .accessibilityLabel("Where was it?")
                        HStack {
                            TextField("Total", text: $receipt.totalText, prompt: Text(receipt.formatter.string(.zero)))
                                .font(Theme.Font.amountLarge)
                                .keyboardType(.decimalPad)
                                .accessibilityLabel("Total")
                            CurrencyChip(code: receipt.cost.currencyCode, likely: model.likelyCurrencies(for: receipt)) { code in
                                Task { await model.setCurrency(code, of: receipt.id) }
                            }
                        }
                    }
                }
            } footer: {
                Text("What was paid in all. Added a tip by hand? Put it in here.")
            }

            if receipt.cost.isForeign {
                BillCostFields(cost: receipt.cost) { receipt.typeRate($0) } typeCost: { receipt.typeCost($0) }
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
                Text("Tap an item to fix it or say who had it. The rest is split by everyone. Tax and tip follow what each person had.")
            }
        }
        .receiptForm()
        .animation(.snappy, value: open)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Check receipt")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPhoto) { PhotoSheet(photos: receipt.pages) }
        .sheet(isPresented: $asking) { ScanQuestionsView(model: model, receipt: $receipt) }
        // Looking at an item answers the question about it.
        .onChange(of: open) { old, _ in
            if let index = receipt.items.firstIndex(where: { $0.id == old }), receipt.price(of: receipt.items[index]) != nil { receipt.items[index].doubt = nil }
        }
    }

    /// Straight about how well it read.
    private var statusSection: some View {
        let questions = model.questions(for: receipt)
        return Section {
            if !questions.isEmpty {
                Label(questions.count == 1 ? "1 thing I'm not sure about" : "\(questions.count) things I'm not sure about", systemImage: "questionmark.circle.fill")
                    .font(Theme.Font.headline)
                Button("Check them one by one") { asking = true }
                    .accessibilityIdentifier("checkDoubts")
            } else if model.isConfident(about: receipt) {
                Label("Everything adds up", systemImage: "checkmark.circle.fill")
                    .font(Theme.Font.headline)
            } else {
                Label(receipt.items.isEmpty ? "No items could be read" : receipt.isOneAnyway ? "Compare the items with the photos" : receipt.hasPrintedSum && !receipt.namesChecked ? "It adds up, but check the names" : receipt.hasPrintedSum ? "Nothing left to check" : "No printed total to compare with",
                      systemImage: "doc.text.magnifyingglass")
                    .font(Theme.Font.headline)
            }
            Menu("Add a photo of this receipt", systemImage: "plus.viewfinder") {
                if ReceiptCamera.isAvailable { Button("Camera", systemImage: "camera") { addPhotos(true) } }
                Button("Photos", systemImage: "photo.on.rectangle") { addPhotos(false) }
            }
        } footer: {
            Text(questions.isEmpty ? "Worn print can still fool me, so glance over the names."
                                   : "You can also save it as it is, or add a sharper photo and I'll put them together.")
        }
    }

    private var separateSection: some View {
        Section {
            Label("These photos look like \(receipt.separate.count) receipts", systemImage: "square.on.square")
                .font(Theme.Font.headline)
            Button("Separate them") { Task { await model.separate(receipt.id) } }
            Button("It's one receipt") { Task { await model.keepTogether(receipt.id) } }
        }
    }

    @ViewBuilder
    private func row(_ item: Binding<ScanModel.Item>) -> some View {
        let isOpen = open == item.wrappedValue.id
        if isOpen {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if item.wrappedValue.doubt != nil { LineStrip(strip: item.wrappedValue.strip) }
                ItemFields(title: item.title, amountText: item.amountText, formatter: receipt.formatter)
                WhoHadIt(selection: item.members, members: model.members)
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
                        if let doubt = item.wrappedValue.doubt {
                            ReceiptCaption(doubt == .price ? String(localized: "Is the price right?") : String(localized: "Is the name right?"),
                                           color: Theme.Color.negative)
                        } else {
                            ReceiptCaption(model.who(had: item.wrappedValue),
                                           color: item.wrappedValue.members.isEmpty ? Theme.Color.textSecondary : Theme.Color.textPrimary)
                        }
                    }
                    Spacer(minLength: Theme.Space.s)
                    if let amount = receipt.price(of: item.wrappedValue) {
                        AmountText(money: amount, formatter: receipt.formatter)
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
