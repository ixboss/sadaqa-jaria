// ============================================================================
// V2QuranAudioPlayer.swift — V1.0 Quran Recitation Audio Player:
// - 6-reciter EveryAyah catalog with persisted selection in UserDefaults.
// - On-demand download + atomic disk cache (Application Support/Athar/Audio)
//   so played ayahs play 100% offline thereafter; single + continuous playback.
// ============================================================================

import AVFoundation
import Combine
import Foundation

public struct V2QuranReciter: Identifiable, Equatable, Sendable {
    public let id: String; public let folder: String; public let nameAr: String; public let nameEn: String
    public init(id: String, folder: String, nameAr: String, nameEn: String) {
        self.id = id; self.folder = folder; self.nameAr = nameAr; self.nameEn = nameEn
    }
}

public enum V2QuranPlaybackSpeed: Double, CaseIterable, Identifiable, Codable, Sendable {
    case x075 = 0.75
    case x100 = 1.0
    case x125 = 1.25
    case x150 = 1.5

    public var id: Double { rawValue }
    public var rate: Float { Float(rawValue) }

    public var shortLabel: String {
        switch self {
        case .x075: return "0.75x"
        case .x100: return "1.0x"
        case .x125: return "1.25x"
        case .x150: return "1.5x"
        }
    }

    public func formattedLabel(useArabicIndic: Bool) -> String {
        DigitFormatter.format(shortLabel, useArabicIndic: useArabicIndic)
    }

    public var next: V2QuranPlaybackSpeed {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .x100 }
        return all[(idx + 1) % all.count]
    }
}

public enum V2QuranAyahRepeatMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case off = "off"
    case three = "3x"
    case five = "5x"
    case infinite = "infinite"

    public var id: String { rawValue }

    /// Total plays per ayah (`nil` means infinite repeat).
    public var targetCount: Int? {
        switch self {
        case .off: return 1
        case .three: return 3
        case .five: return 5
        case .infinite: return nil
        }
    }

    public func shortLabel(useArabicIndic: Bool) -> String {
        let raw: String
        switch self {
        case .off: raw = "1x"
        case .three: raw = "3x"
        case .five: raw = "5x"
        case .infinite: raw = "∞"
        }
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndic)
    }

    public func displayLabel(isArabic: Bool, useArabicIndic: Bool) -> String {
        let raw: String
        switch self {
        case .off: raw = isArabic ? "بدون تكرار (1×)" : "Off (1x)"
        case .three: raw = isArabic ? "تكرار 3 مرات" : "Repeat 3x"
        case .five: raw = isArabic ? "تكرار 5 مرات" : "Repeat 5x"
        case .infinite: raw = isArabic ? "تكرار مستمر (∞)" : "Infinite (∞)"
        }
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndic)
    }

    public var next: V2QuranAyahRepeatMode {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .off }
        return all[(idx + 1) % all.count]
    }
}

public enum V2QuranRepeatDecision: Equatable, Sendable {
    case replayCurrentAyah(nextIteration: Int)
    case advanceToNextAyah
    case stopPlayback
}

