import SwiftUI
import Network
import Foundation

// MARK: - Modèles

struct LANService: Identifiable, Hashable {
    var id: String { "\(type)|\(name)|\(domain)" }
    var name: String
    var type: String
    var domain: String

    var friendlyType: String {
        switch type {
        case "_airplay._tcp": return "AirPlay"
        case "_raop._tcp": return "AirPlay audio"
        case "_googlecast._tcp": return "Google Cast / Chromecast"
        case "_ipp._tcp", "_ipps._tcp", "_printer._tcp": return "Imprimante"
        case "_http._tcp": return "Site / appareil web local"
        case "_https._tcp": return "Site / appareil web local (HTTPS)"
        case "_smb._tcp": return "Partage de fichiers SMB"
        case "_ssh._tcp", "_sftp-ssh._tcp": return "SSH / SFTP"
        case "_ftp._tcp": return "FTP"
        case "_spotify-connect._tcp": return "Spotify Connect"
        case "_homekit._tcp", "_hap._tcp": return "HomeKit"
        case "_companion-link._tcp": return "Appareil Apple"
        case "_airdrop._tcp": return "AirDrop"
        case "_daap._tcp", "_dacp._tcp": return "Partage multimédia Apple"
        case "_dolphy-chat._tcp", "_dolphy-chat._udp": return "Dolphy Chat"
        default: return type
        }
    }
}

struct PortResult: Identifiable {
    var id: Int { port }
    var port: Int
    var service: String
    var isOpen: Bool
}

// MARK: - Gestionnaire LAN

final class LANManager: ObservableObject {
    @Published var services: [LANService] = []
    @Published var status = "Prêt à découvrir les appareils de ton réseau local."
    @Published var isBrowsing = false
    @Published var portResults: [PortResult] = []
    @Published var isPortScanning = false
    @Published var portStatus = ""

    private var browsers: [NWBrowser] = []

    static let serviceTypes = [
        "_http._tcp", "_https._tcp", "_airplay._tcp", "_raop._tcp",
        "_googlecast._tcp", "_ipp._tcp", "_ipps._tcp", "_printer._tcp",
        "_smb._tcp", "_ssh._tcp", "_sftp-ssh._tcp", "_ftp._tcp",
        "_spotify-connect._tcp", "_homekit._tcp", "_hap._tcp",
        "_companion-link._tcp", "_airdrop._tcp", "_daap._tcp", "_dacp._tcp",
        "_dolphy-chat._tcp"
    ]

    static let commonPorts: [(Int, String)] = [
        (21, "FTP"), (22, "SSH"), (23, "Telnet"), (25, "SMTP"), (53, "DNS"),
        (80, "HTTP"), (110, "POP3"), (139, "NetBIOS"), (143, "IMAP"),
        (443, "HTTPS"), (445, "SMB"), (554, "RTSP caméra"), (631, "Imprimante IPP"),
        (8001, "Samsung TV"), (8002, "Samsung TV sécurisé"), (8080, "HTTP alternatif"),
        (8443, "HTTPS alternatif"), (9000, "Service web"), (32400, "Plex"),
        (62078, "iPhone / iPad (lockdown)")
    ]

