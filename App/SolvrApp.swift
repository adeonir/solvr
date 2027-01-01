import AppKit
import Core
import OSLog
import SwiftUI

@main
struct SolvrApp: App {
    @NSApplicationDelegateAdaptor(SolvrApplicationDelegate.self) private var appDelegate
    @AppStorage(AppearanceMode.key, store: LaunchData.current.defaults) private var modeName = AppearanceMode.auto.rawValue
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    /// Set on the app rather than through preferredColorScheme: a nil color
    /// scheme does not return a window to the macOS appearance until the
    /// window is activated again.
    private func applyAppearance() {
        NSApp.appearance = AppearanceMode(stored: modeName).appearance
    }

    var body: some Scene {
        // A launch can restore no window, so the action cannot come from the view of a window.
        let _ = appDelegate.mainWindows.openWindow = openWindow
        let _ = appDelegate.access.openSettings = { openSettings() }

        Window("Solvr", id: SceneMainWindowPresentation.sceneID) {
            SheetEditorView(access: appDelegate.access)
                .background(MainWindowTracker(coordinator: appDelegate.access))
                .onChange(of: modeName, initial: true) { applyAppearance() }
        }
        .defaultSize(width: 648, height: 498)
        .commands { MainWindowCommands(access: appDelegate.access, updateModel: appDelegate.updateModel) }

        Settings {
            SettingsTabs(access: appDelegate.access, updateModel: appDelegate.updateModel, telemetry: appDelegate.telemetry)
                .onChange(of: modeName, initial: true) { applyAppearance() }
        }
    }
}

private struct Palette: Equatable {
    let background: NSColor
    let text: NSColor
    let lineNumber: NSColor
    let lineNumberActive: NSColor
    let result: NSColor
    let error: NSColor
    let caret: NSColor
    let sidebar: NSColor
    let tertiaryText: NSColor
    let secondaryText: NSColor
    let activeLine: NSColor
    let selectedSheet: NSColor
    let border: NSColor
    private let syntax: [SyntaxKind: NSColor]

    func color(for kind: SyntaxKind) -> NSColor {
        syntax[kind] ?? text
    }

    init(_ theme: Theme) {
        func color(_ value: ThemeColor) -> NSColor {
            NSColor(srgbRed: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
        }
        background = color(theme.background)
        text = color(theme.text)
        lineNumber = color(theme.lineNumber)
        lineNumberActive = color(theme.lineNumberActive)
        result = color(theme.result)
        error = color(theme.error)
        caret = color(theme.caret)
        sidebar = color(theme.sidebar)
        tertiaryText = color(theme.tertiaryText)
        secondaryText = color(theme.secondaryText)
        activeLine = color(theme.activeLine)
        selectedSheet = text.withAlphaComponent(0.07)
        border = color(theme.border)
        syntax = Dictionary(uniqueKeysWithValues: SyntaxKind.allCases.map { ($0, color(theme.color(for: $0))) })
    }
}

@MainActor
private struct SheetEditorView: View {
    let access: AccessCoordinator
    private let exchangeRates = ApplicationExchangeRates.shared.service
    private let cityTimeZones = ApplicationCityTimeZones.shared.service
    @State private var coordinator = SheetRefreshCoordinator()
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(AppearanceMode.key, store: LaunchData.current.defaults) private var modeName = AppearanceMode.auto.rawValue
    @AppStorage(AppearanceMode.lightThemeKey, store: LaunchData.current.defaults) private var lightThemeID = Theme.defaultLight.id
    @AppStorage(AppearanceMode.darkThemeKey, store: LaunchData.current.defaults) private var darkThemeID = Theme.defaultDark.id
    @AppStorage(PrecisionSettingsView.generalKey, store: LaunchData.current.defaults) private var generalPrecision = PrecisionSetting.generalDefault
    @AppStorage(PrecisionSettingsView.cryptoKey, store: LaunchData.current.defaults) private var cryptoPrecision = PrecisionSetting.cryptoDefault
    @AppStorage(AppearanceSettingsView.familyKey, store: LaunchData.current.defaults) private var fontFamily = SheetTypography.defaultFamily
    @AppStorage(AppearanceSettingsView.sizeKey, store: LaunchData.current.defaults) private var fontSize = TypographySetting.sizeDefault
    @AppStorage(AppearanceSettingsView.lineHeightKey, store: LaunchData.current.defaults) private var lineHeight = TypographySetting.lineHeightDefault
    @State private var sheetText = ""
    @State private var displayedActiveSheetID: UUID?
    @State private var searchActivation: SearchEditorActivation?
    @State private var editorFocusRequest = 0
    @FocusState private var titleFocused: Bool
    @FocusState private var searchFocused: Bool
    @State private var window = MainWindowSheets(
        store: SheetStore(folder: LaunchData.current.folder.appending(path: "Sheets", directoryHint: .isDirectory)),
        folderList: .shared,
        defaults: LaunchData.current.defaults,
        saveTimer: AppSaveTimer(),
        expiryTimer: AppSaveTimer(tolerance: .zero),
        telemetry: SolvrApplicationDelegate.telemetry
    )
    @State private var isNamingFolder = false
    @State private var foldersHeight: CGFloat = 0
    private let folderList = FolderList.shared

    private var palette: Palette {
        Palette(Theme.active(
            mode: AppearanceMode(stored: modeName),
            systemIsDark: colorScheme == .dark,
            lightID: lightThemeID,
            darkID: darkThemeID
        ))
    }

