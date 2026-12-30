import AppKit
import SwiftUI

private enum BluetoothSettingsPane: String {
    case devices = "x-apple.systempreferences:com.apple.BluetoothSettings"
    case privacy = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Bluetooth"

    func open() {
        guard let url = URL(string: rawValue) else { return }
        NSWorkspace.shared.open(url)
    }
}

/// Batteries at or below this level are highlighted.
private let lowBatteryLevel = 20

/// Connected Bluetooth audio devices and their battery levels.
struct BluetoothDevicesView: View {
    @ObservedObject private var bluetoothManager = BluetoothActivityManager.shared

    var body: some View {
        BluetoothDevicesPanel(
            devices: bluetoothManager.connectedDevices,
            availability: bluetoothManager.availability
        )
    }
}

struct BluetoothDevicesPanel: View {
    let devices: [BluetoothActivityManager.Device]
    let availability: BluetoothActivityManager.Availability

    @State private var emptyStateHovering = false
    @State private var permissionRequester = BluetoothPermissionRequester()

    private var detail: String {
        switch availability {
        case .poweredOff: return "Bluetooth is off"
        case .notDetermined, .denied: return "No access"
        case .ready:
            guard !devices.isEmpty else { return "None connected" }
            let connected = "\(devices.count) connected"
            return lowBatteryCount > 0 ? "\(connected) · \(lowBatteryCount) low" : connected
        }
    }

    private var lowBatteryCount: Int {
        devices.filter { ($0.batteryLevel ?? 100) <= lowBatteryLevel }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NotchPanelStyle.spacing) {
            NotchPanelHeader(
                icon: "headphones",
                title: "Bluetooth devices",
                detail: detail,
                detailTint: lowBatteryCount > 0 ? .orange : NotchPanelStyle.secondaryText
            ) {
                Button(action: BluetoothSettingsPane.devices.open) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open Bluetooth settings")
                .accessibilityLabel("Open Bluetooth settings")
            }

            if devices.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.flexible(), spacing: 8),
                            count: devices.count > 2 ? 2 : 1
                        ),
                        spacing: 8
                    ) {
                        ForEach(devices) { device in
                            BluetoothDeviceCard(device: device, narrow: devices.count > 2)
                                .transition(.opacity)
                        }
                    }
                    .padding(1)
                }
                .scrollIndicators(.never)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(
            BoringMotion.animation(.spring(response: 0.32, dampingFraction: 0.82)),
            value: devices.map(\.id)
        )
    }

    // MARK: Empty state

    private var emptyCopy: (icon: String, title: String, message: String) {
        switch availability {
        case .ready:
            return (
                "headphones", "No audio devices",
                "Connect headphones or speakers to see them here."
            )
        case .poweredOff:
            return (
                "antenna.radiowaves.left.and.right.slash", "Bluetooth is off",
                "Turn it on in System Settings to see your devices."
            )
        case .notDetermined:
            return (
                "lock.fill", "Allow Bluetooth access",
                "Click to let Notching it up show your headphones and speakers."
            )
        case .denied:
            return (
                "lock.fill", "Bluetooth access is off",
                "Turn on Notching it up in Privacy & Security settings."
            )
        }
    }

    private var emptyState: some View {
        let copy = emptyCopy
        return Button(action: resolveEmptyState) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.06))
                    Image(systemName: copy.icon)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(copy.title))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(LocalizedStringKey(copy.message))
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: availability == .notDetermined ? "chevron.right" : "arrow.up.forward.app")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(emptyStateHovering ? 0.65 : 0.35))
            }
            .notchEmptyStateChrome(hovering: emptyStateHovering)
        }
        .buttonStyle(.plain)
        .onHover { emptyStateHovering = $0 }
    }

    private func resolveEmptyState() {
        switch availability {
        case .ready, .poweredOff:
            BluetoothSettingsPane.devices.open()
        case .denied:
            BluetoothSettingsPane.privacy.open()
        case .notDetermined:
            Task {
                _ = await permissionRequester.request()
                BluetoothActivityManager.shared.refreshDevices()
            }
        }
    }
}

// MARK: - Device card

private struct BluetoothDeviceCard: View {
    let device: BluetoothActivityManager.Device
    /// Leaves the case level to the tooltip so the name has room.
    let narrow: Bool

    @State private var hovering = false

    private var isLow: Bool {
        (device.batteryLevel ?? 100) <= lowBatteryLevel
    }

    /// Separate readings for devices that report each earbud or the case.
    private var parts: [(label: String, level: Int)] {
        let battery = device.battery
        guard battery.hasParts else { return [] }
        return [("L", battery.left), ("R", battery.right), ("Case", battery.chargingCase)]
            .compactMap { part in part.1.map { (part.0, $0) } }
    }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.10 : 0.06))
                Image(systemName: device.iconName)
                    .font(.system(size: 14, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white.opacity(0.9))
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(device.name)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    trailingLabel
                }

                if let level = device.batteryLevel {
                    NotchMeterBar(
                        value: Double(level) / 100,
                        tint: isLow ? .orange : .white.opacity(0.88)
                    )
                } else {
                    Text("Battery not reported")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .foregroundStyle(NotchPanelStyle.secondaryText)
                }
            }
        }
        .frame(height: 30)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .notchCardChrome(hovering: hovering)
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Open Bluetooth Settings", action: BluetoothSettingsPane.devices.open)
            Button("Copy Device Name") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(device.name, forType: .string)
            }
        }
        .help(summary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    @ViewBuilder
    private var trailingLabel: some View {
        if !parts.isEmpty {
            HStack(spacing: 7) {
                ForEach(narrow && parts.count > 1 ? parts.filter { $0.label != "Case" } : parts, id: \.label) { part in
                    HStack(spacing: 2) {
                        Text(part.label)
                            .foregroundStyle(NotchPanelStyle.secondaryText)
                        Text("\(part.level)%")
                            .foregroundStyle(part.level <= lowBatteryLevel ? .orange : .white.opacity(0.85))
                    }
                }
            }
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .fixedSize()
        } else if let level = device.batteryLevel {
            Text("\(level)%")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isLow ? .orange : .white)
                .contentTransition(.numericText())
                .fixedSize()
        }
    }

    private var summary: String {
        let battery: String
        if !parts.isEmpty {
            battery = parts.map { part in
                let name = part.label == "L" ? "left" : part.label == "R" ? "right" : "case"
                return "\(name) \(part.level)%"
            }.joined(separator: ", ")
        } else if let level = device.batteryLevel {
            battery = "\(level)% battery"
        } else {
            battery = "battery not reported"
        }
        return "\(device.name), \(device.kind.label), \(battery)"
    }
}
