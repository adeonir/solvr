import AppKit
import Core
import Foundation
import Observation
import OSLog

/// The sheets the main window lists, the open one, and what the actions of the window do to them.
@MainActor
@Observable
final class MainWindowSheets {
    static let sheetDeletionMessage = "This sheet moves to Recently Deleted and can be recovered for 30 days."
    static let folderDeletionMessage = "This folder is removed. Its sheets move to Recently Deleted and can be recovered for 30 days."
    static let permanentDeletionMessage = "This sheet will be removed permanently and cannot be recovered."
    private static let confirmedSheetDeletionKey = "confirmedFirstSheetDeletion"
    private static let confirmedFolderDeletionKey = "confirmedFirstFolderDeletion"

    private(set) var sheets: [StoredSheet] = []
    private(set) var deletedSheets: [StoredSheet] = []
    /// Expansion lives only in memory and starts collapsed each time the window opens.
    var isRecentlyDeletedExpanded = false
    /// The deleted sheet shown read-only in the main pane; nil shows the active `selectedID`.
    private(set) var selectedDeletedID: UUID?

    var selectedDeletedSheet: StoredSheet? {
        guard let selectedDeletedID else { return nil }
        return deletedSheets.first { $0.id == selectedDeletedID }
    }

    private(set) var selectedID: UUID? {
        didSet {
            if selectedID != oldValue {
                endEditing()
                if searchClosedFolderIDs != nil {
                    openedAnotherSheetInSearch = true
                }
            }
        }
    }

    var typedTitle = ""
    var searchQuery = "" {
        didSet {
            updateSearchSession()
            if searchQuery != oldValue {
                searchSelectionID = nil
            }
        }
    }

    private(set) var searchSelectionID: UUID?
    private(set) var revealSelectionCount = 0
    private(set) var hasUnreadableActiveSheets = false
    @ObservationIgnored private var searchClosedFolderIDs: Set<UUID>?
    @ObservationIgnored private var openedAnotherSheetInSearch = false

    var searchResults: [SheetSearchResult]? {
        guard selectedDeletedID == nil,
              let index = sheets.firstIndex(where: { $0.id == selectedID }),
              sheets[index].title != typedTitle
        else { return SheetSearchResult.matches(searchQuery, in: sheets) }

        var searchableSheets = sheets
        searchableSheets[index] = sheets[index].changing(title: typedTitle)
        return SheetSearchResult.matches(searchQuery, in: searchableSheets)
    }

    var sheetToDelete: StoredSheet?
    var folderToDelete: StoredFolder?
    var sheetToDeletePermanently: StoredSheet?
    @ObservationIgnored private var hasRecordedEdit = false
    private let store: SheetStore
    private let folderList: FolderList
    private let defaults: UserDefaults
    private let lastOpenedSheet: LastOpenedSheet
    private let autosave: SheetAutosave
    private let telemetry: TelemetryRecorder?
    private let now: () -> Date
    private let expiryTimer: any SheetSaveTimer
    private let logger = Logger(subsystem: "Solvr", category: "SheetStore")

