//
//  DailyPracticeGoalView.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/12/09.
//

import AVFoundation
import SwiftUI
import Combine

/// Temporary recording and range practice, isolated from the subtitle renderer.
@MainActor @Observable
final class ShadowingRecording {
    enum Sheet: String, Identifiable {
        case selection, result
        var id: String { rawValue }
    }

    var sheet: Sheet?
    private(set) var range: ClosedRange<Double>?
    private(set) var elapsed: Double = 0
    private(set) var lineCount = 0
    struct LineResult: Identifiable {
        let id: Int
        let line: CaptionLine
        var url: URL?
    }

    private(set) var results: [LineResult] = []
    private(set) var isRecording = false
    private var lineIndex = 0
    private var canRecord = false
    private var advancing = false
    private(set) var recordingMessage: String?
    private var recorder: AVAudioRecorder?
    var hasActiveMicrophone: Bool { recorder?.isRecording == true }
    private var item: AVPlayerItem?
    private var boundaryObserver: Any?
    private var audioSessionChanged = false
    private var suspendedAudioMix: AVAudioMix?
    private var starting = false
    private var generation = UUID()
    private var startedAt: Date?

    func menuAction(_ vm: PlayerViewManager) {
        if range != nil {
            finish(vm)
        } else if !starting, !vm.captions.isEmpty, !vm.isVideoLoading {
            vm.pausePlayer()
            sheet = .selection
        }
    }

    func start(_ lines: [CaptionLine], vm: PlayerViewManager) async {
        guard !starting, range == nil, let item = vm.player.currentItem,
              let first = lines.first, let last = lines.last,
              lines.allSatisfy({ $0.start.isFinite && $0.end.isFinite && $0.end > $0.start }),
              last.end > first.start else { return }
        starting = true
        let token = UUID()
        generation = token
        defer { if generation == token { starting = false } }
        sheet = nil
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard generation == token, vm.player.currentItem === item, vm.isDetailVisible else { return }

        discardRecording()
        recordingMessage = nil
        canRecord = allowed
        if !allowed {
            recordingMessage = "マイクの使用が許可されていません。"
        }

        self.item = item
        results = lines.enumerated().map { LineResult(id: $0.offset, line: $0.element) }
        range = first.start...last.end
        lineCount = lines.count
        lineIndex = 0
        elapsed = 0
        startedAt = Date()
        vm.startPracticeTimingIfNeeded()
        await playCurrentLine(vm, token: token)
    }

    private func playCurrentLine(_ vm: PlayerViewManager, token: UUID) async {
        guard generation == token, let item, vm.player.currentItem === item,
              results.indices.contains(lineIndex) else { return }
        advancing = true
        let line = results[lineIndex].line
        vm.pausePlayer()
        removeBoundary(vm)

        if starting {
            // Preserve the normal podcast meter, but use an independent playback item for practice.
            suspendedAudioMix = item.audioMix
        }

        if canRecord && !audioSessionChanged {
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
                audioSessionChanged = true
                try session.setActive(true)
            } catch {
                canRecord = false
                restoreAudioSession()
                recordingMessage = "録音を開始できませんでした。"
            }
        }

        // Recreate a failed item (and isolate the podcast tap from the recording route).
        if item.status == .failed || (starting && suspendedAudioMix != nil) {
            let replacement = vm.replaceItemForShadowing(item)
            self.item = replacement
        }
        guard let activeItem = self.item else { cancel(vm); return }
        let moved = await vm.seekToShadowingStart(line)
        guard generation == token else { return }
        guard moved, vm.player.currentItem === activeItem, vm.isDetailVisible else {
            cancel(vm)
            return
        }
        advancing = false
        starting = false

