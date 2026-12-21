import SwiftUI
import UIKit
import CoreLocation
import CryptoKit
import AVFoundation

// MARK: - Boussole

final class CompassManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var heading: Double?
    @Published var status = "Boussole arrêtée."
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
    }

    func start() {
        guard CLLocationManager.headingAvailable() else {
            status = "Boussole non disponible sur cet appareil."
            return
        }
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingHeading()
        status = "Boussole active. Éloigne l'iPhone des aimants et du métal."
    }

    func stop() {
        manager.stopUpdatingHeading()
        status = "Boussole arrêtée."
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        DispatchQueue.main.async {
            self.heading = value
        }
    }

    var cardinal: String {
        guard let heading else { return "—" }
        let directions = ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
        let index = Int((heading + 22.5) / 45) % 8
        return directions[index]
    }
}

// MARK: - Générateur de tonalité

final class ToneGenerator: ObservableObject {
    @Published var isPlaying = false
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?

    func play(frequency: Double) {
        stop()
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        engine.connect(player, to: engine.mainMixerNode, format: format)

        let sampleRate = 44_100.0
        let frameCount = AVAudioFrameCount(sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else {
            return
        }
        buffer.frameLength = frameCount
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate
            channel[frame] = Float(sin(2 * Double.pi * frequency * time) * 0.25)
        }

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
            self.engine = engine
            self.player = player
            isPlaying = true
        } catch {
            isPlaying = false
        }
    }

    func stop() {
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
        isPlaying = false
    }
}

// MARK: - Écran appareil et utilitaires

struct DeviceToolsView: View {
    var onBack: () -> Void
    @StateObject private var compass = CompassManager()
    @StateObject private var tone = ToneGenerator()
    @State private var brightness = Double(UIScreen.main.brightness)
    @State private var frequency = 440.0
    @State private var textInput = ""
    @State private var textOutput = ""
    @State private var refreshTick = 0

    private var batteryText: String {
        _ = refreshTick
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        let percent = level >= 0 ? "\(Int(level * 100)) %" : "inconnu"
        let state: String
        switch UIDevice.current.batteryState {
        case .charging: state = "en charge"
        case .full: state = "pleine"
        case .unplugged: state = "sur batterie"
        default: state = "état inconnu"
        }
        return "\(percent) — \(state)"
    }

