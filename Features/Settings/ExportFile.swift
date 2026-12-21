import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A file made on demand for the share sheet.
struct ExportFile: Transferable {
    let name: String
    let data: Data
    let type: UTType

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            try SentTransferredFile(file.write())
        }
        .exportingCondition { $0.type == .json }
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            try SentTransferredFile(file.write())
        }
        .exportingCondition { $0.type == .commaSeparatedText }
        FileRepresentation(exportedContentType: .png) { file in
            try SentTransferredFile(file.write())
        }
        .exportingCondition { $0.type == .png }
    }

    private func write() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }
}
