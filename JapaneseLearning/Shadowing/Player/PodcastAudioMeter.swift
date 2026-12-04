import Accelerate
import AVFoundation
import MediaToolbox
import Synchronization

nonisolated final class PodcastAudioMeter: Sendable {
    static let barCount = 5
    private let levelBits = Atomic<UInt64>(0)
    // Only the tap callbacks access the FFT state after initialization.
    private let spectrum = PodcastSpectrum()

    var levels: [Double] {
        let snapshot = levelBits.load(ordering: .relaxed)
        return (0..<PodcastAudioMeter.barCount).map { index in
            let encoded = Double((snapshot >> (index * 8)) & 0xff) / 255
            return encoded * encoded
        }
    }

    func makeAudioMix(track: AVAssetTrack? = nil) -> AVAudioMix? {
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: Unmanaged.passUnretained(self).toOpaque(),
            init: { _, clientInfo, storage in
                guard let clientInfo else { return }
                storage.pointee = Unmanaged<PodcastAudioMeter>.fromOpaque(clientInfo).retain().toOpaque()
            },
            finalize: { tap in
                Unmanaged<PodcastAudioMeter>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release()
            },
            prepare: { tap, _, format in
                let meter = PodcastAudioMeter.meter(for: tap)
                let flags = format.pointee.mFormatFlags
                let bits = Int(format.pointee.mBitsPerChannel)
                let packed = flags & kAudioFormatFlagIsPacked != 0
                let nativeEndian = flags & kAudioFormatFlagIsBigEndian == 0
                let code: Int
                if format.pointee.mFormatID != kAudioFormatLinearPCM || !packed || !nativeEndian {
                    code = 0
                } else if flags & kAudioFormatFlagIsFloat != 0 && bits == 32 {
                    code = 32
                } else if flags & kAudioFormatFlagIsSignedInteger != 0 && bits == 16 {
                    code = 16
                } else {
                    code = 0
                }
                meter.spectrum.prepare(format: code, sampleRate: format.pointee.mSampleRate)
                meter.levelBits.store(0, ordering: .relaxed)
            },
            unprepare: { tap in
                PodcastAudioMeter.meter(for: tap).levelBits.store(0, ordering: .relaxed)
            },
            process: { tap, frames, _, buffers, framesOut, flagsOut in
                framesOut.pointee = 0
                flagsOut.pointee = 0
                let status = MTAudioProcessingTapGetSourceAudio(tap, frames, buffers, flagsOut, nil, framesOut)
                let meter = PodcastAudioMeter.meter(for: tap)
                guard status == noErr, framesOut.pointee > 0 else {
                    meter.spectrum.reset()
                    meter.levelBits.store(0, ordering: .relaxed)
                    return
                }
                if flagsOut.pointee & kMTAudioProcessingTapFlag_StartOfStream != 0 {
                    meter.spectrum.reset()
                    meter.levelBits.store(0, ordering: .relaxed)
                }
                if let snapshot = meter.spectrum.measure(buffers, frameCount: Int(framesOut.pointee)) {
                    meter.levelBits.store(snapshot, ordering: .relaxed)
                }
            }
        )
        let flags = MTAudioProcessingTapCreationFlags(kMTAudioProcessingTapCreationFlag_PostEffects)
        var tap: MTAudioProcessingTap?
        let status: OSStatus
        if #available(iOS 27.0, *), track == nil {
            status = MTAudioProcessingTapCreateWithPreferredFormat(nil, &callbacks, flags, nil, &tap)
        } else {
            guard track != nil else { return nil }
            status = MTAudioProcessingTapCreate(nil, &callbacks, flags, &tap)
        }
        guard status == noErr, let tap else { return nil }

        let input = AVMutableAudioMixInputParameters(track: track)
        input.audioTapProcessor = tap
        let mix = AVMutableAudioMix()
        mix.inputParameters = [input]
        return mix
    }

    private static func meter(for tap: MTAudioProcessingTap) -> PodcastAudioMeter {
        Unmanaged<PodcastAudioMeter>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
    }
}

private nonisolated final class PodcastSpectrum: @unchecked Sendable {
    private let size = 2048
    private let storage: UnsafeMutablePointer<Float>
    private let setup: vDSP_DFT_Setup?
    private let bandEdges: [Double] = [80, 300, 650, 1300, 2600, 6000]
    private var format = 0
    private var sampleRate = 0.0
    private var filled = 0

    init() {
        storage = .allocate(capacity: size * 5)
        storage.initialize(repeating: 0, count: size * 5)
        setup = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(size), .FORWARD)
        vDSP_hann_window(storage + size * 4, vDSP_Length(size), Int32(vDSP_HANN_DENORM))
    }

    deinit {
        if let setup { vDSP_DFT_DestroySetup(setup) }
        storage.deinitialize(count: size * 5)
        storage.deallocate()
    }

    func prepare(format: Int, sampleRate: Double) {
        self.format = format
        self.sampleRate = sampleRate
        reset()
    }

    func reset() {
        filled = 0
    }

    func measure(_ buffers: UnsafeMutablePointer<AudioBufferList>, frameCount: Int) -> UInt64? {
        guard let setup, format != 0, sampleRate.isFinite, sampleRate > 0 else { return nil }
        let audio = UnsafeMutableAudioBufferListPointer(buffers)
        guard let buffer = audio.first, let data = buffer.mData, buffer.mNumberChannels > 0 else { return nil }
        let channels = Int(buffer.mNumberChannels)
        let count = min(frameCount, Int(buffer.mDataByteSize) / (format / 8) / channels)
        let floatSamples = format == 32 ? data.assumingMemoryBound(to: Float.self) : nil
        let intSamples = format == 16 ? data.assumingMemoryBound(to: Int16.self) : nil
        let window = storage + size * 4
        var snapshot: UInt64?
        for frame in 0..<count {
            let firstSample = frame * channels
            var mono: Float = 0
            for channel in 0..<channels {
                let index = firstSample + channel
                if let floatSamples {
                    mono += floatSamples[index]
                } else if let intSamples {
                    mono += Float(intSamples[index]) / 32768
                }
            }
            storage[filled] = mono / Float(channels) * window[filled]
            filled += 1
            if filled == size {
                snapshot = analyze(setup)
                filled = 0
            }
        }
        return snapshot
    }

    private func analyze(_ setup: vDSP_DFT_Setup) -> UInt64 {
        let real = storage + size * 2
        let imaginary = storage + size * 3
        vDSP_DFT_Execute(setup, storage, storage + size, real, imaginary)

        let binWidth = sampleRate / Double(size)
        var snapshot: UInt64 = 0
        for band in 0..<PodcastAudioMeter.barCount {
            let lower = Int(min(Double(size / 2), ceil(bandEdges[band] / binWidth)))
            let upper = Int(min(Double(size / 2), ceil(bandEdges[band + 1] / binWidth)))
            var peak: Float = 0
            for bin in lower..<upper {
                peak = max(peak, real[bin] * real[bin] + imaginary[bin] * imaginary[bin])
            }
            // Correct for the Hann window and the one-sided amplitude spectrum.
            let amplitude = peak.squareRoot() * 4 / Float(size)
            guard amplitude.isFinite else { continue }
            let encoded = UInt64((min(1, amplitude).squareRoot() * 255).rounded())
            snapshot |= encoded << (band * 8)
        }
        return snapshot
    }
}
