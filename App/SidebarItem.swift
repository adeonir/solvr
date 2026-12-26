import CoreTransferable
import Foundation
import UniformTypeIdentifiers

enum SidebarItem: Codable, Transferable {
    case sheet(UUID)
    case folder(UUID)

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .sidebarItem)
    }
}

private extension UTType {
    static let sidebarItem = UTType(exportedAs: "dev.adeonir.labs.Solvr.sidebar-item")
}