        // Observe every selected sentence boundary without stopping the player.
        let times = Set(results.flatMap { [$0.line.start, $0.line.end] })
            .filter { $0 > line.start }
            .sorted()
        boundaryObserver = vm.player.addBoundaryTimeObserver(
            forTimes: times.map { NSValue(time: CMTime(seconds: $0, preferredTimescale: 600)) },
            queue: .main
        ) { [weak self, weak vm] in
            Task { @MainActor in
                guard let self, let vm, self.generation == token else { return }
                _ = self.handlePlayback(vm.playbackCurrentTime, vm: vm)
            }
        }
        vm.requestScrollToCurrentLine()
        // Establish the microphone input before starting the output stream.
        beginRecording()
        if canRecord && recorder == nil {
            canRecord = false
            restoreAudioSession()
        }
        vm.playPlayer()
    }

    func handlePlayback(_ time: Double, vm: PlayerViewManager) -> Bool {
        if sheet == .selection || sheet == .result { return true }
        guard let range else { return starting }
        guard vm.player.currentItem === item else {
            cancel(vm)
            return false
        }
        guard !starting, !advancing, time.isFinite else { return true }
        if item?.status == .failed {
            print("Shadowing player failed: \(String(describing: item?.error))")
            finish(vm)
            return true
        }
        if time >= range.upperBound - 0.005 || time < range.lowerBound - 0.1 {
            finish(vm)
            return true
        }
        if let index = results.firstIndex(where: { time >= $0.line.start - 0.005 && time < $0.line.end - 0.005 }) {
            if lineIndex != index {
                stopRecording()
                lineIndex = index
                vm.selectShadowingCaption(results[index].line)
                if vm.player.timeControlStatus == .playing { beginRecording() }
            } else if !isRecording && vm.player.timeControlStatus == .playing {
                beginRecording()
            }
            vm.syncCurrentSubtitleLine()
        } else {
            stopRecording()
        }
        return true
    }

    private func removeBoundary(_ vm: PlayerViewManager) {
        if let boundaryObserver {
            vm.player.removeTimeObserver(boundaryObserver)
            self.boundaryObserver = nil
        }
    }

    func replaySelectedLine(_ line: CaptionLine, vm: PlayerViewManager) async -> Bool {
        guard range != nil else { return false }
        guard let index = results.firstIndex(where: { $0.line.id == line.id }) else { return true }
        generation = UUID()
        stopRecording()
        starting = false
        lineIndex = index
        await playCurrentLine(vm, token: generation)
        return true
    }

    private func beginRecording() {
        guard !isRecording else { return }
        isRecording = true
        guard canRecord else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        do {
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ])
            guard recorder.record() else {
                try? FileManager.default.removeItem(at: url)
                recordingMessage = "録音を開始できませんでした。"
                return
            }
            self.recorder = recorder
            if let oldURL = results[lineIndex].url { try? FileManager.default.removeItem(at: oldURL) }
            results[lineIndex].url = url
        } catch {
            try? FileManager.default.removeItem(at: url)
            recordingMessage = "録音を開始できませんでした。"
            print("Shadowing recorder failed: \(error)")
        }
    }

    private func stopRecording() {
        recorder?.stop()
        recorder = nil
        isRecording = false
    }

    func playbackStateChanged(_ status: AVPlayer.TimeControlStatus, vm: PlayerViewManager) {
        guard range != nil, !advancing, !starting else { return }
        if status == .playing {
            if let recorder, !recorder.isRecording { recorder.record() }
            _ = handlePlayback(vm.playbackCurrentTime, vm: vm)
        } else {
            recorder?.pause()
        }
    }

    func finish(_ vm: PlayerViewManager, showResult: Bool = true) {
        guard range != nil else { return }
        generation = UUID()
        starting = false
        advancing = false
        isRecording = false
        vm.pausePlayer()
        stopRecording()
        if let startedAt {
            elapsed = Date().timeIntervalSince(startedAt)
        }
        startedAt = nil
        removeBoundary(vm)
        range = nil
        restoreAudioSession()
        if let suspendedAudioMix, item?.status != .failed {
            item?.audioMix = suspendedAudioMix
        }
        suspendedAudioMix = nil

        if showResult {
            sheet = .result
        } else {
            clearResult()
        }

        if let start = vm.practiceStartedAt, let video = vm.currentVideoItem {
            vm.practiceStartedAt = nil
            let end = Date()
            let seconds = Int(end.timeIntervalSince(start).rounded())

            if seconds > 0 {
                Task {
                    await vm.videoStore.reportPracticeSession(
                        contentLanguage: video.contentLanguage,
                        practiceDate: sqliteDateString(from: start),
                        startedAt: start, endedAt: end, durationSeconds: seconds
                    )
                }
            }
        }
    }

    func cancel(_ vm: PlayerViewManager) {
        generation = UUID()
        starting = false
        if range != nil { finish(vm, showResult: false) }
        else { discardRecording(); restoreAudioSession() }
        sheet = nil
        clearResult()
    }

    func clearResult() {
        discardRecording()
        item = nil
    }

    private func discardRecording() {
        recorder?.stop()
        recorder = nil
        for result in results {
            if let url = result.url { try? FileManager.default.removeItem(at: url) }
        }
        results = []
    }

    private func restoreAudioSession() {
        guard audioSessionChanged else { return }
        audioSessionChanged = false
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
    }

    func originalPlayer(for line: CaptionLine) -> AVPlayer? {
        guard let item else { return nil }
        let preview = AVPlayerItem(asset: item.asset)
        preview.forwardPlaybackEndTime = CMTime(seconds: line.end, preferredTimescale: 600)
        let player = AVPlayer(playerItem: preview)

        return player
    }

}

