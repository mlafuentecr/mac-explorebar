import AppKit
import CoreAudio
import SwiftUI
import UniformTypeIdentifiers

struct OutputGroupsWindow: View {
    @EnvironmentObject private var store: OutputGroupStore
    @StateObject private var systemAudio = SystemAudioController()
    @State private var showIconPicker = false
    @State private var showOutputPicker = false
    @FocusState private var nameFieldFocused: Bool

    private let iconChoices = [
        "house.fill",
        "building.2.fill",
        "square.grid.2x2.fill",
        "bed.double.fill",
        "sofa.fill",
        "music.note.house.fill",
        "speaker.wave.3.fill",
        "hifispeaker.2.fill",
        "desktopcomputer",
        "macbook",
        "tv.fill",
        "antenna.radiowaves.left.and.right",
        "homepod",
        "gamecontroller.fill",
        "sun.max.fill"
    ]

    var body: some View {
        ZStack {
            shellBackground

            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(red: 0.07, green: 0.10, blue: 0.14).opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.35), radius: 36, x: 0, y: 18)
                .padding(16)

            VStack(spacing: 10) {
                topBar

                HStack(spacing: 0) {
                    sidebar
                    Divider()
                        .overlay(Color.white.opacity(0.08))
                    contentPane
                }
            }
            .padding(18)
        }
        .frame(minWidth: 1160, minHeight: 760)
        .onAppear {
            if store.selectedGroup == nil, let first = store.groups.first {
                store.selectGroup(first.id)
            }
            store.selectSection(.apps)
            store.syncRunningApps()
            store.startMockLevelAnimation()
            systemAudio.refresh()
        }
        .onReceive(Timer.publish(every: 0.85, on: .main, in: .common).autoconnect()) { _ in
            store.updateAppLevels()
        }
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            LogoBadge()

            VStack(alignment: .leading, spacing: 2) {
                Text("SoundForge")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.white)
                Text("Per-app routing, volume, and balance control")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.62))
            }

            Spacer(minLength: 16)

            ControlPill(
                title: "Global Volume",
                valueText: store.globalVolume.asPercentage
            ) {
                GradientSlider(
                    value: Binding(
                        get: { store.globalVolume },
                        set: { store.setGlobalVolume($0) }
                    ),
                    isEnabled: true
                )
                .frame(width: 180, height: 18)
            }

            ControlPill(
                title: "Current Output",
                valueText: systemAudio.defaultOutputDeviceName
            ) {
                Button {
                    showOutputPicker.toggle()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.wave.3.fill")
                            .font(.system(size: 12, weight: .semibold))
                        Text(systemAudio.defaultOutputDeviceName)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showOutputPicker, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Select Output")
                                .font(.system(size: 13, weight: .semibold))
                            Spacer()
                            Button("Refresh") {
                                systemAudio.refresh()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                        }

                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(systemAudio.devices) { device in
                                    Button {
                                        systemAudio.setDefaultOutputDevice(device.id)
                                        showOutputPicker = false
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: device.id == systemAudio.defaultOutputDeviceID ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(device.id == systemAudio.defaultOutputDeviceID ? Color.green : Color.secondary)
                                            Text(device.name)
                                                .foregroundStyle(Color.primary)
                                            Spacer()
                                            if device.id == systemAudio.defaultOutputDeviceID {
                                                Text("Default")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(Color.secondary)
                                            }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(device.id == systemAudio.defaultOutputDeviceID ? Color.green.opacity(0.12) : Color.clear)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .frame(width: 280, height: 260)
                    }
                    .padding(16)
                    .frame(width: 312)
                }
            }

            SearchField(text: Binding(
                get: { store.searchQuery },
                set: { store.updateSearchQuery($0) }
            ))
            .frame(width: 250)
        }
    }

    private var routeOptions: [RouteOption] {
        var options: [RouteOption] = [
            RouteOption(id: "system-default", title: "System Default", systemName: "speaker.wave.3.fill", kind: .systemDefault)
        ]

        var seen = Set<String>()
        seen.insert("system default")

        for device in systemAudio.devices.uniqued(by: { $0.name.lowercased() }) {
            let key = device.name.lowercased()
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            options.append(
                RouteOption(
                    id: "device-\(device.id)",
                    title: device.name,
                    systemName: "hifispeaker.fill",
                    kind: .device(id: device.id, name: device.name)
                )
            )
        }

        for group in store.groups {
            let key = group.name.lowercased()
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            options.append(
                RouteOption(
                    id: "group-\(group.id)",
                    title: group.name,
                    systemName: group.icon,
                    kind: .group(id: group.id, name: group.name)
                )
            )
        }

        return options
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    sidebarSectionCard(
                        title: SidebarSection.system.title,
                        subtitle: systemAudio.defaultOutputDeviceName,
                        symbol: "waveform.path.ecg",
                        isSelected: store.selectedSection == .system
                    ) {
                        store.selectSection(.system)
                    }

                    sidebarSectionCard(
                        title: SidebarSection.apps.title,
                        subtitle: "\(store.filteredApps.count) running apps",
                        symbol: "app.fill",
                        isSelected: store.selectedSection == .apps
                    ) {
                        store.selectSection(.apps)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(SidebarSection.outputGroups.title)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color.white)
                            Spacer()
                            Text("\(store.sidebarGroupsCount)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.72))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.10)))
                        }
                        .padding(.horizontal, 2)

                        VStack(spacing: 8) {
                            ForEach(store.groups) { group in
                                OutputGroupCard(
                                    group: group,
                                    isSelected: group.id == store.selectedGroupID,
                                    appCount: store.appCount(linkedTo: group.id)
                                ) {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.90)) {
                                        store.selectGroup(group.id)
                                    }
                                }
                                .onDrop(
                                    of: [UTType.text],
                                    delegate: GroupDropDelegate(store: store, group: group)
                                )
                            }
                        }
                    }
                }
                .padding(12)
            }

            Divider()
                .overlay(Color.white.opacity(0.08))
                .padding(.horizontal, 12)

            HStack(spacing: 12) {
                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.88)) {
                        store.addGroup()
                    }
                } label: {
                    Label("New Group", systemImage: "plus.circle.fill")
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.white.opacity(0.72))
                .font(.system(size: 13, weight: .medium))

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.88)) {
                        store.deleteSelectedGroup()
                    }
                } label: {
                    Image(systemName: "minus.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.white.opacity(0.72))
                .font(.system(size: 16))
                .disabled(store.groups.count <= 1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(width: 320)
        .background(Color.black.opacity(0.08))
    }

    private var contentPane: some View {
        let selectedGroup = store.selectedGroup

        return Group {
            if store.selectedSection == .system {
                systemPanel
            } else {
                appPanel(selectedGroup: selectedGroup)
            }
        }
    }

    private func appPanel(selectedGroup: OutputGroup?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            headerCard

            HStack {
                Text("Active Apps")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.white)
                Spacer()
                Text("\(store.filteredApps.count) visible")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.55))
            }

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(store.filteredApps) { app in
                        AppRow(
                            app: app,
                            availableGroups: store.groups,
                            routeOptions: routeOptions,
                            onVolumeChanged: { store.setAppVolume(app.id, volume: $0) },
                            onBalanceChanged: { store.setAppBalance(app.id, balance: $0) },
                            onMuteToggle: { store.toggleAppMute(app.id) },
                            onLinkToggle: { store.toggleAppLink(app.id) },
                            onRouteChange: { option in
                                switch option.kind {
                                case .systemDefault:
                                    store.routeApp(app.id, to: option.title, groupID: nil)
                                case let .device(deviceID, name):
                                    _ = deviceID
                                    store.routeApp(app.id, to: name, groupID: nil)
                                case let .group(id, name):
                                    store.routeApp(app.id, to: name, groupID: id)
                                }
                            }
                        )
                        .onDrag {
                            NSItemProvider(object: app.id.uuidString as NSString)
                        }
                    }
                }
                .padding(.vertical, 1)
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 12) {
                Button {
                    if let group = selectedGroup {
                        store.selectGroup(group.id)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Set as Output")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(
                        Capsule(style: .continuous)
                            .fill(buttonGradient)
                    )
                    .shadow(color: Color(red: 0.08, green: 0.56, blue: 0.80).opacity(0.28), radius: 12, x: 0, y: 8)
                }
                .buttonStyle(.plain)

                if let group = selectedGroup {
                    Label(group.isActive ? "Active output destination" : "Ready to route", systemImage: "dot.radiowaves.left.and.right")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.54))
                }

                Spacer()

                Text("Drag apps onto groups to route audio")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.48))
            }
            .padding(.top, 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.08, green: 0.11, blue: 0.16),
                            Color(red: 0.05, green: 0.08, blue: 0.12)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.22), radius: 24, x: 0, y: 10)
        )
    }

    private var systemPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerCard

            HStack {
                Text("macOS Output Devices")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.white)
                Spacer()
                Button {
                    systemAudio.refresh()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.white.opacity(0.62))
            }

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(systemAudio.devices.uniqued(by: { $0.name.lowercased() })) { device in
                        SystemDeviceRow(
                            name: device.name,
                            isSelected: device.id == systemAudio.defaultOutputDeviceID
                        ) {
                            systemAudio.setDefaultOutputDevice(device.id)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 12) {
                if let error = systemAudio.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.62))
                } else {
                    Label("Selecting a device changes the Mac's default audio output.", systemImage: "speaker.wave.2.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.50))
                }

                Spacer()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.08, green: 0.11, blue: 0.16),
                            Color(red: 0.05, green: 0.08, blue: 0.12)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.22), radius: 24, x: 0, y: 10)
        )
    }

    private var headerCard: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Per-App Routing")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.white)

                Text("Control volume, balance, mute, and output per running macOS app.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.58))
            }

            Spacer()

            VStack(alignment: .leading, spacing: 6) {
                Text("System Volume")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.60))
                GradientSlider(
                    value: Binding(
                        get: { store.globalVolume },
                        set: { store.setGlobalVolume($0) }
                    ),
                    isEnabled: true
                )
                .frame(width: 220, height: 18)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Current Output")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.60))
                HStack(spacing: 8) {
                    Image(systemName: store.selectedGroup?.icon ?? "speaker.wave.3.fill")
                        .font(.system(size: 13, weight: .semibold))
                    Text(store.selectedGroup?.name ?? "System Default")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private var shellBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.05, blue: 0.08),
                    Color(red: 0.06, green: 0.08, blue: 0.12)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(Color(red: 0.10, green: 0.62, blue: 0.36).opacity(0.22))
                .frame(width: 560, height: 560)
                .blur(radius: 96)
                .offset(x: -320, y: -240)

            Circle()
                .fill(Color(red: 0.06, green: 0.50, blue: 0.76).opacity(0.18))
                .frame(width: 640, height: 640)
                .blur(radius: 110)
                .offset(x: 360, y: 280)

            RoundedRectangle(cornerRadius: 260, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.10, green: 0.62, blue: 0.36).opacity(0.10),
                            Color(red: 0.06, green: 0.50, blue: 0.76).opacity(0.10)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 920, height: 640)
                .blur(radius: 120)
                .offset(x: 40, y: 20)
        }
    }

    private func sidebarSectionCard(
        title: String,
        subtitle: String,
        symbol: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 20)
                    .foregroundStyle(isSelected ? .white : Color.white.opacity(0.78))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : Color.white)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.86) : Color.white.opacity(0.54))
                }

                Spacer(minLength: 0)

                if isSelected {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.78))
                }
            }
            .padding(10)
            .background(
                Group {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(buttonGradient)
                    } else {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(isSelected ? 0.0 : 0.08), lineWidth: 1)
                )
            )
            .shadow(color: isSelected ? Color.black.opacity(0.18) : .clear, radius: 14, x: 0, y: 6)
        }
        .buttonStyle(.plain)
    }
}