    var localIP: String? {
        var address: String?
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else { return nil }
        defer { freeifaddrs(interfaces) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let interface = current.pointee
            if interface.ifa_addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(
                        interface.ifa_addr,
                        socklen_t(interface.ifa_addr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    )
                    address = String(cString: hostname)
                }
            }
            pointer = interface.ifa_next
        }
        return address
    }

    func startBrowsing() {
        stopBrowsing()
        services.removeAll()
        isBrowsing = true
        status = "Recherche des appareils et services du réseau local…"

        for type in Self.serviceTypes {
            let descriptor = NWBrowser.Descriptor.bonjour(type: type, domain: nil)
            let browser = NWBrowser(for: descriptor, using: .tcp)
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    for result in results {
                        if case let .service(name, serviceType, domain, _) = result.endpoint {
                            let service = LANService(name: name, type: serviceType, domain: domain)
                            if !self.services.contains(service) {
                                self.services.append(service)
                                self.services.sort {
                                    ($0.friendlyType, $0.name) < ($1.friendlyType, $1.name)
                                }
                            }
                        }
                    }
                    self.status = "\(self.services.count) service(s) découvert(s) sur le réseau local."
                }
            }
            browser.stateUpdateHandler = { [weak self] state in
                if case .failed(let error) = state {
                    DispatchQueue.main.async {
                        self?.status = "Découverte réseau limitée : \(error.localizedDescription)"
                    }
                }
            }
            browser.start(queue: .main)
            browsers.append(browser)
        }
    }

    func stopBrowsing() {
        browsers.forEach { $0.cancel() }
        browsers.removeAll()
        isBrowsing = false
    }

    func scanPorts(host: String) {
        let target = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else {
            portStatus = "Entre l'adresse IP ou le nom d'un appareil de ton réseau."
            return
        }
        guard !isPortScanning else { return }

        isPortScanning = true
        portResults.removeAll()
        portStatus = "Test des ports courants sur \(target)…"

        Task {
            for (port, service) in Self.commonPorts {
                let open = await Self.checkPort(host: target, port: port)
                await MainActor.run {
                    self.portResults.append(PortResult(port: port, service: service, isOpen: open))
                }
            }
            await MainActor.run {
                self.isPortScanning = false
                let openCount = self.portResults.filter { $0.isOpen }.count
                self.portStatus = "Terminé : \(openCount) port(s) ouvert(s) sur \(target)."
            }
        }
    }

    private static func checkPort(host: String, port: Int) async -> Bool {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else { return false }
        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)

        return await withCheckedContinuation { continuation in
            var finished = false
            let finish: (Bool) -> Void = { result in
                guard !finished else { return }
                finished = true
                connection.cancel()
                continuation.resume(returning: result)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    finish(true)
                case .failed, .cancelled:
                    finish(false)
                default:
                    break
                }
            }
            connection.start(queue: .global(qos: .userInitiated))
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.2) {
                finish(false)
            }
        }
    }
}

// MARK: - Écran LAN

struct LANToolsView: View {
    var onBack: () -> Void
    @StateObject private var manager = LANManager()
    @State private var host = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            backButton(onBack)
            toolTitle("RÉSEAU LOCAL (LAN)")

            if let ip = manager.localIP {
                Text("Adresse IP de cet iPhone : \(ip)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.cyan)
            } else {
                Text("Adresse IP locale introuvable — vérifie que le Wi-Fi est connecté.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Text(manager.status)
                .font(.caption)
                .foregroundStyle(.gray)

            Button {
                if manager.isBrowsing {
                    manager.stopBrowsing()
                } else {
                    manager.startBrowsing()
                }
            } label: {
                Label(
                    manager.isBrowsing ? "Arrêter la découverte" : "Découvrir les appareils du réseau",
                    systemImage: manager.isBrowsing ? "stop.fill" : "wifi.router"
                )
                .frame(maxWidth: .infinity)
                .padding()
                .background(.cyan)
                .foregroundStyle(.black)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            ForEach(manager.services) { service in
                VStack(alignment: .leading, spacing: 4) {
                    Text(service.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(service.friendlyType)
                        .font(.caption.bold())
                        .foregroundStyle(.cyan)
                    Text("\(service.type) • \(service.domain)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.gray)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("TEST DE PORTS (TON APPAREIL)")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                Text("Vérifie les services ouverts sur un appareil de ton propre réseau, par exemple ta TV ou ton imprimante.")
                    .font(.caption)
                    .foregroundStyle(.gray)
                TextField("Exemple : 192.168.1.25", text: $host)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding()
                    .background(.white.opacity(0.08))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Button {
                    manager.scanPorts(host: host)
                } label: {
                    Label(
                        manager.isPortScanning ? "Test en cours…" : "Tester les ports courants",
                        systemImage: "network"
                    )
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.white.opacity(0.12))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(manager.isPortScanning)

                if !manager.portStatus.isEmpty {
                    Text(manager.portStatus)
                        .font(.caption)
                        .foregroundStyle(.gray)
                }
                ForEach(manager.portResults.filter { $0.isOpen }) { result in
                    HStack {
                        Circle().fill(.green).frame(width: 8, height: 8)
                        Text("Port \(result.port) — \(result.service)")
                            .font(.caption)
                            .foregroundStyle(.white)
                        Spacer()
                        Text("ouvert")
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                    }
                }
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .onDisappear {
            manager.stopBrowsing()
        }
    }
}

// MARK: - Helpers partagés

func backButton(_ onBack: @escaping () -> Void) -> some View {
    HStack {
        Button {
            onBack()
        } label: {
            Label("Retour", systemImage: "chevron.left")
        }
        .foregroundStyle(.cyan)
        Spacer()
    }
}

func toolTitle(_ title: String) -> some View {
    Text(title)
        .font(.caption.bold())
        .tracking(2)
        .foregroundStyle(.cyan)
}