    var body: some View {
        SidebarSplitView(sidebar: sidebar) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Spacer()
                    HeaderButton(title: "New Folder", systemImage: "folder.badge.plus", color: Color(nsColor: palette.secondaryText)) {
                        isNamingFolder = true
                    }
                    .accessibilityIdentifier(AccessibilityIdentifiers.newFolderButton)
                    HeaderButton(title: "New Sheet", systemImage: "square.and.pencil", color: Color(nsColor: palette.secondaryText), action: window.createSheetBesideOpenSheet)
                    if let deleted = window.selectedDeletedSheet {
                        HeaderMenu(title: "More", systemImage: "ellipsis.circle", color: Color(nsColor: palette.secondaryText)) {
                            deletedSheetActions(deleted)
                        }
                        .accessibilityIdentifier(AccessibilityIdentifiers.deletedSheetMenu)
                    }
                }
                .padding(.leading, 8)
                .padding(.trailing, 10)
                .frame(height: MainWindowLayout.titleBarHeight)
                if let deleted = window.selectedDeletedSheet {
                    Text(deleted.title)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color(nsColor: palette.text))
                        .opacity(0.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                        .accessibilityIdentifier(AccessibilityIdentifiers.sheetTitle)
                } else {
                    TextField("Title", text: $window.typedTitle)
                        .textFieldStyle(.plain)
                        .font(.system(size: 22, weight: .bold))
                        .focused($titleFocused)
                        .onSubmit(window.renameOpenSheet)
                        .onExitCommand(perform: discardTypedTitle)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                }
                SheetTextView(
                    text: $sheetText,
                    searchActivation: $searchActivation,
                    editorFocusRequest: editorFocusRequest,
                    displayedSheetID: displayedActiveSheetID,
                    results: coordinator.results.map(SheetLineResult.init),
                    typography: typography,
                    palette: palette,
                    isEditable: window.selectedDeletedSheet == nil,
                    onFocusLost: window.endEditing
                ) { updatedText in
                    guard window.selectedDeletedID == nil else { return }
                    sheetText = updatedText
                    coordinator.sheetTextEdited(updatedText)
                    window.edit(updatedText)
                }
                .opacity(window.selectedDeletedSheet == nil ? 1 : 0.5)
                if let total = coordinator.total {
                    SheetTotalView(total: total, palette: palette)
                }
            }
        }
        .frame(minWidth: 500, minHeight: 300)
        .background(Color(nsColor: palette.background).ignoresSafeArea())
        .background(WindowChrome(background: palette.background))
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar(removing: .title)
        .ignoresSafeArea(.container, edges: .top)
        .alert("Delete \"\(window.sheetToDelete?.title ?? "")\"?", isPresented: isPresented($window.sheetToDelete), presenting: window.sheetToDelete) { sheet in
            Button("Delete", role: .destructive) {
                window.delete(sheet)
            }
            Button("Cancel", role: .cancel) { window.sheetToDelete = nil }
        } message: { _ in
            Text(MainWindowSheets.sheetDeletionMessage)
        }
        .alert("Delete \"\(window.folderToDelete?.name ?? "")\"?", isPresented: isPresented($window.folderToDelete), presenting: window.folderToDelete) { folder in
            Button("Delete", role: .destructive) {
                window.delete(folder)
            }
            Button("Cancel", role: .cancel) { window.folderToDelete = nil }
        } message: { _ in
            Text(MainWindowSheets.folderDeletionMessage)
        }
        .alert("Delete \"\(window.sheetToDeletePermanently?.title ?? "")\" Permanently?", isPresented: isPresented($window.sheetToDeletePermanently), presenting: window.sheetToDeletePermanently) { sheet in
            Button("Delete Permanently", role: .destructive) {
                window.deletePermanently(sheet)
            }
            Button("Cancel", role: .cancel) { window.sheetToDeletePermanently = nil }
        } message: { _ in
            Text(MainWindowSheets.permanentDeletionMessage)
        }
        .sheet(isPresented: $isNamingFolder) {
            NewFolderDialog(create: folderList.create)
        }
        .onAppear {
            coordinator.requestCityData = { names in
                ApplicationCityTimeZones.shared.resolve(names)
            }
            let family = SheetFonts.resolvedFamily(fontFamily, in: InstalledFonts.faces)
            if family != fontFamily {
                fontFamily = family
            }
            window.load()
            showSelectedSheet()
            access.mainWindowContentAppeared(createSheet: createSheetUnlessADialogIsOpen)
        }
        .onChange(of: window.selectedID) { showDisplayedSheet() }
        .onChange(of: window.selectedDeletedID) { showDisplayedSheet() }
        .onChange(of: titleFocused) { _, focused in
            if !focused {
                window.renameOpenSheet()
            }
        }
        .onChange(of: exchangeRates.snapshot) { _, snapshot in
            coordinator.exchangeRatesChanged(snapshot)
        }
        .onChange(of: cityTimeZones.snapshot) { _, snapshot in
            coordinator.cityTimeZonesChanged(snapshot)
        }
        .onChange(of: [generalPrecision, cryptoPrecision]) { _, _ in
            coordinator.precisionChanged(
                displayPrecision: storedPrecision.general,
                cryptoPrecision: storedPrecision.crypto
            )
        }
        .onChange(of: coordinator.cityNames) { _, names in
            ApplicationCityTimeZones.shared.resolve(names)
        }
        .onDisappear { window.saveText(); window.endEditing(); coordinator.closeSheet(); access.mainWindowContentDisappeared() }
    }

    private var sidebar: some View {
        let results = window.searchResults
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Spacer()
                if results == nil {
                    SortOrderMenu(order: folderList.sortOrder, color: Color(nsColor: palette.secondaryText)) {
                        folderList.choose($0, sheets: window.sheets)
                    }
                }
            }
            .padding(.trailing, 10)
            .frame(height: MainWindowLayout.titleBarHeight)
            ScrollViewReader { proxy in
                ZStack {
                    sidebarSheetList
                        .opacity(results == nil ? 1 : 0)
                        .accessibilityHidden(results != nil)
                        .allowsHitTesting(results == nil)
                    if let results {
                        sidebarSearchResults(results)
                            .background(Color(nsColor: palette.sidebar))
                    }
                }
                .onChange(of: window.revealSelectionCount) {
                    guard let selectedID = window.selectedID else { return }
                    DispatchQueue.main.async {
                        proxy.scrollTo(selectedID)
                    }
                }
            }
            sidebarSearchField
        }
        .frame(maxHeight: .infinity)
        .background(SecondaryClickObserver { titleFocused = false })
        .background(Color(nsColor: palette.sidebar))
    }

    private var sidebarSheetList: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 0) {
                    LazyVStack(spacing: 4) {
                        folderRows
                    }
                    .padding(.bottom, !folderList.folders.isEmpty && !unfiledSheets.isEmpty ? Self.sidebarSectionSpacing : 0)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { foldersHeight = $0 }
                    areaBelowFolders(minHeight: viewport.size.height - foldersHeight)
                }
                .padding(.horizontal, 8)
                .background(KnobOpacity())
            }
        }
    }

    private func sidebarSearchResults(_ results: [SheetSearchResult]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(results.isEmpty ? "No Results" : results.count == 1 ? "1 Result" : "\(results.count) Results")
                            .font(.system(size: 12, weight: .semibold))
                            .fixedSize(horizontal: true, vertical: false)
                            .accessibilityAddTraits(.isHeader)
                        if window.hasUnreadableActiveSheets {
                            Text("Some sheets couldn’t be read.")
                                .font(.system(size: 11))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .foregroundStyle(Color(nsColor: palette.secondaryText))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 24)
                    ForEach(results) { result in
                        let folderName = folderList.folders.first { $0.id == result.sheet.folderID }?.name
                        let isHighlighted = window.searchSelectionID == result.id
                        sidebarRow(
                            result.sheet,
                            searchRow: SheetSearchRow(result: result, folderName: folderName),
                            isHighlighted: isHighlighted
                        ) {
                            openSearchResult(result)
                        }
                        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
                    }
                }
                .padding(.top, 8)
                .padding(.horizontal, 8)
                .background(KnobOpacity())
            }
            .onChange(of: window.searchSelectionID) { _, id in
                guard let id else { return }
                proxy.scrollTo(id)
            }
        }
    }

    private var sidebarSearchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(Color(nsColor: palette.secondaryText))
                .accessibilityHidden(true)
            TextField("Search", text: $window.searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Color(nsColor: palette.text))
                .focused($searchFocused)
                .onKeyPress(.upArrow) {
                    window.moveSearchSelectionUp()
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    window.moveSearchSelectionDown()
                    return .handled
                }
                .onKeyPress(.return) {
                    openKeyboardSearchSelection()
                    return .handled
                }
                .onExitCommand(perform: clearSearchAndFocusEditor)
                .pointerStyle(.horizontalText)
            if !window.searchQuery.isEmpty {
                Button(action: clearSearch) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color(nsColor: palette.secondaryText))
                        .frame(width: 16, height: 16)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel("Clear Search")
                .help("Clear Search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: palette.background))
                .onTapGesture { searchFocused = true }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(searchFocused ? Color.accentColor : Color(nsColor: palette.border), lineWidth: searchFocused ? 2 : 1)
                .allowsHitTesting(false)
        }
        .padding(8)
    }

    private func clearSearch() {
        window.searchQuery = ""
        searchFocused = true
    }

    private func clearSearchAndFocusEditor() {
        window.searchQuery = ""
        searchFocused = false
        editorFocusRequest += 1
    }

    private static let minimumDropStripHeight: CGFloat = 40
    private static let sidebarSectionSpacing: CGFloat = 16

    private var unfiledSheets: [StoredSheet] {
        SheetActions.sheets(window.sheets, in: nil, of: folderList.folders)
    }

    private func areaBelowFolders(minHeight: CGFloat) -> some View {
        LazyVStack(spacing: 4) {
            ForEach(unfiledSheets) { sheet in
                sidebarRow(sheet)
                    .id(sheet.id)
            }
            recentlyDeletedSection
        }
        .frame(minHeight: max(minHeight, Self.minimumDropStripHeight), alignment: .top)
        .contentShape(Rectangle())
        .dropDestination(for: SidebarItem.self) { items, _ in window.drop(items, into: nil) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityIdentifiers.areaBelowFolders)
    }

    @ViewBuilder
    private var recentlyDeletedSection: some View {
        if !window.deletedSheets.isEmpty {
            VStack(spacing: 0) {
                Button {
                    window.toggleRecentlyDeleted()
                } label: {
                    HStack(spacing: 4) {
                        Text("Recently Deleted")
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                        Image(systemName: window.isRecentlyDeletedExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .frame(width: 10, height: 10)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(Color(nsColor: palette.secondaryText))
                    .padding(.leading, 12)
                    .padding(.trailing, 8)
                    .frame(height: 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityIdentifiers.recentlyDeletedToggle)
                if window.isRecentlyDeletedExpanded {
                    ForEach(window.deletedSheets) { deleted in
                        deletedSidebarRow(deleted)
                    }
                }
            }
            .contentShape(Rectangle())
            .dropDestination(for: SidebarItem.self) { items, _ in window.dropOnRecentlyDeleted(items) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AccessibilityIdentifiers.recentlyDeletedSection)
            .padding(.top, !folderList.folders.isEmpty || !unfiledSheets.isEmpty ? Self.sidebarSectionSpacing : 0)
        }
    }

    private func deletedSidebarRow(_ sheet: StoredSheet) -> some View {
        Button {
            window.openDeleted(sheet.id)
        } label: {
            let deletedAt = sheet.deletedAt ?? sheet.updated
            // One second past each full day, so rounding never leaves the previous count on the row.
            TimelineView(.periodic(from: deletedAt.addingTimeInterval(1), by: 24 * 60 * 60)) { timeline in
                sheetRowLabel(
                    sheet,
                    stamp: SheetStamp.timeLeft(deletedAt: deletedAt, now: timeline.date),
                    isSelected: window.selectedDeletedID == sheet.id
                )
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifiers.deletedSheetRow)
        .contextMenu {
            deletedSheetActions(sheet)
        }
    }

    @ViewBuilder
    private func deletedSheetActions(_ sheet: StoredSheet) -> some View {
        Button("Recover") { window.recover(sheet) }
        Divider()
        Button("Delete Permanently…", role: .destructive) { window.requestPermanentDeletion(sheet) }
    }

    @ViewBuilder
    private var folderRows: some View {
        let folders = folderList.ordered(with: window.sheets)
        ForEach(folders) { folder in
            let isOpen = !folderList.closedIDs.contains(folder.id)
            let contents = isOpen ? SheetActions.sheets(window.sheets, in: folder.id, of: folders) : []
            FolderRow(
                folder: folder,
                color: Color(nsColor: palette.secondaryText),
                fieldColors: FolderNameField.Colors(
                    text: Color(nsColor: palette.text),
                    background: Color(nsColor: palette.background),
                    border: Color(nsColor: palette.border)
                ),
                isOpen: isOpen,
                isDraggable: folderList.sortOrder == .manual,
                toggle: { folderList.toggle(folder.id) },
                rename: { folderList.rename(folder.id, to: $0) },
                delete: { window.requestDeletion(folder) },
                newFolder: { isNamingFolder = true },
                newSheet: { window.createSheet(in: folder.id) }
            )
            .padding(.top, folder.id == folders.first?.id ? 8 : 0)
            .dropDestination(for: SidebarItem.self) { items, _ in
                window.drop(items, into: folder.id)
                reorderFolders(items, onto: folder.id)
            }
            .padding(.bottom, contents.isEmpty ? 8 : 0)
            ForEach(contents) { sheet in
                sidebarRow(sheet)
                    .padding(.bottom, sheet.id == contents.last?.id ? 8 : 0)
                    .id(sheet.id)
            }
        }
    }

    private func sidebarRow(
        _ sheet: StoredSheet,
        searchRow: SheetSearchRow? = nil,
        isHighlighted: Bool = false,
        open: (() -> Void)? = nil
    ) -> some View {
        let isOpenSheet = window.selectedDeletedID == nil && window.selectedID == sheet.id
        let hasKeyboardSelection = searchRow != nil && window.searchSelectionID != nil
        return Button(action: open ?? { window.open(sheet.id) }) {
            sheetRowLabel(
                sheet,
                stamp: SheetStamp.text(for: sheet.updated),
                isSelected: hasKeyboardSelection ? isHighlighted : isOpenSheet,
                searchRow: searchRow
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifiers.sheetRow)
        .draggable(SidebarItem.sheet(sheet.id))
        .contextMenu {
            Button("Duplicate") { window.duplicate(sheet) }
            SheetMoveMenu(sheet: sheet, window: window, folderList: folderList)
            Divider()
            Button("Delete", role: .destructive) { window.requestDeletion(sheet) }
        }
    }

    private func sheetRowLabel(_ sheet: StoredSheet, stamp: String, isSelected: Bool, searchRow: SheetSearchRow? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(searchRow?.title ?? AttributedString(sheet.title))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(nsColor: palette.text))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(stamp)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(Color(nsColor: palette.tertiaryText))
            }
            Text(searchRow?.subtitle ?? AttributedString(SheetSearchRow.usualPreview(of: sheet.text)))
                .font(.system(size: 11))
                .foregroundStyle(Color(nsColor: palette.secondaryText))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            isSelected ? Color(nsColor: palette.selectedSheet) : Color.clear,
            in: RoundedRectangle(cornerRadius: 8)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8))
    }

    private func createSheetUnlessADialogIsOpen() {
        guard window.sheetToDelete == nil,
              window.folderToDelete == nil,
              window.sheetToDeletePermanently == nil,
              !isNamingFolder
        else { return }
        window.createSheetBesideOpenSheet()
    }

    private func discardTypedTitle() {
        window.discardTypedTitle()
        titleFocused = false
    }

    private func reorderFolders(_ items: [SidebarItem], onto targetID: UUID) {
        for case let .folder(id) in items {
            folderList.move(id, onto: targetID, sheets: window.sheets)
        }
    }

    private func isPresented(_ item: Binding<(some Any)?>) -> Binding<Bool> {
        Binding(
            get: { item.wrappedValue != nil },
            set: {
                if !$0 {
                    item.wrappedValue = nil
                }
            }
        )
    }

    private func showDisplayedSheet() {
        if let deleted = window.selectedDeletedSheet {
            displayedActiveSheetID = nil
            sheetText = deleted.text
            openSheet()
        } else {
            showSelectedSheet()
        }
    }

    private func showSelectedSheet() {
        guard let sheet = window.showSelectedSheet() else { return }
        displayedActiveSheetID = sheet.id
        sheetText = sheet.text
        openSheet()
    }

    private func openSearchResult(_ result: SheetSearchResult) {
        window.open(result.id)
        searchActivation = SearchEditorActivation(result: result)
    }

    private func openKeyboardSearchSelection() {
        guard let result = window.openSearchSelection() else { return }
        searchActivation = SearchEditorActivation(result: result)
    }

    private func openSheet() {
        let locale = Locale.current
        coordinator.openSheet(
            sheetText,
            in: EvaluationContext(
                localeIdentifier: locale.identifier,
                timeZone: .current,
                now: Date(),
                displayPrecision: storedPrecision.general,
                exchangeRates: exchangeRates.snapshot,
                cityTimeZones: cityTimeZones.snapshot,
                cryptoPrecision: storedPrecision.crypto
            )
        )
    }

    private var typography: SheetTypography {
        TypographySetting.typography(
            family: SheetFonts.resolvedFamily(fontFamily, in: InstalledFonts.faces),
            size: fontSize,
            lineHeight: lineHeight
        )
    }

    private var storedPrecision: (general: Int, crypto: Int) {
        (
            PrecisionSetting.stored(generalPrecision, in: PrecisionSetting.generalRange, default: PrecisionSetting.generalDefault),
            PrecisionSetting.stored(cryptoPrecision, in: PrecisionSetting.cryptoRange, default: PrecisionSetting.cryptoDefault)
        )
    }
}

