import AppKit
import Foundation

enum SidebarSection: String, CaseIterable, Identifiable, Codable {
    case system
    case apps
    case outputGroups

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .apps: return "Apps"
        case .outputGroups: return "Output Groups"
        }
    }
}

struct OutputDevice: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var symbol: String
    var enabled: Bool = true
    var volume: Double = 0.7
    var muted: Bool = false
}

struct OutputGroup: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var icon: String
    var devices: [OutputDevice]
    var isActive: Bool = false
}

struct RunningApp: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var bundleID: String? = nil
    var name: String
    var icon: String
    var volume: Double = 0.72
    var balance: Double = 0.0
    var muted: Bool = false
    var linkedToGroupID: UUID?
    var outputName: String
    var level: Double = 0.35
}

private struct StoreSnapshot: Codable {
    var groups: [OutputGroup]
    var selectedGroupID: UUID?
    var apps: [RunningApp]
    var globalVolume: Double
    var selectedSection: SidebarSection
}

@MainActor
final class OutputGroupStore: ObservableObject {
    @Published var groups: [OutputGroup] {
        didSet { save() }
    }

    @Published var selectedGroupID: UUID? {
        didSet { save() }
    }

    @Published var selectedSection: SidebarSection {
        didSet { save() }
    }

    @Published var globalVolume: Double {
        didSet { save() }
    }

    @Published var apps: [RunningApp] {
        didSet { save() }
    }

    private var workspaceObservers: [NSObjectProtocol] = []
    private let storageKey = "soundforge.output-groups.store"

    init() {
        if let snapshot = Self.loadSnapshot(from: storageKey) {
            groups = snapshot.groups
            selectedGroupID = snapshot.selectedGroupID ?? snapshot.groups.first?.id
            selectedSection = snapshot.selectedSection
            globalVolume = snapshot.globalVolume
            apps = snapshot.apps
            if groups.allSatisfy({ !$0.isActive }), let selectedGroupID {
                activateGroup(selectedGroupID)
            }
        } else {
            let sampleGroups = Self.sampleGroups
            groups = sampleGroups
            selectedGroupID = sampleGroups.first?.id
            selectedSection = .apps
            globalVolume = 0.82
            apps = Self.sampleApps
            if let firstIndex = groups.indices.first {
                groups[firstIndex].isActive = true
            }
        }

        syncRunningApps()
        observeWorkspaceNotifications()
    }

    var selectedGroup: OutputGroup? {
        if let selectedGroupID,
           let group = groups.first(where: { $0.id == selectedGroupID }) {
            return group
        }
        return groups.first
    }

    var selectedGroupIndex: Int? {
        guard let selectedGroupID else { return groups.indices.first }
        return groups.firstIndex(where: { $0.id == selectedGroupID })
    }

    var sidebarGroupsCount: Int {
        groups.count
    }

    var filteredApps: [RunningApp] {
        apps.filter { app in
            guard !searchQuery.isEmpty else { return true }
            return app.name.localizedCaseInsensitiveContains(searchQuery)
        }
    }

    @Published var searchQuery: String = ""

    func selectGroup(_ groupID: UUID) {
        selectedGroupID = groupID
        selectedSection = .outputGroups
    }

    func selectSection(_ section: SidebarSection) {
        selectedSection = section
    }

    func addGroup() {
        let name = uniqueGroupName(base: "New Group")
        let template = makeTemplateDevices()
        let group = OutputGroup(name: name, icon: "speaker.wave.3.fill", devices: template, isActive: false)
        groups.append(group)
        selectedGroupID = group.id
    }

    func deleteSelectedGroup() {
        guard groups.count > 1, let selectedGroupIndex else { return }
        let removingSelected = groups[selectedGroupIndex].id == selectedGroupID
        groups.remove(at: selectedGroupIndex)
        if removingSelected {
            selectedGroupID = groups.first?.id
            if let selectedGroupID {
                activateGroup(selectedGroupID)
            }
        }
    }

    func activateSelectedGroup() {
        guard let selectedGroupID else { return }
        activateGroup(selectedGroupID)
    }

    func activateGroup(_ groupID: UUID) {
        selectedGroupID = groupID
        selectedSection = .outputGroups
        for index in groups.indices {
            groups[index].isActive = groups[index].id == groupID
        }
        for index in apps.indices {
            if apps[index].linkedToGroupID == nil {
                apps[index].outputName = groups.first(where: { $0.id == groupID })?.name ?? apps[index].outputName
            }
        }
    }

    func updateSelectedGroupName(_ newName: String) {
        updateSelectedGroup { group in
            group.name = normalizedName(newName)
        }
    }

    func updateSelectedGroupIcon(_ icon: String) {
        updateSelectedGroup { group in
            group.icon = icon
        }
    }

    func setDeviceEnabled(_ deviceID: UUID, enabled: Bool) {
        updateSelectedGroupDevice(deviceID) { device in
            device.enabled = enabled
        }
    }

