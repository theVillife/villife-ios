import AVFoundation
import MediaPlayer
import Observation
import SwiftUI
import UIKit

enum RepeatMode {
    case off
    case all
    case one
}

@MainActor @Observable
final class Player {
    var queue: [Track] = []
    var index = 0
    var current: Track?
    var isPlaying = false
    var isLoading = false
    var position: Double = 0
    var duration: Double = 0
    var shuffle = false
    var repeatMode: RepeatMode = .off
    var sleepEndsAt: Date?
    var errorMessage: String?

    @ObservationIgnored weak var library: Library?
    @ObservationIgnored weak var downloads: Downloads?
    @ObservationIgnored weak var connectivity: Connectivity?
    @ObservationIgnored private let decks: [AVPlayer] = [AVPlayer(), AVPlayer()]
    @ObservationIgnored private var active = 0
    @ObservationIgnored private var preloadedID: String?
    @ObservationIgnored private var crossfading = false
    @ObservationIgnored private var fadeTask: Task<Void, Never>?
    @ObservationIgnored private var sleepTask: Task<Void, Never>?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var observerTasks: [Task<Void, Never>] = []
    @ObservationIgnored private var originalQueue: [Track] = []
    @ObservationIgnored private var artworkImage: UIImage?
    @ObservationIgnored private var failureHandled = false
    @ObservationIgnored private var failures = 0

    private var player: AVPlayer { decks[active] }
    private var standby: AVPlayer { decks[1 - active] }

    private var crossfadeSeconds: Double {
        UserDefaults.standard.object(forKey: "crossfadeSeconds") as? Double ?? 4
    }