@MainActor
private final class AppSaveTimer: SheetSaveTimer {
    private var task: Task<Void, Never>?
    private let tolerance: Duration?

    init(tolerance: Duration? = nil) {
        self.tolerance = tolerance
    }

    func schedule(afterMilliseconds delay: Int, _ action: @escaping @MainActor () -> Void) {
        cancel()
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(delay))
        task = Task { [tolerance] in
            try? await Task.sleep(until: deadline, tolerance: tolerance)
            guard !Task.isCancelled else { return }
            action()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}

private struct WindowChrome: NSViewRepresentable {
    let background: NSColor

    func makeNSView(context _: Context) -> ChromeView {
        let view = ChromeView()
        view.background = background
        return view
    }

    func updateNSView(_ view: ChromeView, context _: Context) {
        view.background = background
    }
}

@MainActor
private final class ChromeView: NSView {
    var background = NSColor.windowBackgroundColor {
        didSet { window?.backgroundColor = background }
    }

    private static let buttonInset: CGFloat = 19
    private static let buttonSpacing: CGFloat = 23

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        configure()
        DispatchQueue.main.async { [weak self] in self?.configure() }
        for name in [NSWindow.didResizeNotification, NSWindow.didEndLiveResizeNotification, NSWindow.didExitFullScreenNotification] {
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.placeWindowButtons() }
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        placeWindowButtons()
        DispatchQueue.main.async { [weak self] in self?.placeWindowButtons() }
    }

