import SwiftUI
import AVFoundation
import Vision
import PhotosUI

/// 实时相机扫码 —— 对着老师屏幕上的二维码扫
///
/// 为什么必须实时：
///   雨课堂动态码 10 秒一换。先拍照、再切相册、再识别，
///   人和手速加起来就超时了。必须是"举起来就识别、识别完立刻提交"。
struct QRScannerView: UIViewControllerRepresentable {
    /// 识别到内容就回调一次（内部做了去重）
    var onCode: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    func makeUIViewController(context: Context) -> ScannerVC {
        let vc = ScannerVC()
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: ScannerVC, context: Context) {}

    // MARK: - 采集器

    final class ScannerVC: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate {
        weak var delegate: Coordinator?
        private let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "yt.qr.scan")
        private var lastFired = ""

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera,
                                                       for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else { return }
            session.addInput(input)

            let output = AVCaptureVideoDataOutput()
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.setSampleBufferDelegate(self, queue: queue)
            if session.canAddOutput(output) { session.addOutput(output) }

            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            preview.frame = view.layer.bounds
            view.layer.addSublayer(preview)
            self.previewLayer = preview

            // 对焦框
            let box = UIView()
            box.layer.borderColor = UIColor.white.withAlphaComponent(0.8).cgColor
            box.layer.borderWidth = 2
            box.layer.cornerRadius = 16
            box.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(box)
            NSLayoutConstraint.activate([
                box.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                box.centerYAnchor.constraint(equalTo: view.centerYAnchor),
                box.widthAnchor.constraint(equalToConstant: 240),
                box.heightAnchor.constraint(equalToConstant: 240),
            ])

            let tip = UILabel()
            tip.text = "对准老师屏幕上的二维码"
            tip.textColor = .white
            tip.font = .systemFont(ofSize: 14, weight: .medium)
            tip.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(tip)
            NSLayoutConstraint.activate([
                tip.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                tip.topAnchor.constraint(equalTo: box.bottomAnchor, constant: 16),
            ])
        }

        private var previewLayer: AVCaptureVideoPreviewLayer?

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            previewLayer?.frame = view.layer.bounds
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            if !session.isRunning {
                queue.async { self.session.startRunning() }
            }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            if session.isRunning { queue.async { self.session.stopRunning() } }
        }

        func captureOutput(_ output: AVCaptureOutput,
                           didOutput sampleBuffer: CMSampleBuffer,
                           from connection: AVCaptureConnection) {
            guard let buf = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            let req = VNDetectBarcodesRequest()
            req.symbologies = [.qr]
            let handler = VNImageRequestHandler(cvPixelBuffer: buf, options: [:])
            guard (try? handler.perform([req])) != nil,
                  let results = req.results else { return }
            for r in results {
                guard let s = r.payloadStringValue, !s.isEmpty, s != lastFired else { continue }
                lastFired = s
                DispatchQueue.main.async { self.delegate?.fire(s) }
                break
            }
        }
    }

    final class Coordinator {
        private let onCode: (String) -> Void
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }
        func fire(_ s: String) { onCode(s) }
    }
}

// ============================================================
//  扫码全屏页 —— 相机 + 相册 + 粘贴，三路都能进
// ============================================================

struct QRScanSheet: View {
    var onTicket: (YuketangQR.Ticket) -> Void
    var onCancel: () -> Void

    @State private var picked: PhotosPickerItem?
    @State private var pasted = ""
    @State private var err = ""
    @State private var torch = false

    var body: some View {
        NavigationStack {
            ZStack {
                QRScannerView { code in
                    if let t = YuketangQR.parse(code) {
                        onTicket(t)
                    } else {
                        err = "识别到内容但不是签到码：\(code.prefix(40))"
                    }
                }
                .ignoresSafeArea()

                VStack {
                    Spacer()
                    VStack(spacing: S.s) {
                        if !err.isEmpty {
                            Text(err)
                                .font(.system(size: T.caption))
                                .foregroundColor(A.orange)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, S.l)
                        }
                        HStack(spacing: S.s) {
                            PhotosPicker(selection: $picked, matching: .images) {
                                Label("相册", systemImage: "photo")
                                    .font(.xy(T.label, .medium))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 14)
                                    .frame(height: 40)
                                    .background(.black.opacity(0.5))
                                    .clipShape(Capsule())
                            }
                            Button {
                                torch.toggle()
                                toggleTorch(torch)
                            } label: {
                                Label(torch ? "关灯" : "补光", systemImage: "flashlight.on.fill")
                                    .font(.xy(T.label, .medium))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 14)
                                    .frame(height: 40)
                                    .background(.black.opacity(0.5))
                                    .clipShape(Capsule())
                            }
                        }
                        HStack(spacing: S.s) {
                            TextField("", text: $pasted,
                                      prompt: Text("或粘贴链接").foregroundColor(.gray))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(.white)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .padding(.horizontal, 12)
                                .frame(height: 40)
                                .background(.black.opacity(0.5))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Button("解析") {
                                if let t = YuketangQR.parse(pasted) { onTicket(t) }
                                else { err = "链接里缺 c / t / s" }
                            }
                            .font(.xy(T.label, .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .background(.black.opacity(0.5))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                    .padding(.horizontal, S.page)
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("扫二维码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.black, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { onCancel() }.foregroundColor(.white)
                }
            }
            .onChange(of: picked) { _, item in
                guard let item else { return }
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self),
                          let img = UIImage(data: data) else {
                        err = "读图失败"; return
                    }
                    if let raw = YuketangQR.decode(image: img),
                       let t = YuketangQR.parse(raw) {
                        onTicket(t)
                    } else {
                        err = "这张图里没识别到二维码，尽量正对屏幕重拍"
                    }
                }
            }
            .onAppear { requestCamera() }
        }
    }

    private func requestCamera() {
        AVCaptureDevice.requestAccess(for: .video) { _ in }
    }

    private func toggleTorch(_ on: Bool) {
        guard let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              d.hasTorch else { return }
        try? d.lockForConfiguration()
        d.torchMode = on ? .on : .off
        d.unlockForConfiguration()
    }
}