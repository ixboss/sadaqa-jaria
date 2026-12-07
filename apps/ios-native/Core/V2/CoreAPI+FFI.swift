// ============================================================================
// CoreAPI+FFI.swift — UniFFI 0.33.0 DTO bridges for RustCoreAPI.
// Compiled ONLY when `sadaqa_coreFFI` XCFramework is linked.
// ============================================================================

#if canImport(sadaqa_coreFFI)
import sadaqa_coreFFI

extension CoreCalculationMethod {
    func toFfi() -> FfiCalculationMethod {
        switch self {
        case .muslimWorldLeague: return .muslimWorldLeague
        case .egyptian: return .egyptian
        case .karachi: return .karachi
        case .ummAlQura: return .ummAlQura
        case .dubai: return .dubai
        case .moonsightingCommittee: return .moonsightingCommittee
        case .northAmerica: return .northAmerica
        case .kuwait: return .kuwait
        case .qatar: return .qatar
        case .singapore: return .singapore
        case .tehran: return .tehran
        case .turkey: return .turkey
        }
    }
}

extension CoreMadhab {
    func toFfi() -> FfiMadhab {
        switch self {
        case .shafi: return .shafi
        case .hanafi: return .hanafi
        }
    }
}

extension CoreHighLatitudeRule {
    func toFfi() -> FfiHighLatitudeRule {
        switch self {
        case .middleOfTheNight: return .middleOfTheNight
        case .seventhOfTheNight: return .seventhOfTheNight
        case .twilightAngle: return .twilightAngle
        }
    }
}

extension CorePrayerName {
    func toFfi() -> FfiPrayerName {
        switch self {
        case .fajr: return .fajr
        case .sunrise: return .sunrise
        case .dhuhr: return .dhuhr
        case .asr: return .asr
        case .maghrib: return .maghrib
        case .isha: return .isha
        }
    }
}

extension CorePrayerConfig {
    func toFfi() -> FfiPrayerConfig {
        FfiPrayerConfig(
            lat: lat,
            lng: lng,
            method: method.toFfi(),
            madhab: madhab.toFfi(),
            highLatitudeRule: highLatitudeRule.toFfi(),
            fajrOffsetMin: fajrOffsetMin,
            sunriseOffsetMin: sunriseOffsetMin,
            dhuhrOffsetMin: dhuhrOffsetMin,
            asrOffsetMin: asrOffsetMin,
            maghribOffsetMin: maghribOffsetMin,
            ishaOffsetMin: ishaOffsetMin
        )
    }
}

extension CoreSalahName {
    func toFfi() -> FfiSalahName {
        switch self {
        case .fajr: return .fajr
        case .dhuhr: return .dhuhr
        case .asr: return .asr
        case .maghrib: return .maghrib
        case .isha: return .isha
        }
    }

    static func fromFfi(_ value: FfiSalahName) -> CoreSalahName {
        switch value {
        case .fajr: return .fajr
        case .dhuhr: return .dhuhr
        case .asr: return .asr
        case .maghrib: return .maghrib
        case .isha: return .isha
        }
    }
}

extension CoreSalahStatus {
    func toFfi() -> FfiSalahStatus {
        switch self {
        case .prayed: return .prayed
        case .late: return .late
        case .missed: return .missed
        case .exempt: return .exempt
        }
    }

    static func fromFfi(_ value: FfiSalahStatus) -> CoreSalahStatus {
        switch value {
        case .prayed: return .prayed
        case .late: return .late
        case .missed: return .missed
        case .exempt: return .exempt
        }
    }
}

extension CoreSalahLogEntry {
    func toFfi() -> FfiSalahLogEntry {
        FfiSalahLogEntry(
            uuid: uuid,
            dayKey: dayKey,
            prayerName: prayerName.toFfi(),
            status: status.toFfi(),
            loggedAt: loggedAt,
            updatedAt: updatedAt,
            deleted: deleted
        )
    }