@MainActor
public final class V2QuranAudioPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    public static let shared = V2QuranAudioPlayer()
    public static let reciterStorageKey = "sadaqa.v2.mushaf.reciterId"
    public static let playbackSpeedStorageKey = "sadaqa.v2.mushaf.audioPlaybackSpeed"
    public static let repeatModeStorageKey = "sadaqa.v2.mushaf.audioRepeatMode"

    public static let reciters: [V2QuranReciter] = [
        .init(id: "Alafasy_128kbps", folder: "Alafasy_128kbps", nameAr: "مشاري راشد العفاسي", nameEn: "Mishary Alafasy"),
        .init(id: "Husary_128kbps", folder: "Husary_128kbps", nameAr: "محمود خليل الحصري", nameEn: "Mahmoud Al-Husary"),
        .init(id: "Minshawy_Murattal_128kbps", folder: "Minshawy_Murattal_128kbps", nameAr: "محمد صديق المنشاوي", nameEn: "Muhammad Al-Minshawi"),
        .init(id: "Abdul_Basit_Murattal_192kbps", folder: "Abdul_Basit_Murattal_192kbps", nameAr: "عبد الباسط عبد الصمد", nameEn: "Abdul Basit"),
        .init(id: "Abdurrahmaan_As-Sudais_192kbps", folder: "Abdurrahmaan_As-Sudais_192kbps", nameAr: "عبد الرحمن السديس", nameEn: "Abdurrahman As-Sudais"),
        .init(id: "MaherAlMuaiqly128kbps", folder: "MaherAlMuaiqly128kbps", nameAr: "ماهر المعيقلي", nameEn: "Maher Al-Muaiqly")
    ]

    @Published public private(set) var activeAyah: V2MushafAyah? = nil
    @Published public private(set) var isPlaying: Bool = false
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var errorMessage: String? = nil
    @Published public private(set) var selectedReciterId: String
    @Published public private(set) var playbackSpeed: V2QuranPlaybackSpeed
    @Published public private(set) var repeatMode: V2QuranAyahRepeatMode
    /// 1-based play count for the currently active ayah (e.g. 1 of 3).
    @Published public private(set) var currentAyahIteration: Int = 1

    private let userDefaults: UserDefaults
    private let session: URLSession
    private let cacheBaseDirectory: URL?
    private let fileManager: FileManager

    private var audioPlayer: AVAudioPlayer?
    private var loadTask: Task<Void, Never>?
    private var queue: [V2MushafAyah] = []
    private var currentIndex: Int = 0
    private var isContinuous: Bool = false
    private var onNeedNextPage: (@MainActor () -> [V2MushafAyah]?)?

    public init(
        userDefaults: UserDefaults = .standard,
        session: URLSession = .shared,
        cacheBaseDirectory: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.userDefaults = userDefaults; self.session = session
        self.cacheBaseDirectory = cacheBaseDirectory; self.fileManager = fileManager
        let saved = userDefaults.string(forKey: Self.reciterStorageKey)
        self.selectedReciterId = (saved != nil && Self.reciters.contains(where: { $0.id == saved })) ? saved! : Self.reciters[0].id
        let savedSpeed = userDefaults.double(forKey: Self.playbackSpeedStorageKey)
        self.playbackSpeed = V2QuranPlaybackSpeed(rawValue: savedSpeed) ?? .x100
        let savedRepeat = userDefaults.string(forKey: Self.repeatModeStorageKey)
        self.repeatMode = savedRepeat.flatMap(V2QuranAyahRepeatMode.init(rawValue:)) ?? .off
        super.init()
    }

    public var selectedReciter: V2QuranReciter {
        Self.reciters.first(where: { $0.id == selectedReciterId }) ?? Self.reciters[0]
    }

    public func repeatBadgeText(useArabicIndic: Bool) -> String? {
        switch repeatMode {
        case .off:
            return nil
        case .three:
            return DigitFormatter.format("\(min(max(currentAyahIteration, 1), 3))/3", useArabicIndic: useArabicIndic)
        case .five:
            return DigitFormatter.format("\(min(max(currentAyahIteration, 1), 5))/5", useArabicIndic: useArabicIndic)
        case .infinite:
            return "∞"
        }
    }

    nonisolated public static func completionDecision(
        repeatMode: V2QuranAyahRepeatMode,
        completedIterations: Int,
        isContinuous: Bool
    ) -> V2QuranRepeatDecision {
        let completed = max(1, completedIterations)
        switch repeatMode {
        case .infinite:
            return .replayCurrentAyah(nextIteration: completed + 1)
        case .three:
            if completed < 3 { return .replayCurrentAyah(nextIteration: completed + 1) }
            return isContinuous ? .advanceToNextAyah : .stopPlayback
        case .five:
            if completed < 5 { return .replayCurrentAyah(nextIteration: completed + 1) }
            return isContinuous ? .advanceToNextAyah : .stopPlayback
        case .off:
            return isContinuous ? .advanceToNextAyah : .stopPlayback
        }
    }

    // MARK: - Pure Static URL & Offline Cache Path Helpers

    nonisolated public static func everyAyahURL(reciterFolder: String, surah: Int, ayah: Int) -> URL? {
        guard !reciterFolder.isEmpty, (1...114).contains(surah), (1...999).contains(ayah) else { return nil }
        return URL(string: String(format: "https://everyayah.com/data/%@/%03d%03d.mp3", reciterFolder, surah, ayah))
    }

    nonisolated public static func cacheFileURL(
        reciterId: String, surah: Int, ayah: Int, baseDirectory: URL? = nil, fileManager: FileManager = .default
    ) -> URL? {
        guard !reciterId.isEmpty, (1...114).contains(surah), (1...999).contains(ayah) else { return nil }
        guard let root = baseDirectory ?? (try? fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)) else {
            return nil
        }
        return root
            .appendingPathComponent("Athar", isDirectory: true)
            .appendingPathComponent("Audio", isDirectory: true)
            .appendingPathComponent(reciterId, isDirectory: true)
            .appendingPathComponent(String(format: "%03d%03d.mp3", surah, ayah), isDirectory: false)
    }

    // MARK: - Playback Controls

    public func playAyah(_ ayah: V2MushafAyah) {
        isContinuous = false; queue = [ayah]; currentIndex = 0; onNeedNextPage = nil
        startLoadingAndPlaying(ayah)
    }

    public func playContinuous(startingAt ayah: V2MushafAyah, pageAyahs: [V2MushafAyah], onNeedNextPage: @escaping @MainActor () -> [V2MushafAyah]?) {
        isContinuous = true
        queue = pageAyahs.isEmpty ? [ayah] : pageAyahs
        currentIndex = queue.firstIndex(where: { $0.ayahNumber == ayah.ayahNumber }) ?? 0
        self.onNeedNextPage = onNeedNextPage
        startLoadingAndPlaying(queue[currentIndex])
    }

    public func togglePlayPause() {
        if isPlaying {
            audioPlayer?.pause(); isPlaying = false
        } else if let player = audioPlayer {
            configureAudioSession()
            player.rate = playbackSpeed.rate
            if player.play() { isPlaying = true; errorMessage = nil }
        } else if let ayah = activeAyah {
            startLoadingAndPlaying(ayah)
        }
    }

    public func playNext() {
        if currentIndex + 1 < queue.count {
            currentIndex += 1; startLoadingAndPlaying(queue[currentIndex])
        } else if let nextPageAyahs = onNeedNextPage?(), !nextPageAyahs.isEmpty {
            queue = nextPageAyahs; currentIndex = 0; startLoadingAndPlaying(queue[0])
        } else {
            audioPlayer?.stop(); isPlaying = false
        }
    }

    public func playPrevious() {
        if currentIndex > 0 {
            currentIndex -= 1; startLoadingAndPlaying(queue[currentIndex])
        } else if let player = audioPlayer {
            currentAyahIteration = 1
            player.currentTime = 0; player.rate = playbackSpeed.rate; configureAudioSession()
            if player.play() { isPlaying = true; errorMessage = nil }
        } else if let ayah = activeAyah {
            startLoadingAndPlaying(ayah)
        }
    }

    public func stop() {
        loadTask?.cancel(); loadTask = nil
        audioPlayer?.stop(); audioPlayer = nil
        activeAyah = nil; isPlaying = false; isLoading = false; errorMessage = nil
        queue = []; currentIndex = 0; isContinuous = false; onNeedNextPage = nil; currentAyahIteration = 1
    }

    public func selectReciter(_ id: String) {
        guard Self.reciters.contains(where: { $0.id == id }), id != selectedReciterId else { return }
        selectedReciterId = id
        userDefaults.set(id, forKey: Self.reciterStorageKey)
        if let current = activeAyah { startLoadingAndPlaying(current) }
    }

    public func setPlaybackSpeed(_ speed: V2QuranPlaybackSpeed) {
        guard speed != playbackSpeed else { return }
        playbackSpeed = speed
        userDefaults.set(speed.rawValue, forKey: Self.playbackSpeedStorageKey)
        if let player = audioPlayer {
            player.enableRate = true
            player.rate = speed.rate
        }
    }

    public func cyclePlaybackSpeed() {
        setPlaybackSpeed(playbackSpeed.next)
    }

    public func setRepeatMode(_ mode: V2QuranAyahRepeatMode) {
        guard mode != repeatMode else { return }
        repeatMode = mode
        userDefaults.set(mode.rawValue, forKey: Self.repeatModeStorageKey)
        if let target = mode.targetCount, currentAyahIteration > target {
            currentAyahIteration = 1
        }
    }

    public func cycleRepeatMode() {
        setRepeatMode(repeatMode.next)
    }

    // MARK: - On-Demand Download & Atomic Offline Disk Cache

    private func startLoadingAndPlaying(_ ayah: V2MushafAyah) {
        loadTask?.cancel(); audioPlayer?.stop(); audioPlayer = nil
        activeAyah = ayah; isPlaying = false; errorMessage = nil; currentAyahIteration = 1

        let reciter = selectedReciter
        let surah = Int(ayah.surah), ayahNum = Int(ayah.numberInSurah)
        guard let cacheURL = Self.cacheFileURL(reciterId: reciter.id, surah: surah, ayah: ayahNum, baseDirectory: cacheBaseDirectory, fileManager: fileManager) else {
            errorMessage = "تعذّر تهيئة ذاكرة التلاوة • Unable to prepare audio cache"; return
        }
        if fileManager.fileExists(atPath: cacheURL.path),
           let size = (try? fileManager.attributesOfItem(atPath: cacheURL.path))?[.size] as? NSNumber, size.intValue > 0 {
            isLoading = false; beginLocalPlayback(from: cacheURL); return
        }
        guard let remoteURL = Self.everyAyahURL(reciterFolder: reciter.folder, surah: surah, ayah: ayahNum) else {
            errorMessage = "رابط التلاوة غير صالح • Invalid recitation URL"; return
        }

        isLoading = true
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let (data, response) = try await self.session.data(from: remoteURL)
                try Task.checkCancellation()
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty else {
                    self.isLoading = false
                    self.errorMessage = "تعذّر تحميل التلاوة — تحقق من الاتصال • Offline: unable to load uncached ayah"
                    return
                }
                try self.fileManager.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: cacheURL, options: .atomic)
                try Task.checkCancellation()
                self.isLoading = false
                self.beginLocalPlayback(from: cacheURL)
            } catch is CancellationError {
                return
            } catch {
                self.isLoading = false; self.isPlaying = false
                self.errorMessage = "لا يوجد اتصال بالإنترنت لتحميل هذه الآية • Offline: unable to download uncached ayah"
            }
        }
    }

    private func beginLocalPlayback(from fileURL: URL) {
        configureAudioSession()
        do {
            let player = try AVAudioPlayer(contentsOf: fileURL)
            player.delegate = self
            player.enableRate = true
            player.rate = playbackSpeed.rate
            player.prepareToPlay()
            audioPlayer = player; isPlaying = player.play()
            if !isPlaying { errorMessage = "تعذّر تشغيل الصوت • Unable to start playback" }
        } catch {
            audioPlayer = nil; isPlaying = false
            errorMessage = "ملف التلاوة غير صالح • Audio playback failed"
        }
    }

    private func configureAudioSession() {
        #if os(iOS)
        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playback)
        try? audioSession.setActive(true)
        #endif
    }

    /// Handles completion of the active ayah according to `repeatMode` and `isContinuous`.
    @discardableResult
    public func handleAyahDidFinishPlaying(successfully flag: Bool) -> V2QuranRepeatDecision {
        guard flag else {
            isPlaying = false
            return .stopPlayback
        }
        let decision = Self.completionDecision(
            repeatMode: repeatMode,
            completedIterations: currentAyahIteration,
            isContinuous: isContinuous
        )
        switch decision {
        case .replayCurrentAyah(let nextIteration):
            currentAyahIteration = nextIteration
            if let player = audioPlayer {
                configureAudioSession()
                player.currentTime = 0
                player.enableRate = true
                player.rate = playbackSpeed.rate
                isPlaying = player.play()
            } else if let ayah = activeAyah {
                let preservedIteration = nextIteration
                startLoadingAndPlaying(ayah)
                currentAyahIteration = preservedIteration
            }
        case .advanceToNextAyah:
            playNext()
        case .stopPlayback:
            isPlaying = false
        }
        return decision
    }

    nonisolated public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self, self.audioPlayer === player else { return }
            _ = self.handleAyahDidFinishPlaying(successfully: flag)
        }
    }
}
