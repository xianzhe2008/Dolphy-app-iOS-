import SwiftUI
import CoreBluetooth

// MARK: - Modèle

struct BLEDevice: Identifiable {
    let id: UUID
    var name: String
    var rssi: Int
    var serviceUUIDs: [String]
    var manufacturerData: String?
    var txPower: Int?
    var lastSeen: Date

    var signalLabel: String {
        if rssi > 0 { return "Inconnu" }
        switch rssi {
        case -55...0: return "Excellent"
        case -70 ..< -55: return "Bon"
        case -85 ..< -70: return "Moyen"
        default: return "Faible"
        }
    }
}

// MARK: - Gestionnaire BLE

final class BLEScannerManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var devices: [BLEDevice] = []
    @Published var stateText = "Bluetooth : initialisation…"
    @Published var isScanning = false
    @Published var connectedName: String?
    @Published var discoveredServices: [String] = []

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connectedPeripheral: CBPeripheral?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func startScan() {
        guard central.state == .poweredOn else {
            stateText = "Active le Bluetooth pour scanner les appareils BLE."
            return
        }
        devices.removeAll()
        peripherals.removeAll()
        isScanning = true
        stateText = "Scan BLE en cours…"
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
        stateText = "Scan arrêté — \(devices.count) appareil(s) trouvé(s)."
    }

    func connect(to device: BLEDevice) {
        guard let peripheral = peripherals[device.id] else { return }
        stopScan()
        discoveredServices.removeAll()
        connectedPeripheral = peripheral
        peripheral.delegate = self
        stateText = "Connexion à \(device.name)…"
        central.connect(peripheral, options: nil)
    }

    func disconnect() {
        if let peripheral = connectedPeripheral {
            central.cancelPeripheralConnection(peripheral)
        }
        connectedPeripheral = nil
        connectedName = nil
        discoveredServices.removeAll()
        stateText = "Déconnecté."
    }

    // MARK: CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            stateText = "Bluetooth prêt. Lance un scan."
        case .poweredOff:
            stateText = "Bluetooth désactivé sur l'iPhone."
            isScanning = false
        case .unauthorized:
            stateText = "Autorisation Bluetooth refusée pour Dolphy."
            isScanning = false
        case .unsupported:
            stateText = "Bluetooth LE non supporté sur cet appareil."
            isScanning = false
        default:
            stateText = "Bluetooth : état inconnu ou en cours d'initialisation."
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        peripherals[peripheral.identifier] = peripheral

        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = advertisedName ?? peripheral.name ?? "Appareil sans nom"

        let services = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?
            .map { $0.uuidString } ?? []

        var manufacturer: String?
        if let data = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data {
            manufacturer = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        }

        let txPower = (advertisementData[CBAdvertisementDataTxPowerLevelKey] as? NSNumber)?.intValue

        let device = BLEDevice(
            id: peripheral.identifier,
            name: name,
            rssi: RSSI.intValue,
            serviceUUIDs: services,
            manufacturerData: manufacturer,
            txPower: txPower,
            lastSeen: Date()
        )

        if let index = devices.firstIndex(where: { $0.id == device.id }) {
            devices[index] = device
        } else {
            devices.append(device)
        }
        devices.sort { $0.rssi > $1.rssi }
        if isScanning {
            stateText = "Scan BLE en cours… \(devices.count) appareil(s)"
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectedName = peripheral.name ?? "Appareil BLE"
        stateText = "Connecté à \(connectedName ?? "l'appareil"). Recherche des services…"
        peripheral.discoverServices(nil)
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        connectedName = nil
        stateText = "Échec de connexion : \(error?.localizedDescription ?? "erreur inconnue")"
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        if connectedPeripheral?.identifier == peripheral.identifier {
            connectedPeripheral = nil
            connectedName = nil
        }
        stateText = "Appareil déconnecté."
    }

    // MARK: CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            stateText = "Erreur services : \(error.localizedDescription)"
            return
        }
        guard let services = peripheral.services, !services.isEmpty else {
            discoveredServices = ["Aucun service GATT exposé."]
            return
        }
        for service in services {
            discoveredServices.append("Service \(service.uuid.uuidString)")
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        guard error == nil, let characteristics = service.characteristics else { return }
        for characteristic in characteristics {
            var properties: [String] = []
            if characteristic.properties.contains(.read) { properties.append("lecture") }
            if characteristic.properties.contains(.write) { properties.append("écriture") }
            if characteristic.properties.contains(.writeWithoutResponse) { properties.append("écriture sans réponse") }
            if characteristic.properties.contains(.notify) { properties.append("notifications") }
            if characteristic.properties.contains(.indicate) { properties.append("indications") }
            let detail = properties.isEmpty ? "" : " (\(properties.joined(separator: ", ")))"
            discoveredServices.append("  ↳ \(characteristic.uuid.uuidString)\(detail)")
        }
    }
}

// MARK: - Écran scanner BLE

struct BLEScannerView: View {
    var onBack: () -> Void
    @StateObject private var manager = BLEScannerManager()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button {
                    manager.stopScan()
                    onBack()
                } label: {
                    Label("Retour", systemImage: "chevron.left")
                }
                .foregroundStyle(.cyan)
                Spacer()
            }

            Text("SCANNER BLE")
                .font(.caption.bold())
                .tracking(2)
                .foregroundStyle(.cyan)

            Text(manager.stateText)
                .font(.caption)
                .foregroundStyle(.gray)

            Button {
                if manager.isScanning {
                    manager.stopScan()
                } else {
                    manager.startScan()
                }
            } label: {
                Label(
                    manager.isScanning ? "Arrêter le scan" : "Scanner les appareils BLE",
                    systemImage: manager.isScanning ? "stop.fill" : "antenna.radiowaves.left.and.right"
                )
                .frame(maxWidth: .infinity)
                .padding()
                .background(.cyan)
                .foregroundStyle(.black)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if let connected = manager.connectedName {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Connecté : \(connected)")
                        .font(.headline)
                        .foregroundStyle(.white)
                    ForEach(Array(manager.discoveredServices.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption.monospaced())
                            .foregroundStyle(.gray)
                    }
                    Button("Déconnecter", role: .destructive) {
                        manager.disconnect()
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }

            if manager.devices.isEmpty {
                Text("Aucun appareil pour le moment. Lance un scan à proximité d'un objet Bluetooth (écouteurs, montre, capteur…).")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }

            ForEach(manager.devices) { device in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(device.name)
                            .font(.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(device.rssi) dBm • \(device.signalLabel)")
                            .font(.caption.bold())
                            .foregroundStyle(.cyan)
                    }
                    Text(device.id.uuidString)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.gray)
                    if !device.serviceUUIDs.isEmpty {
                        Text("Services : \(device.serviceUUIDs.joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }
                    if let manufacturer = device.manufacturerData {
                        Text("Fabricant : \(manufacturer)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.gray)
                            .lineLimit(2)
                    }
                    if let txPower = device.txPower {
                        Text("Puissance TX : \(txPower) dBm")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }
                    Button {
                        manager.connect(to: device)
                    } label: {
                        Label("Connecter et explorer (GATT)", systemImage: "link")
                            .font(.caption.bold())
                    }
                    .foregroundStyle(.cyan)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .onDisappear {
            manager.stopScan()
        }
    }
}