    private func configure() {
        guard let window else { return }
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.styleMask.insert(.fullSizeContentView)
        window.backgroundColor = background
        placeWindowButtons()
    }

    private func placeWindowButtons() {
        guard let window, !window.styleMask.contains(.fullScreen),
              let bar = window.standardWindowButton(.closeButton)?.superview,
              let container = bar.superview
        else { return }
        let height = MainWindowLayout.titleBarHeight
        let containerFrame = NSRect(x: 0, y: window.frame.height - height, width: container.frame.width, height: height)
        if container.frame != containerFrame {
            container.frame = containerFrame
        }
        if bar.frame != container.bounds {
            bar.frame = container.bounds
        }
        let types: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        for (index, type) in types.enumerated() {
            guard let button = window.standardWindowButton(type) else { continue }
            let origin = NSPoint(
                x: Self.buttonInset + CGFloat(index) * Self.buttonSpacing,
                y: (height - button.frame.height) / 2
            )
            if button.frame.origin != origin {
                button.setFrameOrigin(origin)
            }
        }
    }
}

private struct KnobOpacity: NSViewRepresentable {
    func makeNSView(context _: Context) -> KnobOpacityView {
        KnobOpacityView()
    }

    func updateNSView(_: KnobOpacityView, context _: Context) {}
}

