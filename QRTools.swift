import SwiftUI
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

// MARK: - Génération

enum QRGenerator {
    static func image(from string: String) -> UIImage? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(trimmed.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    static func wifiPayload(ssid: String, password: String, security: String, hidden: Bool) -> String {
        func escape(_ value: String) -> String {
            var result = ""
            for character in value {
                if "\\;,:\"".contains(character) {
                    result.append("\\")
                }
                result.append(character)
            }
            return result
        }
        var payload = "WIFI:T:\(security);S:\(escape(ssid));"
        if security != "nopass" {
            payload += "P:\(escape(password));"
        }
        if hidden {
            payload += "H:true;"
        }
        payload += ";"
        return payload
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Scanner caméra

struct QRScannerCameraView: UIViewRepresentable {
    var onCode: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        context.coordinator.setup(in: view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.updatePreviewFrame(uiView.bounds)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        private let onCode: (String) -> Void
        private let session = AVCaptureSession()
        private var previewLayer: AVCaptureVideoPreviewLayer?
        private var didConfigure = false
        private var lastCode: String?
        private var lastCodeDate = Date.distantPast

        init(onCode: @escaping (String) -> Void) {
            self.onCode = onCode
        }

        func setup(in view: UIView) {
            guard !didConfigure else { return }
            didConfigure = true

            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                return
            }
            session.addInput(input)

            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr, .ean13, .ean8, .code128, .code39, .pdf417, .aztec, .dataMatrix]

            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            preview.frame = view.bounds
            view.layer.addSublayer(preview)
            previewLayer = preview

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.session.startRunning()
            }
        }

        func updatePreviewFrame(_ frame: CGRect) {
            previewLayer?.frame = frame
        }

        func stop() {
            if session.isRunning {
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    self?.session.stopRunning()
                }
            }
        }

        func metadataOutput(
            _ output: AVCaptureMetadataOutput,
            didOutput metadataObjects: [AVMetadataObject],
            from connection: AVCaptureConnection
        ) {
            guard let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  let value = object.stringValue else {
                return
            }
            // Évite de renvoyer le même code en boucle pendant qu'il reste devant la caméra.
            if value == lastCode, Date().timeIntervalSince(lastCodeDate) < 2 {
                return
            }
            lastCode = value
            lastCodeDate = Date()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onCode(value)
        }
    }
}

// MARK: - Écran QR

struct QRToolsView: View {
    var onBack: () -> Void

    @State private var mode = "生成"
    @State private var generateMode = "文本 / 网址"
    @State private var text = ""
    @State private var ssid = ""
    @State private var password = ""
    @State private var security = "WPA"
    @State private var hiddenNetwork = false
    @State private var showShare = false

    @State private var cameraAuthorized = false
    @State private var cameraDenied = false
    @State private var scannedCode: String?

    private var payload: String {
        if generateMode == "Wi-Fi" {
            return QRGenerator.wifiPayload(
                ssid: ssid,
                password: password,
                security: security,
                hidden: hiddenNetwork
            )
        }
        return text
    }

    private var qrImage: UIImage? {
        if generateMode == "Wi-Fi", ssid.trimmingCharacters(in: .whitespaces).isEmpty {
            return nil
        }
        return QRGenerator.image(from: payload)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button {
                    onBack()
                } label: {
                    Label("返回", systemImage: "chevron.left")
                }
                .foregroundStyle(.cyan)
                Spacer()
            }

            Text("二维码工具")
                .font(.caption.bold())
                .tracking(2)
                .foregroundStyle(.cyan)

            Picker("模式", selection: $mode) {
                Text("生成").tag("生成")
                Text("扫描").tag("扫描")
            }
            .pickerStyle(.segmented)

            if mode == "生成" {
                generateSection
            } else {
                scanSection
            }
        }
        .sheet(isPresented: $showShare) {
            if let qrImage {
                ShareSheet(items: [qrImage])
            }
        }
    }

    private var generateSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("二维码类型", selection: $generateMode) {
                Text("文本 / 网址").tag("文本 / 网址")
                Text("Wi-Fi").tag("Wi-Fi")
            }
            .pickerStyle(.segmented)

            if generateMode == "Wi-Fi" {
                field("网络名称（SSID）", text: $ssid)
                if security != "nopass" {
                    field("Wi-Fi 密码", text: $password)
                }
                Picker("加密方式", selection: $security) {
                    Text("WPA / WPA2").tag("WPA")
                    Text("WEP").tag("WEP")
                    Text("无").tag("nopass")
                }
                .pickerStyle(.segmented)
                Toggle("隐藏网络", isOn: $hiddenNetwork)
                    .foregroundStyle(.white)
            } else {
                field("文本或网址", text: $text)
            }

            if let qrImage {
                Image(uiImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 260, maxHeight: 260)
                    .padding()
                    .background(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: .infinity)

                Button {
                    showShare = true
                } label: {
                    Label("分享二维码", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.cyan)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            } else {
                Text("填写上方内容即可生成二维码。")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
        }
    }

    private var scanSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if cameraAuthorized {
                QRScannerCameraView { code in
                    scannedCode = code
                }
                .frame(height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                Text("将摄像头对准二维码或条形码。")
                    .font(.caption)
                    .foregroundStyle(.gray)
            } else if cameraDenied {
                Text("⚠️ 相机访问被拒绝。请在 iOS「设置 > 隐私与安全性 > 相机」中允许 Dolphy 使用相机。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else {
                Button {
                    requestCamera()
                } label: {
                    Label("开启相机以扫描", systemImage: "camera.fill")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.cyan)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }

            if let scannedCode {
                VStack(alignment: .leading, spacing: 8) {
                    Text("扫描结果")
                        .font(.caption.bold())
                        .foregroundStyle(.cyan)
                    Text(scannedCode)
                        .font(.caption)
                        .foregroundStyle(.white)
                        .textSelection(.enabled)
                    HStack {
                        Button {
                            UIPasteboard.general.string = scannedCode
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                        }
                        if let url = URL(string: scannedCode),
                           let scheme = url.scheme,
                           ["http", "https"].contains(scheme.lowercased()) {
                            Link(destination: url) {
                                Label("打开链接", systemImage: "safari")
                            }
                        }
                    }
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .onAppear {
            let status = AVCaptureDevice.authorizationStatus(for: .video)
            cameraAuthorized = status == .authorized
            cameraDenied = status == .denied || status == .restricted
        }
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding()
            .background(.white.opacity(0.08))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func requestCamera() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                cameraAuthorized = granted
                cameraDenied = !granted
            }
        }
    }
}
