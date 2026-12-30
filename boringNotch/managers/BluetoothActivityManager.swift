//
//  BluetoothActivityManager.swift
//  boringNotch
//

import Combine
import CoreBluetooth
import Foundation
import IOBluetooth
import SwiftUI

@MainActor
final class BluetoothActivityManager: ObservableObject {
    enum DeviceKind: Equatable {
        case headphones
        case speaker
        case other

        var label: String {
            switch self {
            case .headphones: return "Headphones"
            case .speaker: return "Speaker"
            case .other: return "Audio device"
            }
        }
    }

    /// Battery readings from 1 to 100. Parts the device does not report are nil.
    struct Battery: Equatable {
        var single: Int?
        var left: Int?
        var right: Int?
        var chargingCase: Int?

        /// The level that matters while listening: the emptier earbud.
        var level: Int? {
            single ?? [left, right].compactMap { $0 }.min() ?? chargingCase
        }

        var hasParts: Bool { left != nil || right != nil || chargingCase != nil }
    }

    struct Device: Identifiable, Equatable {
        let id: String
        let name: String
        let kind: DeviceKind
        let battery: Battery

        var batteryLevel: Int? { battery.level }
        var iconName: String { BluetoothActivityManager.iconName(for: name, kind: kind) }
    }

    struct Activity: Equatable {
        let deviceID: String
        let name: String
        let kind: DeviceKind
        let connected: Bool
        var batteryLevel: Int?

        var iconName: String { BluetoothActivityManager.iconName(for: name, kind: kind) }
    }

    enum Availability: Equatable {
        case ready
        case poweredOff
        case notDetermined
        case denied
    }

    static let shared = BluetoothActivityManager()

    @Published private(set) var activity: Activity?
    @Published private(set) var connectedDevices: [Device] = []
    @Published private(set) var availability: Availability = .ready

    private var pollTask: Task<Void, Never>?
    private var dismissTask: Task<Void, Never>?
    private var hasInitialSnapshot = false

    private init() {
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.refreshDevices()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    deinit {
        pollTask?.cancel()
        dismissTask?.cancel()
    }

    func refreshDevices() {
        let current = Self.currentAvailability()
        if availability != current { availability = current }

        switch current {
        case .ready:
            update(with: Self.connectedAudioDevices())
        case .poweredOff:
            update(with: [])
        case .notDetermined, .denied:
            // Without access nothing is known, so do not announce disconnections.
            if !connectedDevices.isEmpty { connectedDevices = [] }
            hasInitialSnapshot = false
        }
    }

    // MARK: - Reading devices

    /// Checked before touching IOBluetooth so polling never triggers the
    /// privacy prompt on its own.
    private static func currentAvailability() -> Availability {
        switch CBManager.authorization {
        case .notDetermined: return .notDetermined
        case .denied, .restricted: return .denied
        default: break
        }
        if let controller = IOBluetoothHostController.default(),
           controller.powerState == kBluetoothHCIPowerStateOFF {
            return .poweredOff
        }
        return .ready
    }

    private static func connectedAudioDevices() -> [Device] {
        let paired = (IOBluetoothDevice.pairedDevices() ?? []).compactMap { $0 as? IOBluetoothDevice }
        var seen = Set<String>()

        return paired.compactMap { device -> Device? in
            guard device.isConnected(),
                  let id = device.addressString?.lowercased(),
                  let kind = kind(
                      majorClass: Int(device.deviceClassMajor),
                      minorClass: Int(device.deviceClassMinor),
                      name: device.name ?? ""
                  ),
                  seen.insert(id).inserted
            else { return nil }

            let name = device.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return Device(
                id: id,
                name: name.isEmpty ? kind.label : name,
                kind: kind,
                battery: battery(of: device)
            )
        }
        .sorted {
            let order = $0.name.localizedCaseInsensitiveCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    /// Classifies a device by its Bluetooth class of device, which does not
    /// depend on what the user named it. Returns nil for non-audio devices.
    static func kind(majorClass: Int, minorClass: Int, name: String) -> DeviceKind? {
        if majorClass == 4 {
            switch minorClass {
            case 1, 2, 6: return .headphones  // headset, hands-free, headphones
            case 5, 7, 8, 10: return .speaker  // loudspeaker, portable, car, hi-fi
            case 4, 11...18: return nil  // microphone, video, and gaming
            default: return nameKind(name) ?? .other
            }
        }
        // Some low-energy devices report no class at all, so fall back to the name.
        return majorClass == 0 ? nameKind(name) : nil
    }

    private static func nameKind(_ name: String) -> DeviceKind? {
        let name = name.lowercased()
        if ["speaker", "soundbar", "homepod"].contains(where: name.contains) { return .speaker }
        if ["headphone", "headset", "earbud", "airpods", "buds"].contains(where: name.contains) {
            return .headphones
        }
        return nil
    }

    /// macOS has no public API for headset batteries. IOBluetooth exposes them
    /// through these getters, which also work inside the app sandbox, where
    /// `system_profiler` returns no devices at all.
    private static func battery(of device: IOBluetoothDevice) -> Battery {
        func read(_ key: String) -> Int? {
            guard device.responds(to: NSSelectorFromString(key)),
                  let value = (device.value(forKey: key) as? NSNumber)?.intValue
            else { return nil }
            return normalizedLevel(value)
        }
        return Battery(
            single: read("batteryPercentSingle") ?? read("batteryPercentCombined"),
            left: read("batteryPercentLeft"),
            right: read("batteryPercentRight"),
            chargingCase: read("batteryPercentCase")
        )
    }

    /// IOBluetooth uses 0 for "not reported".
    static func normalizedLevel(_ value: Int) -> Int? {
        (1...100).contains(value) ? value : nil
    }

    nonisolated static func iconName(for name: String, kind: DeviceKind) -> String {
        let name = name.lowercased()
        switch kind {
        case .headphones:
            if name.contains("airpods max") { return "airpodsmax" }
            if name.contains("airpods pro") { return "airpodspro" }
            if name.contains("airpods") { return "airpods" }
            if name.contains("buds") { return "earbuds" }
            return "headphones"
        case .speaker:
            return "hifispeaker.fill"
        case .other:
            return "wave.3.right"
        }
    }

    // MARK: - Changes

    private func update(with devices: [Device]) {
        let previous = connectedDevices
        if previous != devices { connectedDevices = devices }

        guard hasInitialSnapshot else {
            hasInitialSnapshot = true
            return
        }

        let previousIDs = Set(previous.map(\.id))
        let currentIDs = Set(devices.map(\.id))
        if let connected = devices.first(where: { !previousIDs.contains($0.id) }) {
            showActivity(for: connected, connected: true)
        } else if let disconnected = previous.first(where: { !currentIDs.contains($0.id) }) {
            showActivity(for: disconnected, connected: false)
        } else if let current = activity, current.connected,
                  let device = devices.first(where: { $0.id == current.deviceID }),
                  device.batteryLevel != current.batteryLevel {
            // The battery level often arrives a moment after the connection.
            activity?.batteryLevel = device.batteryLevel
        }
    }

    private func showActivity(for device: Device, connected: Bool) {
        dismissTask?.cancel()
        activity = Activity(
            deviceID: device.id,
            name: device.name,
            kind: device.kind,
            connected: connected,
            batteryLevel: connected ? device.batteryLevel : nil
        )
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(
                BoringMotion.animation(.spring(response: 0.34, dampingFraction: 0.86, blendDuration: 0))
            ) {
                self?.activity = nil
            }
        }
    }
}