struct RouteOption: Identifiable {
    enum Kind {
        case systemDefault
        case device(id: AudioDeviceID, name: String)
        case group(id: UUID, name: String)
    }

    let id: String
    let title: String
    let systemName: String
    let kind: Kind
}

struct OutputGroupCard: View {
    let group: OutputGroup
    let isSelected: Bool
    let appCount: Int
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: group.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 18)
                    .foregroundStyle(isSelected ? .white : Color.white.opacity(0.72))

                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : Color.white)
                    Text("\(group.devices.count) devices • \(appCount) apps")
                        .font(.system(size: 11))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.84) : Color.white.opacity(0.52))
                }

                Spacer(minLength: 8)

                if isSelected {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .padding(10)
            .background(
                Group {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(buttonGradient)
                    } else {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(isSelected ? 0.0 : 0.08), lineWidth: 1)
                )
            )
            .shadow(color: isHovered ? .black.opacity(0.16) : .clear, radius: 12, x: 0, y: 6)
            .scaleEffect(isHovered ? 1.01 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

struct AppRow: View {
    let app: RunningApp
    let availableGroups: [OutputGroup]
    let routeOptions: [RouteOption]
    let onVolumeChanged: (Double) -> Void
    let onBalanceChanged: (Double) -> Void
    let onMuteToggle: () -> Void
    let onLinkToggle: () -> Void
    let onRouteChange: (RouteOption) -> Void
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .center, spacing: 7) {
                AppIconBubble(symbol: app.icon)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 5) {
                        Text(app.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.white)

                        if let group = linkedGroup {
                            Text(group.name)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.78))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.white.opacity(0.08))
                                )
                        }
                    }

                    HStack(spacing: 6) {
                        Text(app.outputName)
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.54))

                        LevelMeterView(level: app.level)
                    }
                }

                Spacer(minLength: 4)

                Menu {
                    ForEach(routeOptions) { option in
                        Button {
                            onRouteChange(option)
                        } label: {
                            Label(option.title, systemImage: option.systemName)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(app.outputName)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.07))
                    )
                }
                .menuIndicator(.hidden)
                .buttonStyle(.plain)

                CompactIconButton(systemImage: app.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", action: onMuteToggle)
                CompactIconButton(systemImage: app.linkedToGroupID == nil ? "link" : "link.badge.plus", action: onLinkToggle)
            }

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Vol")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.54))
                        Spacer()
                        Text(app.volume.asPercentage)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.54))
                    }
                    GradientSlider(
                        value: Binding(
                            get: { app.volume },
                            set: { onVolumeChanged($0) }
                        ),
                        isEnabled: true
                    )
                    .frame(height: 14)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Bal")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.54))
                        Spacer()
                        Text(balanceLabel)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.54))
                    }
                    BalanceSlider(
                        value: Binding(
                            get: { app.balance },
                            set: { onBalanceChanged($0) }
                        )
                    )
                    .frame(height: 14)
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(isHovered ? 0.08 : 0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(isHovered ? 0.10 : 0.06), lineWidth: 1)
                )
        )
        .shadow(color: .black.opacity(isHovered ? 0.18 : 0.10), radius: isHovered ? 14 : 8, x: 0, y: isHovered ? 8 : 4)
        .scaleEffect(isHovered ? 1.005 : 1.0)
        .onHover { isHovered = $0 }
        .frame(height: 112)
    }

    private var balanceLabel: String {
        if app.balance < -0.05 { return "L" }
        if app.balance > 0.05 { return "R" }
        return "C"
    }

    private var linkedGroup: OutputGroup? {
        guard let groupID = app.linkedToGroupID else { return nil }
        return availableGroups.first(where: { $0.id == groupID })
    }
}

