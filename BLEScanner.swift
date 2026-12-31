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
        if rssi > 0 { return "未知" }
        switch rssi {
        case -55...0: return "极佳"
        case -70 ..< -55: return "良好"
        case -85 ..< -70: return "中等"
        default: return "较弱"
        }
    }
}

// MARK: - Gestionnaire BLE

final class BLEScannerManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var devices: [BLEDevice] = []
    @Published var stateText = "蓝牙：初始化中…"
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
            stateText = "请先开启蓝牙，再扫描 BLE 设备。"
            return
        }
        devices.removeAll()
        peripherals.removeAll()
        isScanning = true
        stateText = "正在扫描 BLE…"
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
        stateText = "扫描已停止，共发现 \(devices.count) 台设备。"
    }

    func connect(to device: BLEDevice) {
        guard let peripheral = peripherals[device.id] else { return }
        stopScan()
        discoveredServices.removeAll()
        connectedPeripheral = peripheral
        peripheral.delegate = self
        stateText = "正在连接 \(device.name)…"
        central.connect(peripheral, options: nil)
    }

    func disconnect() {
        if let peripheral = connectedPeripheral {
            central.cancelPeripheralConnection(peripheral)
        }
        connectedPeripheral = nil
        connectedName = nil
        discoveredServices.removeAll()
        stateText = "已断开连接。"
    }

    // MARK: CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            stateText = "蓝牙已就绪，开始扫描吧。"
        case .poweredOff:
            stateText = "iPhone 上的蓝牙已关闭。"
            isScanning = false
        case .unauthorized:
            stateText = "Dolphy 的蓝牙权限被拒绝。"
            isScanning = false
        case .unsupported:
            stateText = "此设备不支持 Bluetooth LE。"
            isScanning = false
        default:
            stateText = "蓝牙状态未知或正在初始化。"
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
        let name = advertisedName ?? peripheral.name ?? "未命名设备"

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
            stateText = "正在扫描 BLE… 已发现 \(devices.count) 台设备"
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectedName = peripheral.name ?? "BLE 设备"
        stateText = "已连接到 \(connectedName ?? "该设备")，正在查找服务…"
        peripheral.discoverServices(nil)
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        connectedName = nil
        stateText = "连接失败：\(error?.localizedDescription ?? "未知错误")"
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
        stateText = "设备已断开连接。"
    }

    // MARK: CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            stateText = "服务浏览出错：\(error.localizedDescription)"
            return
        }
        guard let services = peripheral.services, !services.isEmpty else {
            discoveredServices = ["未暴露任何 GATT 服务。"]
            return
        }
        for service in services {
            discoveredServices.append("服务 \(service.uuid.uuidString)")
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
            if characteristic.properties.contains(.read) { properties.append("读取") }
            if characteristic.properties.contains(.write) { properties.append("写入") }
            if characteristic.properties.contains(.writeWithoutResponse) { properties.append("无响应写入") }
            if characteristic.properties.contains(.notify) { properties.append("通知") }
            if characteristic.properties.contains(.indicate) { properties.append("指示") }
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
                    Label("返回", systemImage: "chevron.left")
                }
                .foregroundStyle(.cyan)
                Spacer()
            }

            Text("BLE 扫描")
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
                    manager.isScanning ? "停止扫描" : "扫描 BLE 设备",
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
                    Text("已连接：\(connected)")
                        .font(.headline)
                        .foregroundStyle(.white)
                    ForEach(Array(manager.discoveredServices.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption.monospaced())
                            .foregroundStyle(.gray)
                    }
                    Button("断开连接", role: .destructive) {
                        manager.disconnect()
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }

            if manager.devices.isEmpty {
                Text("暂无设备。请靠近蓝牙设备（耳机、手表、传感器…）后开始扫描。")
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
                        Text("服务：\(device.serviceUUIDs.joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }
                    if let manufacturer = device.manufacturerData {
                        Text("厂商：\(manufacturer)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.gray)
                            .lineLimit(2)
                    }
                    if let txPower = device.txPower {
                        Text("发射功率：\(txPower) dBm")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }
                    Button {
                        manager.connect(to: device)
                    } label: {
                        Label("连接并浏览（GATT）", systemImage: "link")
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