@MainActor
private final class KnobOpacityView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in
            guard let scrollView = self?.enclosingScrollView else { return }
            DimKnobScroller.install(in: scrollView)
        }
    }
}

private final class DimKnobScroller: NSScroller {
    static func install(in scrollView: NSScrollView) {
        guard !(scrollView.verticalScroller is DimKnobScroller) else { return }
        let scroller = DimKnobScroller()
        scroller.alphaValue = 0.35
        scrollView.verticalScroller = scroller
    }

    override class func scrollerWidth(for _: NSControl.ControlSize, scrollerStyle _: NSScroller.Style) -> CGFloat {
        12
    }

    override func drawKnobSlot(in _: NSRect, highlight _: Bool) {}
}

private struct SheetTotalView: View {
    let total: String
    let palette: Palette
    @State private var isHovered = false

    var body: some View {
        Text("Total: \(total)")
            .font(.system(size: 12, weight: isHovered ? .semibold : .regular))
            .monospacedDigit()
            .foregroundStyle(Color(nsColor: isHovered ? palette.text : palette.secondaryText))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
            .onHover { isHovered = $0 }
            .accessibilityLabel("Total \(total)")
    }
}

private struct Metrics {
    static let sidePadding: CGFloat = 24
    static let columnGap: CGFloat = 16
    static let bottomPadding: CGFloat = 24