struct AppIconBubble: View {
    let symbol: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.10, green: 0.68, blue: 0.44),
                            Color(red: 0.08, green: 0.53, blue: 0.83)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                )
                .frame(width: 38, height: 38)

            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

struct CompactIconButton: View {
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.82))
                .frame(width: 30, height: 30)
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }
}

struct SystemDeviceRow: View {
    let name: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.56))
                Text(name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white)
                Spacer()
                if isSelected {
                    Text("Default")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.72))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                Group {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(buttonGradient)
                    } else {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(isSelected ? 0.0 : 0.08), lineWidth: 1)
                )
            )
        }
        .buttonStyle(.plain)
    }
}

struct ControlPill<Content: View>: View {
    let title: String
    let valueText: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.58))
                Spacer()
                Text(valueText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.58))
            }
            content
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 260)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }
}

struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.54))

            TextField("Search apps", text: $text)
                .textFieldStyle(.plain)
                .foregroundStyle(Color.white)
                .font(.system(size: 13))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }
}

struct LevelMeterView: View {
    let level: Double

    var body: some View {
        HStack(spacing: 3) {
            meterBar(fraction: 0.45)
            meterBar(fraction: 0.70)
            meterBar(fraction: 1.00)
            meterBar(fraction: 0.62)
        }
        .frame(height: 12)
    }

