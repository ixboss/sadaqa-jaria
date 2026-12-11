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

@MainActor
public final class V2QuranAudioPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    public static let shared = V2QuranAudioPlayer()
    public static let reciterStorageKey = "sadaqa.v2.mushaf.reciterId"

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
        super.init()
    }

    public var selectedReciter: V2QuranReciter {
        Self.reciters.first(where: { $0.id == selectedReciterId }) ?? Self.reciters[0]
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
            player.currentTime = 0; configureAudioSession()
            if player.play() { isPlaying = true; errorMessage = nil }
        } else if let ayah = activeAyah {
            startLoadingAndPlaying(ayah)
        }
    }

    public func stop() {
        loadTask?.cancel(); loadTask = nil
        audioPlayer?.stop(); audioPlayer = nil
        activeAyah = nil; isPlaying = false; isLoading = false; errorMessage = nil
        queue = []; currentIndex = 0; isContinuous = false; onNeedNextPage = nil
    }

    public func selectReciter(_ id: String) {
        guard Self.reciters.contains(where: { $0.id == id }), id != selectedReciterId else { return }
        selectedReciterId = id
        userDefaults.set(id, forKey: Self.reciterStorageKey)
        if let current = activeAyah { startLoadingAndPlaying(current) }
    }

    // MARK: - On-Demand Download & Atomic Offline Disk Cache

    private func startLoadingAndPlaying(_ ayah: V2MushafAyah) {
        loadTask?.cancel(); audioPlayer?.stop(); audioPlayer = nil
        activeAyah = ayah; isPlaying = false; errorMessage = nil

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
            player.delegate = self; player.prepareToPlay()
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

    nonisolated public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self, self.audioPlayer === player else { return }
            if flag && self.isContinuous { self.playNext() } else { self.isPlaying = false }
        }
    }
}