    private var storageText: String {
        _ = refreshTick
        let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        let total = (attributes?[.systemSize] as? NSNumber)?.int64Value ?? 0
        let free = (attributes?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return "\(formatter.string(fromByteCount: free)) libres sur \(formatter.string(fromByteCount: total))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            backButton(onBack)
            toolTitle("APPAREIL ET UTILITAIRES")

            infoCard("iPhone", "\(UIDevice.current.model) • \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
            infoCard("Écran plein écran", "\(Int(UIScreen.main.bounds.width)) × \(Int(UIScreen.main.bounds.height)) points • échelle ×\(Int(UIScreen.main.scale)) • \(Int(UIScreen.main.nativeBounds.width)) × \(Int(UIScreen.main.nativeBounds.height)) pixels")
            infoCard("Batterie", batteryText)
            infoCard("Stockage", storageText)

            Button {
                refreshTick += 1
            } label: {
                Label("Actualiser les infos", systemImage: "arrow.clockwise")
                    .font(.caption.bold())
            }
            .foregroundStyle(.cyan)

            VStack(alignment: .leading, spacing: 10) {
                Text("LUMINOSITÉ")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                Slider(value: $brightness, in: 0.05...1) { _ in
                    UIScreen.main.brightness = CGFloat(brightness)
                }
                Text("\(Int(brightness * 100)) %")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 10) {
                Text("BOUSSOLE")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                if let heading = compass.heading {
                    Text("\(Int(heading))° \(compass.cardinal)")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)
                }
                Text(compass.status)
                    .font(.caption)
                    .foregroundStyle(.gray)
                Button {
                    if compass.heading == nil {
                        compass.start()
                    } else {
                        compass.stop()
                        compass.heading = nil
                    }
                } label: {
                    Label(compass.heading == nil ? "Démarrer la boussole" : "Arrêter la boussole", systemImage: "safari")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.white.opacity(0.12))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 10) {
                Text("GÉNÉRATEUR DE SON")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                Text("Fréquence : \(Int(frequency)) Hz")
                    .font(.caption)
                    .foregroundStyle(.white)
                Slider(value: $frequency, in: 50...4000, step: 10)
                Button {
                    if tone.isPlaying {
                        tone.stop()
                    } else {
                        tone.play(frequency: frequency)
                    }
                } label: {
                    Label(tone.isPlaying ? "Arrêter le son" : "Jouer la tonalité", systemImage: tone.isPlaying ? "stop.fill" : "waveform")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.cyan)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 10) {
                Text("TEXTE, HASH ET MOTS DE PASSE")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                TextField("Texte à transformer", text: $textInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding()
                    .background(.white.opacity(0.08))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                HStack(spacing: 8) {
                    smallButton("SHA-256") {
                        let digest = SHA256.hash(data: Data(textInput.utf8))
                        textOutput = digest.map { String(format: "%02x", $0) }.joined()
                    }
                    smallButton("Base64 +") {
                        textOutput = Data(textInput.utf8).base64EncodedString()
                    }
                    smallButton("Base64 −") {
                        if let data = Data(base64Encoded: textInput),
                           let decoded = String(data: data, encoding: .utf8) {
                            textOutput = decoded
                        } else {
                            textOutput = "Base64 invalide."
                        }
                    }
                }
                HStack(spacing: 8) {
                    smallButton("UUID") {
                        textOutput = UUID().uuidString
                    }
                    smallButton("Mot de passe") {
                        textOutput = Self.generatePassword()
                    }
                    smallButton("Copier") {
                        UIPasteboard.general.string = textOutput
                    }
                }

                if !textOutput.isEmpty {
                    Text(textOutput)
                        .font(.caption.monospaced())
                        .foregroundStyle(.cyan)
                        .textSelection(.enabled)
                }
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .onDisappear {
            compass.stop()
            tone.stop()
        }
    }

    private func infoCard(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.caption.bold())
                .foregroundStyle(.cyan)
            Text(value)
                .font(.caption)
                .foregroundStyle(.white)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(.white.opacity(0.12))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    static func generatePassword(length: Int = 16) -> String {
        let characters = Array("abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789!@#$%&*")
        return String((0..<length).compactMap { _ in characters.randomElement() })
    }
}

// MARK: - Catalogue des modules Dolphy

struct ModuleInfo: Identifiable {
    var id: String { name }
    var name: String
    var android: String
    var ios: String
    var available: Bool
}

struct ModulesCatalogView: View {
    var onBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            backButton(onBack)
            toolTitle("TOUS LES MODULES DOLPHY")

            Text("Équivalence entre Dolphy Android et cette version iPhone, module par module.")
                .font(.caption)
                .foregroundStyle(.gray)

            ForEach(Self.modules) { module in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Image(systemName: module.available ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(module.available ? .green : .orange)
                        Text(module.name)
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                    Text("Android : \(module.android)")
                        .font(.caption)
                        .foregroundStyle(.gray)
                    Text("iPhone : \(module.ios)")
                        .font(.caption)
                        .foregroundStyle(.white)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    static let modules: [ModuleInfo] = [
        ModuleInfo(name: "Scanner BLE / NRF", android: "scan, RSSI, services, GATT", ios: "disponible dans Dolphy ✅", available: true),
        ModuleInfo(name: "NFC lecture / écriture", android: "lecture, écriture, historique", ios: "NDEF disponible ✅", available: true),
        ModuleInfo(name: "QR codes", android: "génération et scan", ios: "disponible, avec QR Wi-Fi ✅", available: true),
        ModuleInfo(name: "Réseau local", android: "scan LAN, diagnostics, imprimantes", ios: "découverte Bonjour + test de ports ✅", available: true),
        ModuleInfo(name: "Télécommande TV", android: "IR et réseau", ios: "Samsung TV en Wi-Fi ✅", available: true),
        ModuleInfo(name: "Chat à proximité", android: "chat BLE sans internet", ios: "chat Multipeer sans internet ✅", available: true),
        ModuleInfo(name: "Cast / page locale", android: "Chromecast, DLNA, serveur local", ios: "AirPlay + serveur local ✅ (DLNA limité)", available: true),
        ModuleInfo(name: "Catalogue IR", android: "base Flipper-IRDB + émission", ios: "catalogue + import .ir ✅, émission impossible (pas d'IR)", available: false),
        ModuleInfo(name: "Base de cartes", android: "référence NFC/RFID", ios: "disponible ✅", available: true),
        ModuleInfo(name: "Outils appareil", android: "thèmes, widgets, compagnon", ios: "batterie, écran, boussole, son, hash, mots de passe ✅", available: true),
        ModuleInfo(name: "BLE advertising / spam", android: "payloads Apple, Samsung…", ios: "bloqué par iOS, non inclus ❌", available: false),
        ModuleInfo(name: "Clavier / souris HID", android: "Bluetooth HID + scripts", ios: "non exposé aux apps iOS ❌", available: false),
        ModuleInfo(name: "Émulation NFC / clonage", android: "HCE Type 4", ios: "non proposé par iOS ❌", available: false),
        ModuleInfo(name: "RFID 125 kHz", android: "lecture selon matériel", ios: "pas de lecteur 125 kHz sur iPhone ❌", available: false),
        ModuleInfo(name: "Plugins Python / DEX", android: "plugins installables", ios: "code arbitraire non autorisé, modules intégrés Swift ❌", available: false),
        ModuleInfo(name: "Jammers et attaques", android: "IR/BLE/Wi-Fi disruption", ios: "non inclus : nuisance et blocages iOS ❌", available: false)
    ]
}