    private func meterBar(fraction: Double) -> some View {
        Capsule()
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.12, green: 0.76, blue: 0.45),
                        Color(red: 0.08, green: 0.64, blue: 0.92)
                    ],
                    startPoint: .bottom,
                    endPoint: .top
                )
            )
            .frame(width: 3, height: CGFloat(5 + (level * fraction * 10)))
            .opacity(level > 0.05 ? 1.0 : 0.35)
    }
}

struct GradientSlider: View {
    @Binding var value: Double
    var isEnabled: Bool
    @State private var isHovering = false

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            let trackHeight: CGFloat = 6
            let thumb: CGFloat = 18
            let clamped = min(max(value, 0), 1)
            let fillWidth = max(thumb / 2, (width - thumb) * clamped + thumb / 2)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.09))
                    .frame(height: trackHeight)

                Capsule()
                    .fill(buttonGradient)
                    .frame(width: fillWidth, height: trackHeight)

                Circle()
                    .fill(Color.white)
                    .frame(width: thumb, height: thumb)
                    .shadow(color: .black.opacity(isHovering ? 0.24 : 0.16), radius: isHovering ? 6 : 4, x: 0, y: 2)
                    .offset(x: fillWidth - thumb / 2)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                    )
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled else { return }
                        let x = min(max(gesture.location.x, 0), width)
                        value = x / width
                    }
            )
            .opacity(isEnabled ? 1.0 : 0.55)
            .onHover { isHovering = $0 }
        }
    }
}

