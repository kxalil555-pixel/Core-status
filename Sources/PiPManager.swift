import SwiftUI
import AVKit
import AVFoundation
import Combine

/// AVSampleBufferDisplayLayer ni ko'taradigan oddiy UIView.
final class PiPHostView: UIView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var displayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
}

struct PiPLayerView: UIViewRepresentable {
    let host: PiPHostView
    func makeUIView(context: Context) -> PiPHostView { host }
    func updateUIView(_ uiView: PiPHostView, context: Context) {}
}

/// Kartani har soniya rasmga olib, Picture-in-Picture oynasiga uzatadi.
/// Shu oyna boshqa ilovalar ustida turadi. Hammasi alohida navbatda ishlaydi,
/// shuning uchun ilova fonda bo'lsa ham yangilanadi.
final class PiPManager: NSObject, ObservableObject,
                        AVPictureInPictureControllerDelegate,
                        AVPictureInPictureSampleBufferPlaybackDelegate {

    @Published private(set) var isActive = false
    @Published private(set) var isPossible = false
    @Published private(set) var lastError: String?

    let hostView = PiPHostView()

    private var pip: AVPictureInPictureController?
    private var possibleObserver: AnyCancellable?
    private var frameSource: DispatchSourceTimer?
    private let frameQueue = DispatchQueue(label: "ahet.pip.frames", qos: .userInitiated)
    private var silentPlayer: AVAudioPlayer?
    private weak var monitor: CPUMonitor?
    private var layerRef: AVSampleBufferDisplayLayer?
    private var prepared = false
    private var pipRunning = false

    // MARK: Tayyorlash

    func setup(monitor: CPUMonitor) {
        guard !prepared else { return }
        prepared = true
        self.monitor = monitor

        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            lastError = "Bu qurilmada PiP qo'llab-quvvatlanmaydi"
            return
        }

        configureAudioSession()

        let layer = hostView.displayLayer
        layer.videoGravity = .resizeAspect
        layerRef = layer

        var timebase: CMTimebase?
        CMTimebaseCreateWithSourceClock(allocator: kCFAllocatorDefault,
                                        sourceClock: CMClockGetHostTimeClock(),
                                        timebaseOut: &timebase)
        if let tb = timebase {
            CMTimebaseSetTime(tb, time: CMClockGetTime(CMClockGetHostTimeClock()))
            CMTimebaseSetRate(tb, rate: 1.0)
            layer.controlTimebase = tb
        }

        let source = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: layer,
            playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.requiresLinearPlayback = true
        pip = controller

        possibleObserver = controller.publisher(for: \.isPictureInPicturePossible)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in self?.isPossible = value }

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw),
                  type == .ended else { return }
            self?.ensureAudio()
        }

        // Kadrlar alohida navbatda, asosiy oqimga bog'liq emas
        let s = DispatchSource.makeTimerSource(queue: frameQueue)
        s.schedule(deadline: .now(), repeating: 1.0)
        s.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.pushFrame()
            if self.pipRunning {
                DispatchQueue.main.async { self.ensureAudio() }
            }
        }
        frameSource = s
        s.resume()
    }

    private func configureAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            lastError = "Audio sessiya: \(error.localizedDescription)"
        }
    }

    // MARK: Boshqarish

    func toggle() {
        guard let pip = pip else { return }
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
        } else {
            pipRunning = true
            ensureAudio()
            frameQueue.async { [weak self] in self?.pushFrame() }
            pip.startPictureInPicture()
        }
    }

    /// Ilova fonda tirik turishi uchun jim ovoz doim ijro etilib turadi.
    private func ensureAudio() {
        try? AVAudioSession.sharedInstance().setActive(true)
        if silentPlayer?.isPlaying == true { return }
        do {
            let player = try AVAudioPlayer(data: PiPManager.silentWav())
            player.numberOfLoops = -1
            player.volume = 1.0
            player.prepareToPlay()
            player.play()
            silentPlayer = player
        } catch {
            lastError = "Ovoz: \(error.localizedDescription)"
        }
    }

    // MARK: Kadr tayyorlash (har qanday oqimda ishlaydi)

    private func pushFrame() {
        guard let layer = layerRef else { return }
        let snap = monitor?.snapshot ?? (cores: [], average: 0)
        let values = snap.cores.isEmpty ? Array(repeating: 0.0, count: 6) : snap.cores

        let image = CardRenderer.image(cores: values, average: snap.average)
        guard let cg = image.cgImage,
              let buffer = makePixelBuffer(cg),
              let sample = makeSampleBuffer(buffer) else { return }

        if layer.status == .failed { layer.flush() }
        layer.enqueue(sample)
    }

    private func makePixelBuffer(_ cg: CGImage) -> CVPixelBuffer? {
        let w = cg.width & ~1
        let h = cg.height & ~1
        var pb: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()
        ]
        guard CVPixelBufferCreate(kCFAllocatorDefault, w, h, kCVPixelFormatType_32BGRA,
                                  attrs as CFDictionary, &pb) == kCVReturnSuccess,
              let buffer = pb else { return nil }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        return buffer
    }

    private func makeSampleBuffer(_ pixelBuffer: CVPixelBuffer) -> CMSampleBuffer? {
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault,
                                                     imageBuffer: pixelBuffer,
                                                     formatDescriptionOut: &format)
        guard let format = format else { return nil }

        var timing = CMSampleTimingInfo(duration: .invalid,
                                        presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
                                        decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault,
                                                 imageBuffer: pixelBuffer,
                                                 formatDescription: format,
                                                 sampleTiming: &timing,
                                                 sampleBufferOut: &sample)
        guard let sb = sample else { return nil }

        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict,
                                 Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sb
    }

    /// 1 soniyalik deyarli jim WAV (amplituda ±1): iOS uni "ijro bo'layapti" deb hisoblaydi.
    private static func silentWav() -> Data {
        let sampleRate = 8000
        let count = sampleRate
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        d.append("RIFF".data(using: .ascii)!)
        u32(UInt32(36 + count * 2))
        d.append("WAVE".data(using: .ascii)!)
        d.append("fmt ".data(using: .ascii)!)
        u32(16); u16(1); u16(1)
        u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
        d.append("data".data(using: .ascii)!)
        u32(UInt32(count * 2))
        var samples = [Int16](repeating: 0, count: count)
        for i in 0..<count { samples[i] = (i % 2 == 0) ? 1 : -1 }
        samples.withUnsafeBufferPointer { d.append(Data(buffer: $0)) }
        return d
    }

    // MARK: AVPictureInPictureSampleBufferPlaybackDelegate

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {}

    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: .positiveInfinity)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        false
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }

    // MARK: AVPictureInPictureControllerDelegate

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async { self.isActive = true; self.lastError = nil }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        pipRunning = false
        DispatchQueue.main.async {
            self.isActive = false
            self.silentPlayer?.stop()
            self.silentPlayer = nil
        }
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        pipRunning = false
        DispatchQueue.main.async { self.lastError = "PiP ochilmadi: \(error.localizedDescription)" }
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        completionHandler(true)
    }
}