    init(
        store: SheetStore,
        folderList: FolderList,
        defaults: UserDefaults,
        saveTimer: any SheetSaveTimer,
        expiryTimer: any SheetSaveTimer,
        notifications: NotificationCenter = .default,
        telemetry: TelemetryRecorder? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        self.folderList = folderList
        self.defaults = defaults
        self.telemetry = telemetry
        self.now = now
        self.expiryTimer = expiryTimer
        lastOpenedSheet = LastOpenedSheet(defaults: defaults)
        autosave = SheetAutosave(store: store, timer: saveTimer) { [logger] error in
            logger.error("Could not save sheet: \(error.localizedDescription)")
            telemetry?.recordFailure(of: .saveSheet, error: error)
        }
        for name in [NSWindow.willCloseNotification, NSApplication.willTerminateNotification] {
            notifications.addObserver(self, selector: #selector(saveOpenSheet), name: name, object: nil)
        }
    }

    /// Runs at launch and each time the window opens again, which starts on the last active sheet with
    /// Recently Deleted collapsed.
    func load() {
        searchClosedFolderIDs = nil
        openedAnotherSheetInSearch = false
        searchQuery = ""
        searchSelectionID = nil
        selectedDeletedID = nil
        isRecentlyDeletedExpanded = false
        var operation = TelemetryOperation.listSheets
        do {
            let result = try store.list()
            sheets = result.sheets
            hasUnreadableActiveSheets = !result.skipped.isEmpty
            for skipped in result.skipped {
                logger.error("Skipped \(skipped.url.path): \(skipped.reason)")
                telemetry?.recordFailure(of: .readSheet, category: .unreadableFile)
            }
            if sheets.isEmpty {
                operation = .createSheet
                let sheet = try store.create(title: "Untitled")
                sheets = [sheet]
            }
            selectedID = lastOpenedSheet.selection(in: sheets.map(\.id))
        } catch {
            logger.error("Could not list sheets: \(error.localizedDescription)")
            telemetry?.recordFailure(of: operation, error: error)
        }
        loadDeletedSheets()
    }

    private func loadDeletedSheets() {
        do {
            let result = try store.listRecentlyDeleted()
            deletedSheets = result.sheets
            expireDeletedSheets()
            for skipped in result.skipped {
                logger.error("Skipped \(skipped.url.path): \(skipped.reason)")
                telemetry?.recordFailure(of: .readSheet, category: .unreadableFile)
            }
        } catch {
            logger.error("Could not list deleted sheets: \(error.localizedDescription)")
            telemetry?.recordFailure(of: .listSheets, error: error)
        }
    }

    func toggleRecentlyDeleted() {
        if !isRecentlyDeletedExpanded {
            expireDeletedSheets()
        }
        isRecentlyDeletedExpanded.toggle()
    }

    /// Opens a deleted sheet read-only. The open active sheet is saved first, while the last
    /// opened active sheet and the active selection stay unchanged.
    func openDeleted(_ id: UUID) {
        guard deletedSheets.contains(where: { $0.id == id }) else { return }
        saveOpenSheet()
        selectedDeletedID = id
    }

    /// Moves a deleted sheet back to the active list through Core, restores and expands its
    /// folder, and opens the recovered sheet as the selected active sheet.
    func recover(_ sheet: StoredSheet) {
        saveOpenSheet()
        do {
            let recovered = try store.recover(sheet.id)
            deletedSheets.removeAll { $0.id == sheet.id }
            scheduleNextExpiry()
            sheets.removeAll { $0.id == recovered.id }
            sheets.append(recovered)
            sheets.sort(by: StoredSheet.isEditedLater)
            folderList.reload()
            openFolder(of: recovered)
            selectedDeletedID = nil
            selectedID = recovered.id
            typedTitle = recovered.title
            telemetry?.record(.recoverSheet)
        } catch {
            logger.error("Could not recover sheet: \(error.localizedDescription)")
            telemetry?.recordFailure(of: .recoverSheet, error: error)
        }
    }

    func requestPermanentDeletion(_ sheet: StoredSheet) {
        if defaults.bool(forKey: Self.confirmedSheetDeletionKey) {
            deletePermanently(sheet)
        } else {
            sheetToDeletePermanently = sheet
        }
    }

    /// Removes a deleted sheet for good. When it is the one open, the next row opens, or the previous
    /// one when it was last, and with no deleted sheet left the active selection shows again.
    func deletePermanently(_ sheet: StoredSheet) {
        sheetToDeletePermanently = nil
        guard let index = deletedSheets.firstIndex(where: { $0.id == sheet.id }),
              removePermanently(at: index) else { return }
        scheduleNextExpiry()
        defaults.set(true, forKey: Self.confirmedSheetDeletionKey)
        telemetry?.record(.deleteSheetPermanently)
    }

    private func expireDeletedSheets() {
        let current = now()
        for index in deletedSheets.indices.reversed() where deletedSheets[index].isExpired(now: current) {
            _ = removePermanently(at: index)
        }
        scheduleNextExpiry(after: current)
    }

    private func scheduleNextExpiry(after checkedAt: Date = .distantPast) {
        expiryTimer.cancel()
        // Skip failed removals until the next check so they cannot trigger an immediate retry loop.
        let deadlines = deletedSheets.lazy
            .compactMap(\.deletedAt)
            .map { $0.addingTimeInterval(RecentlyDeletedRetention.duration) }
            .filter { $0 > checkedAt }
        guard let next = deadlines.min() else { return }
        let milliseconds = max(0, next.timeIntervalSince(now()) * 1000)
        expiryTimer.schedule(afterMilliseconds: Int(milliseconds.rounded(.up))) { [weak self] in
            self?.expireDeletedSheets()
        }
    }

    private func removePermanently(at index: Int) -> Bool {
        let sheet = deletedSheets[index]
        do {
            try store.removePermanently(sheet.id)
            deletedSheets.remove(at: index)
            if selectedDeletedID == sheet.id {
                selectedDeletedID = deletedSheets.isEmpty ? nil : deletedSheets[min(index, deletedSheets.count - 1)].id
                if selectedDeletedID == nil {
                    discardTypedTitle()
                }
            }
            return true
        } catch {
            logger.error("Could not delete sheet permanently: \(error.localizedDescription)")
            telemetry?.recordFailure(of: .deleteSheetPermanently, error: error)
            return false
        }
    }

    /// Adds sheets moved in one deletion and keeps the newest deletion first, matching the store order.
    private func rememberDeleted(_ moved: [StoredSheet], at deletedAt: Date) {
        deletedSheets.append(contentsOf: moved.map { $0.recordingDeletion(at: deletedAt) })
        deletedSheets.sort(by: StoredSheet.isDeletedLater)
        scheduleNextExpiry()
    }

    func showSelectedSheet() -> StoredSheet? {
        guard let sheet = sheets.first(where: { $0.id == selectedID }) else { return nil }
        typedTitle = sheet.title
        lastOpenedSheet.record(sheet.id)
        return sheet
    }

    func open(_ id: UUID) {
        renameOpenSheet()
        if searchClosedFolderIDs != nil, selectedDeletedID != nil {
            openedAnotherSheetInSearch = true
        }
        selectedDeletedID = nil
        if searchSelectionID != nil {
            searchSelectionID = id
        }
        guard id != selectedID else { return }
        selectedID = id
        telemetry?.record(.openSheet)
    }

    func moveSearchSelectionUp() {
        moveSearchSelection(by: -1)
    }

    func moveSearchSelectionDown() {
        moveSearchSelection(by: 1)
    }

    private func moveSearchSelection(by offset: Int) {
        guard let results = searchResults, !results.isEmpty else {
            searchSelectionID = nil
            return
        }
        guard let currentID = searchSelectionID,
              let index = results.firstIndex(where: { $0.id == currentID })
        else {
            searchSelectionID = results[0].id
            return
        }
        let nextIndex = min(max(index + offset, 0), results.count - 1)
        searchSelectionID = results[nextIndex].id
    }

    @discardableResult
    func openSearchSelection() -> SheetSearchResult? {
        guard let results = searchResults, !results.isEmpty else { return nil }
        let target = searchSelectionID.flatMap { id in results.first { $0.id == id } } ?? results[0]
        open(target.id)
        return target
    }

    private func updateSearchSession() {
        if searchQuery.contains(where: { !$0.isWhitespace }) {
            if searchClosedFolderIDs == nil {
                searchClosedFolderIDs = folderList.closedIDs
                openedAnotherSheetInSearch = false
            }
        } else if searchClosedFolderIDs != nil {
            endSearchSession()
        }
    }

    private func endSearchSession() {
        guard let previousClosedIDs = searchClosedFolderIDs else { return }
        searchClosedFolderIDs = nil
        folderList.restoreClosed(previousClosedIDs)
        if openedAnotherSheetInSearch {
            openedAnotherSheetInSearch = false
            if let sheet = sheets.first(where: { $0.id == selectedID }) {
                openFolder(of: sheet)
                revealSelectionCount += 1
            }
        }
    }

    func edit(_ text: String) {
        guard selectedDeletedID == nil, let id = selectedID, let index = sheets.firstIndex(where: { $0.id == id }) else { return }
        let old = sheets.remove(at: index)
        sheets.insert(old.changing(updated: Date(), text: text), at: 0)
        autosave.edit(id, text: text)
        if !hasRecordedEdit, text != old.text {
            hasRecordedEdit = true
            telemetry?.record(.editSheet)
        }
    }

    @objc func saveOpenSheet() {
        renameOpenSheet()
        saveText()
    }

    /// The next change to the text counts as a new edit.
    func endEditing() {
        hasRecordedEdit = false
    }

    func saveText() {
        autosave.flush()
    }

    func createSheetBesideOpenSheet() {
        let openSheet = sheets.first { $0.id == selectedID }
        createSheet(in: openSheet.flatMap { SheetActions.folderID(of: $0, in: folderList.folders) })
    }

    func createSheet(in folderID: UUID?) {
        saveOpenSheet()
        selectedDeletedID = nil
        do {
            let sheet = try store.create(title: "Untitled", folderID: folderID)
            sheets.insert(sheet, at: 0)
            openFolder(of: sheet)
            selectedID = sheet.id
            telemetry?.record(.createSheet)
        } catch {
            logger.error("Could not create sheet: \(error.localizedDescription)")
            telemetry?.recordFailure(of: .createSheet, error: error)
        }
    }

    func discardTypedTitle() {
        if let sheet = sheets.first(where: { $0.id == selectedID }) {
            typedTitle = sheet.title
        }
    }

    func renameOpenSheet() {
        guard selectedDeletedID == nil, let id = selectedID, let sheet = sheets.first(where: { $0.id == id }), typedTitle != sheet.title else { return }
        let title = typedTitle
        do {
            sheets = try SheetActions(store: store).rename(id, title: title, sheets: sheets)
            telemetry?.record(.renameSheet)
        } catch {
            typedTitle = sheet.title
            logger.error("Could not rename sheet: \(error.localizedDescription)")
            // A blank title is refused input, not a failed operation.
            if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                telemetry?.recordFailure(of: .renameSheet, error: error)
            }
        }
    }

