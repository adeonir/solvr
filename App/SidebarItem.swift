import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// What is dragged in the sidebar. Sheets and folders share one type, because a folder row
/// with a drop destination for each type never receives the folder drop.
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