    init() {
        configureSession()
        configureRemoteCommands()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self else { return }
                self.tick()
            }
        }
        observerTasks.append(Task { [weak self] in
            for await note in NotificationCenter.default.notifications(named: .AVPlayerItemDidPlayToEndTime) {
                guard let self else { return }
                self.itemEnded(note.object as? AVPlayerItem)
            }
        })
        observerTasks.append(Task { [weak self] in
            for await note in NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification) {
                guard let self else { return }
                self.handleInterruption(note)
            }
        })
    }

    func isPlayable(_ track: Track) -> Bool {
        (connectivity?.isOnline ?? true) || downloads?.contains(track.id) == true
    }

    private func rejectOffline() {
        errorMessage = String(localized: "This track is not downloaded and there is no connection")
    }

    func start(queue source: [Track], at requestedIndex: Int? = nil, shuffled: Bool = false) {
        var tracks = source
        var startIndex = requestedIndex
        if !(connectivity?.isOnline ?? true) {
            let startID = requestedIndex.flatMap { source.indices.contains($0) ? source[$0].id : nil }
            tracks = source.filter { isPlayable($0) }
            startIndex = startID.flatMap { id in tracks.firstIndex { $0.id == id } }
        }
        guard !tracks.isEmpty else {
            if !source.isEmpty { rejectOffline() }
            return
        }
        originalQueue = tracks
        shuffle = shuffled
        if shuffled {
            let pick = min(startIndex ?? Int.random(in: 0..<tracks.count), tracks.count - 1)
            var rest = tracks
            let first = rest.remove(at: pick)
            queue = [first] + rest.shuffled()
            load(at: 0, fade: false)
        } else {
            queue = tracks
            load(at: min(startIndex ?? 0, tracks.count - 1), fade: false)
        }
    }

    func play(_ track: Track, in list: [Track]) {
        guard isPlayable(track) else {
            rejectOffline()
            return
        }
        let tracks = list.isEmpty ? [track] : list
        let position = tracks.firstIndex { $0.id == track.id } ?? 0
        start(queue: tracks, at: position)
    }

    func togglePlay() {
        if isPlaying { pause() } else { resume() }
    }

    func pause() {
        isPlaying = false
        for deck in decks { deck.pause() }
        refreshNowPlaying()
    }

    func resume() {
        guard current != nil else { return }
        activateSession()
        isPlaying = true
        player.play()
        if crossfading { standby.play() }
        refreshNowPlaying()
    }

    func next() {
        guard !queue.isEmpty else { return }
        if let target = nextIndex(auto: false) {
            load(at: target, fade: false)
        } else {
            finishQueue()
        }
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if position > 3 || (index == 0 && repeatMode != .all) {
            seek(to: 0)
            return
        }
        for step in 1...queue.count {
            let candidate = ((index - step) % queue.count + queue.count) % queue.count
            if isPlayable(queue[candidate]) {
                load(at: candidate, fade: false)
                return
            }
        }
    }

    func seek(to seconds: Double) {
        let limit = duration > 0 ? duration : seconds
        let target = max(0, min(seconds, limit))
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        position = target
        refreshNowPlaying()
    }

    func toggleShuffle() {
        guard !queue.isEmpty else {
            shuffle.toggle()
            return
        }
        if shuffle {
            let currentID = current?.id
            let ids = Set(queue.map(\.id))
            var restored = originalQueue.filter { ids.contains($0.id) }
            let known = Set(restored.map(\.id))
            restored += queue.filter { !known.contains($0.id) }
            queue = restored
            index = queue.firstIndex { $0.id == currentID } ?? min(index, queue.count - 1)
        } else {
            originalQueue = queue
            let head = Array(queue.prefix(index + 1))
            let tail = Array(queue.suffix(from: index + 1)).shuffled()
            queue = head + tail
        }
        shuffle.toggle()
        invalidatePreload()
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
        invalidatePreload()
    }

    func playNext(_ track: Track) {
        guard isPlayable(track) else {
            rejectOffline()
            return
        }
        guard !queue.isEmpty else {
            start(queue: [track])
            return
        }
        queue.insert(track, at: index + 1)
        originalQueue.append(track)
        invalidatePreload()
    }

    func enqueue(_ track: Track) {
        guard isPlayable(track) else {
            rejectOffline()
            return
        }
        guard !queue.isEmpty else {
            start(queue: [track])
            return
        }
        queue.append(track)
        originalQueue.append(track)
        invalidatePreload()
    }

    func jump(to position: Int) {
        load(at: position, fade: false)
    }

    func removeFromQueue(at offsets: IndexSet) {
        let removesCurrent = offsets.contains(index)
        let before = offsets.filter { $0 < index }.count
        queue.remove(atOffsets: offsets)
        if queue.isEmpty {
            stop()
            return
        }
        index = min(max(index - before, 0), queue.count - 1)
        if removesCurrent {
            load(at: index, fade: false)
        } else {
            invalidatePreload()
        }
    }

    func moveInQueue(from source: IndexSet, to destination: Int) {
        let currentID = current?.id
        queue.move(fromOffsets: source, toOffset: destination)
        if let currentID, let position = queue.firstIndex(where: { $0.id == currentID }) { index = position }
        invalidatePreload()
    }

    func stop() {
        fadeTask?.cancel()
        crossfading = false
        for deck in decks {
            deck.pause()
            deck.replaceCurrentItem(with: nil)
        }
        queue = []
        originalQueue = []
        current = nil
        index = 0
        isPlaying = false
        isLoading = false
        position = 0
        duration = 0
        preloadedID = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func setSleepTimer(minutes: Int?) {
        sleepTask?.cancel()
        sleepTask = nil
        sleepEndsAt = nil
        guard let minutes else { return }
        let seconds = Double(minutes) * 60
        sleepEndsAt = Date().addingTimeInterval(seconds)
        sleepTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if Task.isCancelled { return }
            self?.pause()
            self?.sleepEndsAt = nil
        }
    }

    private func nextIndex(auto: Bool) -> Int? {
        guard !queue.isEmpty else { return nil }
        if auto && repeatMode == .one { return index }
        var candidates = Array((index + 1)..<queue.count)
        if repeatMode == .all { candidates += Array(0..<index) }
        return candidates.first { isPlayable(queue[$0]) }
    }

    private func makeItem(for track: Track) -> AVPlayerItem {
        if let local = downloads?.fileURL(for: track.id) { return AVPlayerItem(url: local) }
        return AVPlayerItem(url: SearchAPI.streamURL(for: track))
    }

    private func invalidatePreload() {
        guard !crossfading else { return }
        standby.replaceCurrentItem(with: nil)
        preloadedID = nil
    }

    private func preloadNext() {
        guard preloadedID == nil, repeatMode != .one, let target = nextIndex(auto: true), target != index else { return }
        let track = queue[target]
        standby.replaceCurrentItem(with: makeItem(for: track))
        standby.volume = 0
        preloadedID = track.id
    }

    private func load(at newIndex: Int, fade: Bool) {
        guard queue.indices.contains(newIndex) else { return }
        fadeTask?.cancel()
        if crossfading {
            let old = decks[1 - active]
            old.pause()
            old.replaceCurrentItem(with: nil)
            decks[active].volume = 1
            crossfading = false
            preloadedID = nil
        }
        let track = queue[newIndex]
        let outgoing = decks[active]
        let incoming = decks[1 - active]
        let canFade = fade && isPlaying && outgoing.currentItem != nil
        active = 1 - active
        if preloadedID != track.id || incoming.currentItem == nil {
            incoming.replaceCurrentItem(with: makeItem(for: track))
        }
        preloadedID = nil
        index = newIndex
        current = track
        position = 0
        duration = Double(track.duration)
        isPlaying = true
        isLoading = true
        errorMessage = nil
        failureHandled = false
        activateSession()
        incoming.volume = canFade ? 0 : 1
        incoming.play()
        if canFade {
            runCrossfade(from: outgoing, to: incoming)
        } else {
            outgoing.pause()
            outgoing.replaceCurrentItem(with: nil)
        }
        library?.pushHistory(track)
        loadArtwork(for: track)
        refreshNowPlaying()
    }

    private func runCrossfade(from outgoing: AVPlayer, to incoming: AVPlayer) {
        let steps = max(Int(crossfadeSeconds * 20), 1)
        crossfading = true
        fadeTask = Task { [weak self] in
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(50))
                if Task.isCancelled { return }
                let progress = Float(step) / Float(steps)
                outgoing.volume = cos(progress * Float.pi / 2)
                incoming.volume = sin(progress * Float.pi / 2)
            }
            outgoing.pause()
            outgoing.replaceCurrentItem(with: nil)
            incoming.volume = 1
            self?.crossfading = false
        }
    }

    private func tick() {
        guard let item = player.currentItem else { return }
        let time = player.currentTime().seconds
        if time.isFinite { position = max(0, time) }
        let length = item.duration.seconds
        if length.isFinite, length > 0 { duration = length }
        isLoading = isPlaying && player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        if item.status == .failed && !failureHandled {
            handleFailure()
            return
        }
        if position > 1 { failures = 0 }
        guard isPlaying, !crossfading else { return }
        let remaining = duration - position
        if remaining < 30 { preloadNext() }
        let fade = crossfadeSeconds
        if fade > 0, duration > fade * 2.5, remaining <= fade, repeatMode != .one,
           let target = nextIndex(auto: true), target != index {
            load(at: target, fade: true)
        }
    }

    private func itemEnded(_ item: AVPlayerItem?) {
        guard let item, item === player.currentItem else { return }
        if repeatMode == .one {
            player.seek(to: .zero)
            player.play()
            isPlaying = true
            return
        }
        if let target = nextIndex(auto: true) {
            load(at: target, fade: false)
        } else {
            finishQueue()
        }
    }

    private func finishQueue() {
        player.pause()
        player.seek(to: .zero)
        isPlaying = false
        position = 0
        refreshNowPlaying()
    }

    private func handleFailure() {
        failureHandled = true
        failures += 1
        errorMessage = String(localized: "Could not play this track")
        if failures >= 3 {
            pause()
            failures = 0
            return
        }
        if let target = nextIndex(auto: true), target != index {
            load(at: target, fade: false)
            errorMessage = String(localized: "Could not play this track")
        } else {
            pause()
        }
    }

    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began {
            pause()
        } else if let optionRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                  AVAudioSession.InterruptionOptions(rawValue: optionRaw).contains(.shouldResume) {
            resume()
        }
    }

    private func configureSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
    }

    private func activateSession() {
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlay() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            let time = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime ?? 0
            Task { @MainActor in self?.seek(to: time) }
            return .success
        }
    }

    private func loadArtwork(for track: Track) {
        artworkTask?.cancel()
        artworkImage = nil
        guard let url = track.artworkURL else { return }
        artworkTask = Task { [weak self] in
            guard let image = await ArtworkStore.image(for: url) else { return }
            if Task.isCancelled { return }
            guard let self, self.current?.id == track.id else { return }
            self.artworkImage = image
            self.refreshNowPlaying()
        }
    }

    private func refreshNowPlaying() {
        guard let track = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let image = artworkImage {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
