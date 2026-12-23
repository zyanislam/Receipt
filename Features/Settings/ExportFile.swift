import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A file made on demand for the share sheet.
struct ExportFile: Transferable {
    let name: String
    let type: UTType
    /// Runs when it's shared, not before: a backup with photos takes a moment to put together.
    let make: @MainActor @Sendable () throws -> Data

    init(name: String, type: UTType, make: @escaping @MainActor @Sendable () throws -> Data) {
        self.name = name
        self.type = type
        self.make = make
    }

    init(name: String, data: Data, type: UTType) {
        self.init(name: name, type: type) { data }
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            try await SentTransferredFile(file.write())
        }
        .exportingCondition { $0.type == .json }
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            try await SentTransferredFile(file.write())
        }
        .exportingCondition { $0.type == .commaSeparatedText }
        FileRepresentation(exportedContentType: .png) { file in
            try await SentTransferredFile(file.write())
        }
        .exportingCondition { $0.type == .png }
    }

    private func write() async throws -> URL {
        let data = try await make()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }
}