    func duplicate(_ source: StoredSheet) {
        renameOpenSheet()
        selectedDeletedID = nil
        do {
            let result = try SheetActions(store: store).duplicate(source.id, sheets: sheets, selectedID: selectedID)
            sheets = result.sheets
            openFolder(of: result.copy)
            selectedID = result.copy.id
            telemetry?.record(.duplicateSheet)
        } catch {
            logger.error("Could not duplicate sheet: \(error.localizedDescription)")
            telemetry?.recordFailure(of: .duplicateSheet, error: error)
        }
    }

    private func openFolder(of sheet: StoredSheet) {
        if let folderID = SheetActions.folderID(of: sheet, in: folderList.folders) {
            folderList.open(folderID)
        }
    }

    func move(_ id: UUID, to folderID: UUID?) {
        autosave.flush()
        do {
            sheets = try SheetActions(store: store).move(id, to: folderID, sheets: sheets)
            telemetry?.record(.moveSheet)
        } catch {
            logger.error("Could not move sheet: \(error.localizedDescription)")
            telemetry?.recordFailure(of: .moveSheet, error: error)
        }
    }

    func drop(_ items: [SidebarItem], into folderID: UUID?) {
        for case let .sheet(id) in items {
            guard let sheet = sheets.first(where: { $0.id == id }),
                  SheetActions.folderID(of: sheet, in: folderList.folders) != folderID
            else { continue }
            move(id, to: folderID)
        }
    }