    let font: NSFont
    let numberFont: NSFont
    let headingFont: NSFont
    let headingIsSynthetic: Bool
    let lineHeight: CGFloat
    let numberColumn: CGFloat
    let errorIcon: NSImage

    init(typography: SheetTypography) {
        let selection = SheetFonts.selection(for: typography.family, in: InstalledFonts.faces)
        font = Self.font(selection?.text.name, size: typography.textSize, weight: .regular)
        numberFont = Self.font(selection?.text.name, size: typography.lineNumberSize, weight: .regular)
        headingFont = Self.font(selection?.heading.name, size: typography.headingSize, weight: .bold)
        headingIsSynthetic = selection?.isHeadingSynthetic ?? false
        lineHeight = typography.lineHeightInPixels
        numberColumn = ("000" as NSString).size(withAttributes: [.font: font]).width
        errorIcon = NSImage(systemSymbolName: "exclamationmark.circle", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: typography.textSize, weight: .regular)) ?? NSImage()
    }

    private static func font(_ name: String?, size: Double, weight: NSFont.Weight) -> NSFont {
        if let name, let font = NSFont(name: name, size: size) {
            return font
        }
        return NSFont.monospacedSystemFont(ofSize: size, weight: weight)
    }
}

private struct SearchEditorActivation {
    let id = UUID()
    let result: SheetSearchResult
}

private struct SheetTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var searchActivation: SearchEditorActivation?
    var editorFocusRequest: Int
    var displayedSheetID: UUID?
    var results: [SheetLineResult]
    var typography: SheetTypography
    var palette: Palette
    var isEditable: Bool = true
    var onFocusLost: () -> Void
    var onEdit: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        DimKnobScroller.install(in: scrollView)
        scrollView.drawsBackground = false
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: Metrics.bottomPadding, right: 0)

        let textView = ShortcutTextView()
        textView.palette = palette
        textView.typography = typography
        textView.isRichText = false
        textView.isSelectable = true
        textView.isEditable = isEditable
        textView.drawsBackground = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = false
        textView.textContainer?.lineFragmentPadding = 0
        textView.insertionPointColor = palette.caret
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.delegate = context.coordinator
        textView.onFocusLost = onFocusLost
        textView.onCommentShortcut = { textView in
            let lineIndexes = context.coordinator.selectedLineIndexes(in: textView)
            let updated = CommentShortcut.toggle(textView.string, lines: lineIndexes)
            textView.string = updated
            textView.applySheetStyle()
            text = updated
            onEdit(updated)
        }
        textView.string = text
        textView.applySheetStyle()
        textView.lineResults = results
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard let textView = scrollView.documentView as? ShortcutTextView else { return }
        textView.palette = palette
        textView.typography = typography
        textView.isEditable = isEditable
        let activation = searchActivation.flatMap { $0.result.id == displayedSheetID ? $0 : nil }
        if textView.string != text || (activation != nil && !textView.string.utf16.elementsEqual(text.utf16)) {
            textView.string = text
            textView.applySheetStyle()
        }
        if textView.lineResults != results {
            textView.lineResults = results
        }
        if let activation {
            // Let SwiftUI finish updating the window before changing its first responder.
            DispatchQueue.main.async {
                coordinator.focusSearchMatch(activation, in: textView)
            }
        }
        if editorFocusRequest != coordinator.handledEditorFocusRequest {
            coordinator.handledEditorFocusRequest = editorFocusRequest
            DispatchQueue.main.async {
                guard let window = textView.window else { return }
                window.makeFirstResponder(textView)
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SheetTextView
        var handledEditorFocusRequest: Int
        init(_ parent: SheetTextView) {
            self.parent = parent
            handledEditorFocusRequest = parent.editorFocusRequest
        }

        @MainActor
        func focusSearchMatch(_ activation: SearchEditorActivation, in view: NSTextView) {
            let result = activation.result
            guard parent.searchActivation?.id == activation.id, parent.displayedSheetID == result.id else { return }
            parent.searchActivation = nil
            guard view.window?.makeFirstResponder(view) == true,
                  let firstMatch = result.textRanges.first,
                  view.string.utf16.elementsEqual(result.sheet.text.utf16)
            else { return }

            let range = NSRange(firstMatch, in: result.sheet.text)
            view.setSelectedRange(NSRange(location: range.location, length: 0))
            view.scrollRangeToVisible(range)
        }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? ShortcutTextView else { return }
            view.applySheetStyle()
            parent.text = view.string
            parent.onEdit(view.string)
        }

        @MainActor
        func selectedLineIndexes(in view: NSTextView) -> [Int] {
            let source = view.string as NSString
            let selection = view.selectedRange()
            let start = min(selection.location, source.length)
            let end = min(NSMaxRange(selection), source.length)
            let startLine = source.substring(to: start).filter { $0 == "\n" }.count
            let endLine = source.substring(to: end).filter { $0 == "\n" }.count
            return Array(startLine ... endLine)
        }
    }
}