struct BalanceSlider: View {
    @Binding var value: Double
    @State private var isHovering = false

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            let trackHeight: CGFloat = 6
            let thumb: CGFloat = 18
            let clamped = min(max(value, -1), 1)
            let position = ((clamped + 1) / 2) * (width - thumb)
            let centerX = (width - thumb) / 2
            let gradientWidth = abs(position - centerX) + thumb / 2
            let isLeft = position < centerX

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.09))
                    .frame(height: trackHeight)

                Capsule()
                    .fill(buttonGradient)
                    .frame(width: gradientWidth, height: trackHeight)
                    .offset(x: isLeft ? position + thumb / 2 : centerX + thumb / 2)
                    .opacity(0.92)

                Rectangle()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 1, height: 16)
                    .offset(x: centerX + thumb / 2)

                Circle()
                    .fill(Color.white)
                    .frame(width: thumb, height: thumb)
                    .shadow(color: .black.opacity(isHovering ? 0.24 : 0.16), radius: isHovering ? 6 : 4, x: 0, y: 2)
                    .offset(x: position)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                    )
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let x = min(max(gesture.location.x, 0), width)
                        let normalized = (x / width) * 2 - 1
                        value = min(max(normalized, -1), 1)
                    }
            )
            .onHover { isHovering = $0 }
        }
    }
}

struct LogoBadge: View {
    private var logoImage: Image? {
        let appBundleURL = Bundle.main.bundleURL
            .appendingPathComponent("SoundForge_SoundForge.bundle")
            .appendingPathComponent("icon.png")

        if let nsImage = NSImage(contentsOf: appBundleURL) {
            return Image(nsImage: nsImage)
        }

        guard let url = Bundle.module.url(forResource: "icon", withExtension: "png"),
              let nsImage = NSImage(contentsOf: url) else {
            return nil
        }
        return Image(nsImage: nsImage)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.08),
                            Color.white.opacity(0.03)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(buttonGradient, lineWidth: 4)
                )
                .frame(width: 62, height: 62)
                .shadow(color: .black.opacity(0.24), radius: 8, x: 0, y: 4)

            if let logoImage {
                logoImage
                    .renderingMode(.original)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: 48, height: 48)
                    .padding(2)
                    .background(Color.white.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.10), lineWidth: 1)
                    )
            } else {
                Image(systemName: "music.note.house.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
    }
}

struct GroupDropDelegate: DropDelegate {
    let store: OutputGroupStore
    let group: OutputGroup

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [UTType.text]).first else {
            return false
        }

        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let idString = object as? NSString,
                  let appID = UUID(uuidString: idString as String) else {
                return
            }

            DispatchQueue.main.async {
                store.routeApp(appID, to: group.name, groupID: group.id)
                store.selectGroup(group.id)
            }
        }

        return true
    }
}

struct MenuBarStatusView: View {
    @EnvironmentObject private var store: OutputGroupStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("SoundForge")
                    .font(.headline)
                Text(store.selectedGroup?.name ?? "System Default")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Divider()

            ForEach(store.groups) { group in
                Button {
                    store.activateGroup(group.id)
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    HStack {
                        Image(systemName: group.icon)
                        Text(group.name)
                        Spacer()
                        if group.isActive {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                .buttonStyle(.plain)
            }

            Divider()

            Button("Bring Window Forward") {
                NSApp.activate(ignoringOtherApps: true)
            }
            .buttonStyle(.plain)

            Button("Quit SoundForge") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(width: 240)
    }
}

private extension Double {
    var asPercentage: String {
        "\(Int((self * 100).rounded()))%"
    }
}

private extension Array {
    func uniqued<Key: Hashable>(by key: (Element) -> Key) -> [Element] {
        var seen = Set<Key>()
        return filter { seen.insert(key($0)).inserted }
    }
}

private let buttonGradient = LinearGradient(
    colors: [
        Color(red: 0.10, green: 0.62, blue: 0.36),
        Color(red: 0.06, green: 0.50, blue: 0.76)
    ],
    startPoint: .leading,
    endPoint: .trailing
)