struct ShadowingRecordingSheetModifier: ViewModifier {
    let vm: PlayerViewManager

    func body(content: Content) -> some View {
        @Bindable var recording = vm.shadowingRecording
        content.sheet(item: $recording.sheet) { sheet in
            switch sheet {
                case .selection:
                    ShadowingRangeSelection(vm: vm, captions: vm.captions)
                case .result:
                    ShadowingRecordingResultView(recording: recording)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { notification in
            if let item = notification.object as? AVPlayerItem, item === vm.player.currentItem {
                _ = recording.handlePlayback(vm.playbackCurrentTime, vm: vm)
            }
        }
        .overlay(alignment: .bottom) {
            if recording.isRecording {
                Label(recording.hasActiveMicrophone ? "録音中" : "発話練習中", systemImage: recording.hasActiveMicrophone ? "mic.fill" : "mic.slash")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.red, in: Capsule())
                    .padding(.bottom, 12)
                    .allowsHitTesting(false)
            }
        }
        .onDisappear {
            vm.shadowingRecording.cancel(vm)
        }
    }
}

private struct ShadowingRangeSelection: View {
    let vm: PlayerViewManager
    @State private var captions: [CaptionLine]

    init(vm: PlayerViewManager, captions: [CaptionLine]) {
        self.vm = vm
        _captions = State(initialValue: captions)
    }

    @Environment(\.dismiss) private var dismiss
    @State private var selected: ClosedRange<Int>?

    @Environment(\.horizontalSizeClass) private var sizeClass

    private var artwork: UIImage? { vm.playerNowPlaying.nowPlayingArtwork }

    private var selectedLines: ArraySlice<CaptionLine> {
        guard let selected, captions.indices.contains(selected.upperBound) else { return [] }
        return captions[selected]
    }