    func setDeviceVolume(_ deviceID: UUID, volume: Double) {
        updateSelectedGroupDevice(deviceID) { device in
            device.volume = volume
        }
    }

    func toggleDeviceMute(_ deviceID: UUID) {
        updateSelectedGroupDevice(deviceID) { device in
            device.muted.toggle()
        }
    }

    func toggleDeviceEnabled(_ deviceID: UUID) {
        updateSelectedGroupDevice(deviceID) { device in
            device.enabled.toggle()
        }
    }

    func updateSearchQuery(_ query: String) {
        searchQuery = query
    }

    func setGlobalVolume(_ volume: Double) {
        let clamped = min(max(volume, 0.0), 1.0)
        globalVolume = clamped
        applySystemOutputVolume(clamped)
    }

    func setAppVolume(_ appID: UUID, volume: Double) {
        updateApp(appID) { app in
            app.volume = volume
        }
    }

    func setAppBalance(_ appID: UUID, balance: Double) {
        updateApp(appID) { app in
            app.balance = balance
        }
    }

    func toggleAppMute(_ appID: UUID) {
        updateApp(appID) { app in
            app.muted.toggle()
        }
    }

    func routeApp(_ appID: UUID, to outputName: String, groupID: UUID? = nil) {
        updateApp(appID) { app in
            app.outputName = outputName
            app.linkedToGroupID = groupID
        }
    }

    func toggleAppLink(_ appID: UUID) {
        updateApp(appID) { app in
            app.linkedToGroupID = app.linkedToGroupID == nil ? selectedGroupID : nil
            if let groupID = app.linkedToGroupID,
               let group = groups.first(where: { $0.id == groupID }) {
                app.outputName = group.name
            }
        }
    }

    func startMockLevelAnimation() {
        // The window uses these levels as a simple visual meter; they are updated by the timer in the view.
        for index in apps.indices {
            let base = apps[index].muted ? 0.03 : apps[index].volume * 0.68
            apps[index].level = base
        }
    }

    func updateAppLevels() {
        for index in apps.indices {
            let baseline = apps[index].muted ? 0.02 : max(0.1, apps[index].volume * 0.66)
            let wobble = Double.random(in: -0.08...0.12)
            apps[index].level = min(max(baseline + wobble, 0.02), 0.98)
        }
    }

    func syncRunningApps() {
        let existingByKey = Dictionary(apps.map { (appKey(for: $0), $0) }, uniquingKeysWith: { first, _ in first })
        let currentOutput = selectedGroup?.name ?? "System Default"

        let openApps = Self.currentRunningApps()
        apps = openApps.map { running in
            let key = appKey(for: running)
            if var existing = existingByKey[key] {
                existing.bundleID = running.bundleID
                existing.icon = running.icon
                existing.name = running.name
                if existing.outputName.isEmpty {
                    existing.outputName = currentOutput
                }
                return existing
            }

            return RunningApp(
                bundleID: running.bundleID,
                name: running.name,
                icon: running.icon,
                volume: min(max(0.72 * globalVolume, 0.0), 1.0),
                balance: 0.0,
                muted: false,
                linkedToGroupID: nil,
                outputName: currentOutput,
                level: 0.35
            )
        }
    }

    func appCount(linkedTo groupID: UUID) -> Int {
        apps.filter { $0.linkedToGroupID == groupID }.count
    }

    private func updateApp(_ appID: UUID, mutate: (inout RunningApp) -> Void) {
        guard let index = apps.firstIndex(where: { $0.id == appID }) else { return }
        mutate(&apps[index])
    }