/// Stands in the results column beside a line that depends on an error.
private final class ErrorIconView: NSImageView {
    init() {
        super.init(frame: .zero)
        let message = Diagnostic.dependsOnError.message
        toolTip = message
        setAccessibilityLabel(message)
        setAccessibilityIdentifier(AccessibilityIdentifiers.dependentErrorIcon)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The page handles a click on the icon the same way as a click on a result.
    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }
}

private final class ShortcutTextView: FocusReportingTextView {
    var onCommentShortcut: ((ShortcutTextView) -> Void)?
    private var metrics = Metrics(typography: .default)

    var partsContext = EvaluationContext(
        localeIdentifier: Locale.current.identifier, timeZone: .current, now: Date(), displayPrecision: 2
    )

    var palette = Palette(.defaultLight) {
        didSet {
            guard palette != oldValue else { return }
            insertionPointColor = palette.caret
            applySheetStyle()
            needsDisplay = true
        }
    }

    var typography = SheetTypography.default {
        didSet {
            guard typography != oldValue else { return }
            metrics = Metrics(typography: typography)
            applySheetStyle()
            needsDisplay = true
        }
    }

    var lineResults: [SheetLineResult] = [] {
        didSet {
            updateContainerWidth()
            needsDisplay = true
        }
    }

    private var resultsReserve: CGFloat {
        let widest = lineResults
            .map { result in
                switch result {
                case .none: 0
                case let .value(text), let .error(text): (text as NSString).size(withAttributes: [.font: metrics.font]).width
                case .dependsOnError: metrics.errorIcon.size.width
                }
            }
            .max() ?? 0
        return widest > 0 ? widest + Metrics.columnGap : 0
    }

    private var leadingInset: CGFloat {
        Metrics.sidePadding + metrics.numberColumn + Metrics.columnGap
    }

    private var textBaselineOffset: CGFloat {
        Self.layoutBaseline(for: metrics.font, style: lineParagraphStyle)
            - Self.centeredBaseline(for: metrics.font, lineHeight: metrics.lineHeight)
    }