    private var durationText: String {
        guard let first = selectedLines.first, let last = selectedLines.last,
              first.start.isFinite, last.end.isFinite else { return "0:00" }
        let seconds = Int(max(0, last.end - first.start).rounded())

        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var characterCount: Int {
        selectedLines.reduce(0) { $0 + $1.text.count }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 24)
                .padding(.vertical, 20)

            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(Array(captions.enumerated()), id: \.element.id) { index, line in
                        captionCard(line, index: index)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
            .defaultScrollAnchor(.top)
        }
        .background(Color.white.ignoresSafeArea())
        .environment(\.colorScheme, .light)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Group {
                if let artwork {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        Color.secondary.opacity(0.12)
                        Image(systemName: "waveform")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 68, height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 14))

            VStack(alignment: .leading, spacing: 5) {
                Text("\(selectedLines.count)行選択済み")
                    .font(.headline)
                Text("\(durationText) ・ \(characterCount)文字")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 0)

            Button {
                let lines = Array(selectedLines)
                guard !lines.isEmpty else { return }

                Task {
                    await vm.shadowingRecording.start(lines, vm: vm)
                }
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 28, height: 28)
            }
            .buttonBorderShape(.circle)
            .buttonStyle_glass_IfAvailable()
            .tint(.primary)
            .disabled(selectedLines.isEmpty)
            .accessibilityLabel("シャドーイング開始")
        }
    }

    private func captionCard(_ line: CaptionLine, index: Int) -> some View {
        let isSelected = selected?.contains(index) == true

        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                if let range = selected {
                    if index < range.lowerBound {
                        selected = index...range.upperBound
                    } else if index > range.upperBound {
                        selected = range.lowerBound...index
                    } else if range.lowerBound == range.upperBound {
                        selected = nil
                    } else if index - range.lowerBound <= range.upperBound - index {
                        selected = (index + 1)...range.upperBound
                    } else {
                        selected = range.lowerBound...(index - 1)
                    }
                } else {
                    selected = index...index
                }
            }
        } label: {
            Text(line.text)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .background {
                    if isSelected {
                        videoCoverView(
                            artwork: artwork,
                            sizeClass_regular: sizeClass == .regular,
                            usesNeutralFallback: true
                        )
                        .overlay(Color.black.opacity(0.15))
                    } else {
                        Color.white
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(isSelected ? Color.white.opacity(0.16) : Color.primary.opacity(0.04))
                }
                .shadow(color: .black.opacity(isSelected ? 0.16 : 0.07), radius: isSelected ? 9 : 6, x: 0, y: 3)
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

}

private struct ShadowingRecordingResultView: View {
    let recording: ShadowingRecording
    @Environment(\.dismiss) private var dismiss
    @State private var original: AVPlayer?
    @State private var replay: AVAudioPlayer?
    @State private var activeOriginalID: Int?
    @State private var activeReplayID: Int?
    @State private var isPreviewPlaying = false
    @State private var previewRequest = UUID()

    private func toggleOriginal(_ result: ShadowingRecording.LineResult) {
        if activeOriginalID == result.id, let original {
            if isPreviewPlaying {
                previewRequest = UUID()
                original.pause()
                isPreviewPlaying = false
            } else if original.currentTime().seconds >= result.line.end - 0.01 || original.currentTime().seconds < result.line.start - 0.01 || !original.currentTime().seconds.isFinite {
                startOriginal(result)
            } else {
                original.play()
                isPreviewPlaying = true
            }
            return
        }
        startOriginal(result)
    }

    private func startOriginal(_ result: ShadowingRecording.LineResult) {
        replay?.stop()
        replay = nil
        activeReplayID = nil
        original?.pause()
        original = recording.originalPlayer(for: result.line)
        activeOriginalID = result.id
        let request = UUID()
        previewRequest = request
        isPreviewPlaying = original != nil
        guard let original else { return }

        Task {
            let moved = await original.seek(
                to: CMTime(seconds: result.line.start, preferredTimescale: 600),
                toleranceBefore: .zero,
                toleranceAfter: .zero
            )
            guard previewRequest == request, self.original === original else { return }

            if moved {
                original.play()
            } else {
                isPreviewPlaying = false
            }
        }
    }

    private func toggleReplay(_ result: ShadowingRecording.LineResult) {
        if activeReplayID == result.id, let replay {
            if replay.isPlaying {
                replay.pause()
                isPreviewPlaying = false
            } else {
                isPreviewPlaying = replay.play()
            }
            return
        }
        previewRequest = UUID()
        original?.pause()
        original = nil
        activeOriginalID = nil
        replay?.stop()
        replay = nil
        activeReplayID = nil
        isPreviewPlaying = false
        guard let url = result.url, let player = try? AVAudioPlayer(contentsOf: url) else { return }

        replay = player
        activeReplayID = result.id
        isPreviewPlaying = player.play()
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.green)
                        Text("シャドーイング完了").font(.title2.bold())
                        Text("練習時間：\(Int(recording.elapsed))秒")
                        Text("\(recording.lineCount)行")
                    }
                    .frame(maxWidth: .infinity)
                }

                ForEach(recording.results) { result in
                    Section {
                        Text(result.line.text)
                            .font(.headline)

                        Button {
                            toggleOriginal(result)
                        } label: {
                            Label("お手本の音声", systemImage: activeOriginalID == result.id && isPreviewPlaying ? "pause.fill" : "play.fill")
                        }

                        Button {
                            toggleReplay(result)
                        } label: {
                            Label("自分の録音", systemImage: activeReplayID == result.id && isPreviewPlaying ? "pause.fill" : "play.fill")
                        }
                        .disabled(result.url == nil)
                    } header: {
                        Text("\(result.id + 1)行目")
                    }
                }

                if let message = recording.recordingMessage {
                    Text(message).font(.footnote)
                }
            }
            .navigationTitle("練習結果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") {
                        dismiss()
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { notification in
            if let item = notification.object as? AVPlayerItem, item === original?.currentItem {
                isPreviewPlaying = false
                original = nil
                activeOriginalID = nil
            }
        }
        .onReceive(Timer.publish(every: 0.15, on: .main, in: .common).autoconnect()) { _ in
            if activeReplayID != nil, isPreviewPlaying, replay?.isPlaying != true {
                isPreviewPlaying = false
                replay = nil
                activeReplayID = nil
            }

            if let original, let id = activeOriginalID,
               let result = recording.results.first(where: { $0.id == id }),
               original.currentTime().seconds >= result.line.end - 0.005 {
                original.pause()
                self.original = nil
                activeOriginalID = nil
                isPreviewPlaying = false
            }
        }
        .onDisappear {
            previewRequest = UUID()
            original?.pause();
            original = nil;
            replay?.stop();
            recording.clearResult()
        }
    }
}