    static func fromFfi(_ entry: FfiSalahLogEntry) -> CoreSalahLogEntry {
        CoreSalahLogEntry(
            uuid: entry.uuid,
            dayKey: entry.dayKey,
            prayerName: CoreSalahName.fromFfi(entry.prayerName),
            status: CoreSalahStatus.fromFfi(entry.status),
            loggedAt: entry.loggedAt,
            updatedAt: entry.updatedAt,
            deleted: entry.deleted
        )
    }
}

extension CoreWidgetSnapshot {
    func toFfi() -> FfiWidgetSnapshot {
        FfiWidgetSnapshot(
            schemaVersion: schemaVersion,
            generatedAtMs: generatedAtMs,
            cityName: cityName,
            timezone: timezone,
            hijriDateLabel: hijriDateLabel,
            useArabicIndicDigits: useArabicIndicDigits,
            nextPrayer: nextPrayer.toFfi(),
            nextPrayerAtMs: nextPrayerAtMs,
            nextPrayerFormatted: nextPrayerFormatted,
            prayers: prayers.map {
                FfiWidgetPrayerItem(name: $0.name.toFfi(), atMs: $0.atMs, formatted: $0.formatted)
            }
        )
    }
}

extension CoreMushafPageRecord {
    static func fromFfi(_ p: MushafPageRecord) -> CoreMushafPageRecord {
        CoreMushafPageRecord(
            pageNumber: p.pageNumber,
            juz: p.juz,
            hizb: p.hizb,
            surahHeaders: p.surahHeaders,
            lines: p.lines.map {
                CoreMushafLineRecord(lineNumber: $0.lineNumber, kind: $0.kind, surah: $0.surah, ayahNumber: $0.ayahNumber, codeV1: $0.codeV1, textQpcHafs: $0.textQpcHafs)
            },
            ayahs: p.ayahs.map {
                CoreMushafAyahRecord(ayahNumber: $0.ayahNumber, surah: $0.surah, numberInSurah: $0.numberInSurah, surahNameAr: $0.surahNameAr, surahNameEn: $0.surahNameEn, page: $0.page, juz: $0.juz, textQpcHafs: $0.textQpcHafs, textNorm: $0.textNorm)
            }
        )
    }
}

extension CoreAyahTafsirRecord {
    static func fromFfi(_ t: AyahTafsirRecord) -> CoreAyahTafsirRecord {
        CoreAyahTafsirRecord(ayahNumber: t.ayahNumber, surah: t.surah, numberInSurah: t.numberInSurah, tafsirMuyassarAr: t.tafsirMuyassarAr, translationEn: t.translationEn)
    }
}

extension CoreAthkarGroupRecord {
    static func fromFfi(_ g: AthkarGroupRecord) -> CoreAthkarGroupRecord {
        CoreAthkarGroupRecord(groupId: g.groupId, nameAr: g.nameAr, nameEn: g.nameEn, icon: g.icon, sortOrder: g.sortOrder, categoryCount: g.categoryCount, itemCount: g.itemCount)
    }
}

extension CoreAthkarItemRecord {
    static func fromFfi(_ i: AthkarItemRecord) -> CoreAthkarItemRecord {
        CoreAthkarItemRecord(itemId: i.itemId, categoryId: i.categoryId, categoryNameAr: i.categoryNameAr, groupId: i.groupId, sortOrder: i.sortOrder, textAr: i.textAr, countTarget: i.countTarget, sourceAr: i.sourceAr, fadlAr: i.fadlAr)
    }
}

extension CoreSearchHitRecord {
    static func fromFfi(_ h: SearchHitRecord) -> CoreSearchHitRecord {
        CoreSearchHitRecord(kind: h.kind, id: h.id, title: h.title, snippet: h.snippet, page: h.page, surah: h.surah, ayah: h.ayah, categoryId: h.categoryId)
    }
}
#endif