    /// A sheet dropped on Recently Deleted is deleted as from its menu.
    func dropOnRecentlyDeleted(_ items: [SidebarItem]) {
        for case let .sheet(id) in items {
            guard let sheet = sheets.first(where: { $0.id == id }) else { continue }
            requestDeletion(sheet)
        }
    }

    func requestDeletion(_ sheet: StoredSheet) {
        if defaults.bool(forKey: Self.confirmedSheetDeletionKey) {
            delete(sheet)
        } else {
            sheetToDelete = sheet
        }
    }

    func delete(_ sheet: StoredSheet) {
        guard let index = sheets.firstIndex(where: { $0.id == sheet.id }) else { return }
        autosave.flush()
        var operation = TelemetryOperation.deleteSheet
        do {
            let deletedAt = now()
            try store.moveToRecentlyDeleted(sheet.id, deletedAt: deletedAt)
            telemetry?.record(.deleteSheet)
            defaults.set(true, forKey: Self.confirmedSheetDeletionKey)
            let next = SheetActions.sheetToOpen(afterDeleting: sheet.id, from: sheets, of: folderList.folders)
            sheets.remove(at: index)
            rememberDeleted([sheet], at: deletedAt)
            if sheets.isEmpty {
                operation = .createSheet
                let replacement = try store.create(title: "Untitled")
                sheets = [replacement]
                selectedID = replacement.id
            } else if selectedID == sheet.id {
                selectedID = next
            }
            sheetToDelete = nil
        } catch {
            logger.error("Could not delete sheet: \(error.localizedDescription)")
            telemetry?.recordFailure(of: operation, error: error)
            sheetToDelete = nil
        }
    }

    func requestDeletion(_ folder: StoredFolder) {
        if defaults.bool(forKey: Self.confirmedFolderDeletionKey) {
            delete(folder)
        } else {
            folderToDelete = folder
        }
    }

    func delete(_ folder: StoredFolder) {
        folderToDelete = nil
        autosave.flush()
        let deletedAt = now()
        let deletion = folderList.delete(folder.id, with: SheetActions(store: store), deletedAt: deletedAt)
        if deletion.isFolderDeleted {
            defaults.set(true, forKey: Self.confirmedFolderDeletionKey)
        }
        let moved = sheets.filter { deletion.deletedSheetIDs.contains($0.id) }
        sheets.removeAll { deletion.deletedSheetIDs.contains($0.id) }
        rememberDeleted(moved, at: deletedAt)
        do {
            if sheets.isEmpty {
                sheets = try [store.create(title: "Untitled")]
            }
            if !sheets.contains(where: { $0.id == selectedID }) {
                selectedID = sheets.max { $0.updated < $1.updated }?.id
            }
        } catch {
            logger.error("Could not create sheet: \(error.localizedDescription)")
            telemetry?.recordFailure(of: .createSheet, error: error)
        }
    }
}