    private static func layoutBaseline(for font: NSFont, style: NSParagraphStyle) -> CGFloat {
        let storage = NSTextStorage(string: "0", attributes: [.font: font, .paragraphStyle: style])
        let layoutManager = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 1000, height: 1000))
        container.lineFragmentPadding = 0
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)
        layoutManager.ensureLayout(for: container)
        return layoutManager.location(forGlyphAt: 0).y
    }

    private static func centeredBaseline(for font: NSFont, lineHeight: CGFloat) -> CGFloat {
        (lineHeight + font.capHeight) / 2
    }

    private var lineParagraphStyle: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = metrics.lineHeight
        style.maximumLineHeight = metrics.lineHeight
        return style
    }

    func applySheetStyle() {
        guard !hasMarkedText(), let storage = textStorage else { return }
        let base: [NSAttributedString.Key: Any] = [
            .font: metrics.font,
            .foregroundColor: palette.text,
            .paragraphStyle: lineParagraphStyle,
            .baselineOffset: textBaselineOffset
        ]
        typingAttributes = base
        let source = storage.string as NSString
        storage.beginEditing()
        storage.setAttributes(base, range: NSRange(location: 0, length: source.length))
        let parts = lineParts(sheetText: storage.string, context: partsContext)
        var location = 0
        var lineIndex = 0
        while location < source.length {
            let line = source.lineRange(for: NSRange(location: location, length: 0))
            for part in lineIndex < parts.count ? parts[lineIndex] : [] {
                let range = NSRange(location: line.location + part.range.lowerBound, length: part.range.count)
                guard NSMaxRange(range) <= NSMaxRange(line) else { continue }
                storage.addAttribute(.foregroundColor, value: palette.color(for: part.kind), range: range)
                if part.kind == .heading {
                    storage.addAttribute(.font, value: metrics.headingFont, range: range)
                    if metrics.headingIsSynthetic {
                        storage.addAttribute(.strokeWidth, value: -3, range: range)
                    }
                }
            }
            location = NSMaxRange(line)
            lineIndex += 1
        }
        storage.endEditing()
        textContainerInset = NSSize(width: leadingInset, height: 0)
        updateContainerWidth()
    }

    private var updatingContainerWidth = false

    func updateContainerWidth() {
        guard !updatingContainerWidth else { return }
        updatingContainerWidth = true
        defer { updatingContainerWidth = false }
        let inset = NSSize(width: leadingInset, height: 0)
        if textContainerInset != inset {
            textContainerInset = inset
        }
        let width = max(frame.width - leadingInset - Metrics.sidePadding - resultsReserve, 1)
        if textContainer?.size.width != width {
            textContainer?.size = NSSize(width: width, height: .greatestFiniteMagnitude)
        }
        placeErrorIcons()
    }

    private var errorIcons: [ErrorIconView] = []

    /// A text view reports only its text to assistive apps, so the icons are added here.
    override func accessibilityChildren() -> [Any]? {
        (super.accessibilityChildren() ?? []) + NSAccessibility.unignoredChildren(from: errorIcons)
    }

    private func placeErrorIcons() {
        let indexes = lineResults.indices.filter { lineResults[$0] == .dependsOnError }
        guard !indexes.isEmpty || !errorIcons.isEmpty, let layoutManager else { return }
        let lines = lineFragments(layoutManager)
        let rects = indexes.filter { $0 < lines.count }.map { lines[$0].rect }
        while errorIcons.count > rects.count {
            errorIcons.removeLast().removeFromSuperview()
        }
        while errorIcons.count < rects.count {
            let icon = ErrorIconView()
            addSubview(icon)
            errorIcons.append(icon)
        }
        let size = metrics.errorIcon.size
        for (icon, rect) in zip(errorIcons, rects) {
            icon.image = metrics.errorIcon
            icon.contentTintColor = palette.error
            icon.frame = NSRect(
                x: bounds.width - Metrics.sidePadding - size.width,
                y: rect.minY + (metrics.lineHeight - size.height) / 2,
                width: size.width,
                height: size.height
            )
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateContainerWidth()
    }

    override func setSelectedRanges(
        _ ranges: [NSValue],
        affinity: NSSelectionAffinity,
        stillSelecting stillSelectingFlag: Bool
    ) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        needsDisplay = true
    }

    /// The text view sets the I-beam on its own, over the pointer of the sidebar handle.
    override func mouseMoved(with event: NSEvent) {
        if !isUnderSidebarHandle(event) {
            super.mouseMoved(with: event)
        }
    }

    override func cursorUpdate(with event: NSEvent) {
        if !isUnderSidebarHandle(event) {
            super.cursorUpdate(with: event)
        }
    }

    private func isUnderSidebarHandle(_ event: NSEvent) -> Bool {
        convert(event.locationInWindow, from: nil).x < SidebarHandle.pageOverlap
    }

    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        var caret = rect
        caret.size.height = 16
        caret.origin.y = rect.midY - 8
        caret.size.width = 2
        super.drawInsertionPoint(in: caret, color: color, turnedOn: flag)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let layoutManager, textContainer != nil else {
            super.draw(dirtyRect)
            return
        }
        let lines = lineFragments(layoutManager)
        let activeLine = activeLineIndex()

        if isEditable, selectedRange().length == 0, let activeLine, activeLine < lines.count {
            let rect = NSRect(
                x: Metrics.sidePadding - Metrics.columnGap,
                y: lines[activeLine].rect.minY,
                width: bounds.width - 2 * (Metrics.sidePadding - Metrics.columnGap),
                height: metrics.lineHeight
            )
            palette.activeLine.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
        }

        for (index, line) in lines.enumerated() {
            let numberAttributes: [NSAttributedString.Key: Any] = [
                .font: metrics.numberFont,
                .foregroundColor: index == activeLine ? palette.lineNumberActive : palette.lineNumber
            ]
            let number = "\(index + 1)" as NSString
            let numberSize = number.size(withAttributes: numberAttributes)
            number.draw(
                with: NSRect(
                    x: Metrics.sidePadding + metrics.numberColumn - numberSize.width,
                    y: line.rect.minY + Self.centeredBaseline(for: metrics.numberFont, lineHeight: metrics.lineHeight),
                    width: numberSize.width,
                    height: 0
                ),
                options: [],
                attributes: numberAttributes
            )
            let baseline = line.rect.minY + Self.centeredBaseline(for: metrics.font, lineHeight: metrics.lineHeight)

            guard index < lineResults.count else { continue }
            let resultText: NSString
            let resultColor: NSColor
            switch lineResults[index] {
            case .none, .dependsOnError:
                continue
            case let .value(text):
                resultText = text as NSString
                resultColor = palette.result
            case let .error(text):
                resultText = text as NSString
                resultColor = palette.error
            }
            let resultAttributes: [NSAttributedString.Key: Any] = [
                .font: metrics.font,
                .foregroundColor: resultColor
            ]
            let resultSize = resultText.size(withAttributes: resultAttributes)
            resultText.draw(
                with: NSRect(
                    x: bounds.width - Metrics.sidePadding - resultSize.width,
                    y: baseline,
                    width: resultSize.width,
                    height: 0
                ),
                options: [],
                attributes: resultAttributes
            )
        }

        super.draw(dirtyRect)
    }

    private func lineFragments(_ layoutManager: NSLayoutManager) -> [(rect: NSRect, baseline: CGFloat)] {
        guard let textContainer else { return [] }
        layoutManager.ensureLayout(for: textContainer)
        let source = string as NSString
        let origin = textContainerOrigin
        var fragments: [(rect: NSRect, baseline: CGFloat)] = []
        var location = 0
        while location < source.length {
            let line = source.lineRange(for: NSRange(location: location, length: 0))
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: line.location)
            var rect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
            rect.origin.x += origin.x
            rect.origin.y += origin.y
            let baseline = layoutManager.location(forGlyphAt: glyphIndex).y
            fragments.append((rect, baseline))
            location = NSMaxRange(line)
        }
        if source.length == 0 || source.hasSuffix("\n") {
            var rect = layoutManager.extraLineFragmentRect
            if source.length == 0 || rect.isEmpty {
                rect = NSRect(x: 0, y: CGFloat(fragments.count) * metrics.lineHeight, width: 0, height: metrics.lineHeight)
            }
            rect.origin.x += origin.x
            rect.origin.y += origin.y
            let baseline = fragments.last?.baseline
                ?? (rect.height - (metrics.font.ascender - metrics.font.descender)) / 2 + metrics.font.ascender
            fragments.append((rect, baseline))
        }
        return fragments
    }

    private func activeLineIndex() -> Int? {
        let source = string as NSString
        let caret = min(selectedRange().location, source.length)
        return source.substring(to: caret).filter { $0 == "\n" }.count
    }

    override func keyDown(with event: NSEvent) {
        if isEditable,
           event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "/"
        {
            onCommentShortcut?(self)
            return
        }
        super.keyDown(with: event)
    }
}