    private func observeWorkspaceNotifications() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(
            center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.syncRunningApps()
                }
            }
        )
        workspaceObservers.append(
            center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.syncRunningApps()
                }
            }
        )
    }

    private func appKey(for app: RunningApp) -> String {
        if let bundleID = app.bundleID?.trimmingCharacters(in: .whitespacesAndNewlines), !bundleID.isEmpty {
            return bundleID.lowercased()
        }
        return app.name.lowercased()
    }

    private func applySystemOutputVolume(_ volume: Double) {
        let percent = Int((volume * 100).rounded())
        let script = "set volume output volume \(percent)"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            // Keep the UI responsive even if AppleScript is blocked.
        }
    }

    private func updateSelectedGroup(_ mutate: (inout OutputGroup) -> Void) {
        guard let selectedGroupIndex else { return }
        mutate(&groups[selectedGroupIndex])
    }

    private func updateSelectedGroupDevice(_ deviceID: UUID, mutate: (inout OutputDevice) -> Void) {
        guard let selectedGroupIndex,
              let deviceIndex = groups[selectedGroupIndex].devices.firstIndex(where: { $0.id == deviceID }) else {
            return
        }
        mutate(&groups[selectedGroupIndex].devices[deviceIndex])
    }

    private func uniqueGroupName(base: String) -> String {
        let existing = Set(groups.map(\.name))
        if !existing.contains(base) {
            return base
        }

        var counter = 2
        while true {
            let candidate = "\(base) \(counter)"
            if !existing.contains(candidate) {
                return candidate
            }
            counter += 1
        }
    }

    private func normalizedName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled Group" : trimmed
    }

    private func save() {
        let snapshot = StoreSnapshot(
            groups: groups,
            selectedGroupID: selectedGroupID,
            apps: apps,
            globalVolume: globalVolume,
            selectedSection: selectedSection
        )
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    private static func loadSnapshot(from key: String) -> StoreSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            return nil
        }
        return try? JSONDecoder().decode(StoreSnapshot.self, from: data)
    }

    private static func currentRunningApps() -> [RunningApp] {
        let bundleID = Bundle.main.bundleIdentifier
        return NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular else { return nil }
            guard !app.isHidden else { return nil }
            guard let name = app.localizedName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
            if let bundleID, app.bundleIdentifier == bundleID {
                return nil
            }
            return RunningApp(
                bundleID: app.bundleIdentifier,
                name: name,
                icon: Self.symbolName(for: name),
                volume: 0.72,
                balance: 0.0,
                muted: false,
                linkedToGroupID: nil,
                outputName: "System Default",
                level: 0.35
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func symbolName(for appName: String) -> String {
        switch appName.lowercased() {
        case "safari":
            return "safari.fill"
        case "spotify":
            return "music.note"
        case "chrome", "google chrome":
            return "globe"
        case "zoom":
            return "camera.fill"
        case "mail":
            return "envelope.fill"
        case "music":
            return "music.note.list"
        case "finder":
            return "folder.fill"
        case "messages":
            return "message.fill"
        case "slack":
            return "bubble.left.and.bubble.right.fill"
        case "discord":
            return "gamecontroller.fill"
        case "terminal":
            return "terminal.fill"
        default:
            return "app.fill"
        }
    }

    private static var sampleGroups: [OutputGroup] {
        [
            OutputGroup(
                name: "Whole House",
                icon: "house.fill",
                devices: [
                    OutputDevice(name: "Internal", symbol: "laptopcomputer", volume: 0.60),
                    OutputDevice(name: "USB Speakers", symbol: "speaker.wave.2.fill", volume: 1.00),
                    OutputDevice(name: "Ammo's iMac", symbol: "desktopcomputer", volume: 0.75),
                    OutputDevice(name: "KitchenPod", symbol: "hifispeaker.fill", volume: 0.35),
                    OutputDevice(name: "Living Room", symbol: "homepod", volume: 0.60)
                ],
                isActive: true
            ),
            OutputGroup(
                name: "Upstairs",
                icon: "building.2.fill",
                devices: [
                    OutputDevice(name: "Bedroom", symbol: "bed.double.fill", volume: 0.55),
                    OutputDevice(name: "Office", symbol: "macbook", volume: 0.68),
                    OutputDevice(name: "Bathroom", symbol: "speaker.wave.1.fill", volume: 0.40)
                ]
            ),
            OutputGroup(
                name: "Downstairs",
                icon: "square.grid.2x2.fill",
                devices: [
                    OutputDevice(name: "Kitchen", symbol: "hifispeaker.2.fill", volume: 0.62),
                    OutputDevice(name: "Patio", symbol: "antenna.radiowaves.left.and.right", volume: 0.50),
                    OutputDevice(name: "TV Room", symbol: "tv.fill", volume: 0.73)
                ]
            )
        ]
    }

    private func makeTemplateDevices() -> [OutputDevice] {
        [
            OutputDevice(name: "Internal", symbol: "laptopcomputer", volume: 0.58),
            OutputDevice(name: "Speaker Pair", symbol: "speaker.wave.2.fill", volume: 0.72),
            OutputDevice(name: "Network Room", symbol: "hifispeaker.2.fill", volume: 0.48)
        ]
    }

    private static var sampleApps: [RunningApp] {
        [
            RunningApp(name: "Safari", icon: "safari.fill", volume: 0.82, balance: 0.00, outputName: "Whole House", level: 0.61),
            RunningApp(name: "Spotify", icon: "music.note", volume: 0.76, balance: -0.08, outputName: "Living Room", level: 0.72),
            RunningApp(name: "Chrome", icon: "globe", volume: 0.64, balance: 0.06, outputName: "Upstairs", level: 0.42),
            RunningApp(name: "Zoom", icon: "camera.fill", volume: 0.58, balance: -0.14, outputName: "System Default", level: 0.27),
            RunningApp(name: "Mail", icon: "envelope.fill", volume: 0.49, balance: 0.02, outputName: "KitchenPod", level: 0.18),
            RunningApp(name: "Music", icon: "music.note.list", volume: 0.88, balance: 0.00, outputName: "Whole House", level: 0.77)
        ]
    }
}
