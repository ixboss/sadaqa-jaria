// ============================================================================
// V2OfflineCityCatalogData.swift — Bundled offline city table (zero network,
// zero CLGeocoder): all 27 Egyptian governorate capitals + major Egyptian
// cities (incl. Zagazig / الزقازيق), MENA & global cities. AR + EN names, lat,
// lon, IANA timezone, default calculation method.
// ============================================================================

import Foundation

extension V2OfflineCityCatalog {
    public static let cities: [V2OfflineCity] = [
        // Egypt & North Africa
        cairo,
        V2OfflineCity(id: "eg-alexandria", nameAr: "الإسكندرية", nameEn: "Alexandria", countryEn: "Egypt", lat: 31.2001, lng: 29.9187, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-giza", nameAr: "الجيزة", nameEn: "Giza", countryEn: "Egypt", lat: 30.0131, lng: 31.2089, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-luxor", nameAr: "الأقصر", nameEn: "Luxor", countryEn: "Egypt", lat: 25.6872, lng: 32.6396, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-aswan", nameAr: "أسوان", nameEn: "Aswan", countryEn: "Egypt", lat: 24.0889, lng: 32.8998, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "ma-casablanca", nameAr: "الدار البيضاء", nameEn: "Casablanca", countryEn: "Morocco", lat: 33.5731, lng: -7.5898, timezoneId: "Africa/Casablanca", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "dz-algiers", nameAr: "الجزائر", nameEn: "Algiers", countryEn: "Algeria", lat: 36.7538, lng: 3.0588, timezoneId: "Africa/Algiers", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "tn-tunis", nameAr: "تونس", nameEn: "Tunis", countryEn: "Tunisia", lat: 36.8065, lng: 10.1815, timezoneId: "Africa/Tunis", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "sd-khartoum", nameAr: "الخرطوم", nameEn: "Khartoum", countryEn: "Sudan", lat: 15.5007, lng: 32.5599, timezoneId: "Africa/Khartoum", defaultMethod: .egyptian),
        // Gulf & Levant
        makkah,
        V2OfflineCity(id: "sa-madinah", nameAr: "المدينة المنورة", nameEn: "Madinah", countryEn: "Saudi Arabia", lat: 24.4672, lng: 39.6111, timezoneId: "Asia/Riyadh", defaultMethod: .ummAlQura),
        V2OfflineCity(id: "sa-riyadh", nameAr: "الرياض", nameEn: "Riyadh", countryEn: "Saudi Arabia", lat: 24.7136, lng: 46.6753, timezoneId: "Asia/Riyadh", defaultMethod: .ummAlQura),
        V2OfflineCity(id: "sa-jeddah", nameAr: "جدة", nameEn: "Jeddah", countryEn: "Saudi Arabia", lat: 21.4858, lng: 39.1925, timezoneId: "Asia/Riyadh", defaultMethod: .ummAlQura),
        V2OfflineCity(id: "ae-dubai", nameAr: "دبي", nameEn: "Dubai", countryEn: "UAE", lat: 25.2048, lng: 55.2708, timezoneId: "Asia/Dubai", defaultMethod: .dubai),
        V2OfflineCity(id: "ae-abudhabi", nameAr: "أبوظبي", nameEn: "Abu Dhabi", countryEn: "UAE", lat: 24.4539, lng: 54.3773, timezoneId: "Asia/Dubai", defaultMethod: .dubai),
        V2OfflineCity(id: "qa-doha", nameAr: "الدوحة", nameEn: "Doha", countryEn: "Qatar", lat: 25.2854, lng: 51.5310, timezoneId: "Asia/Qatar", defaultMethod: .qatar),
        V2OfflineCity(id: "kw-kuwait", nameAr: "الكويت", nameEn: "Kuwait City", countryEn: "Kuwait", lat: 29.3759, lng: 47.9774, timezoneId: "Asia/Kuwait", defaultMethod: .kuwait),
        V2OfflineCity(id: "om-muscat", nameAr: "مسقط", nameEn: "Muscat", countryEn: "Oman", lat: 23.5880, lng: 58.3829, timezoneId: "Asia/Muscat", defaultMethod: .dubai),
        V2OfflineCity(id: "jo-amman", nameAr: "عمّان", nameEn: "Amman", countryEn: "Jordan", lat: 31.9454, lng: 35.9284, timezoneId: "Asia/Amman", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "ps-jerusalem", nameAr: "القدس", nameEn: "Jerusalem", countryEn: "Palestine", lat: 31.7683, lng: 35.2137, timezoneId: "Asia/Jerusalem", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "lb-beirut", nameAr: "بيروت", nameEn: "Beirut", countryEn: "Lebanon", lat: 33.8938, lng: 35.5018, timezoneId: "Asia/Beirut", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "iq-baghdad", nameAr: "بغداد", nameEn: "Baghdad", countryEn: "Iraq", lat: 33.3152, lng: 44.3661, timezoneId: "Asia/Baghdad", defaultMethod: .muslimWorldLeague),
        // Turkey, South & Southeast Asia
        V2OfflineCity(id: "tr-istanbul", nameAr: "إسطنبول", nameEn: "Istanbul", countryEn: "Turkey", lat: 41.0082, lng: 28.9784, timezoneId: "Europe/Istanbul", defaultMethod: .turkey),
        V2OfflineCity(id: "pk-karachi", nameAr: "كراتشي", nameEn: "Karachi", countryEn: "Pakistan", lat: 24.8607, lng: 67.0011, timezoneId: "Asia/Karachi", defaultMethod: .karachi, defaultMadhab: .hanafi),
        V2OfflineCity(id: "pk-lahore", nameAr: "لاهور", nameEn: "Lahore", countryEn: "Pakistan", lat: 31.5204, lng: 74.3587, timezoneId: "Asia/Karachi", defaultMethod: .karachi, defaultMadhab: .hanafi),
        V2OfflineCity(id: "my-kualalumpur", nameAr: "كوالالمبور", nameEn: "Kuala Lumpur", countryEn: "Malaysia", lat: 3.1390, lng: 101.6869, timezoneId: "Asia/Kuala_Lumpur", defaultMethod: .singapore),
        V2OfflineCity(id: "id-jakarta", nameAr: "جاكرتا", nameEn: "Jakarta", countryEn: "Indonesia", lat: -6.2088, lng: 106.8456, timezoneId: "Asia/Jakarta", defaultMethod: .singapore),
        // Europe, Americas, Oceania
        V2OfflineCity(id: "gb-london", nameAr: "لندن", nameEn: "London", countryEn: "United Kingdom", lat: 51.5072, lng: -0.1276, timezoneId: "Europe/London", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "fr-paris", nameAr: "باريس", nameEn: "Paris", countryEn: "France", lat: 48.8566, lng: 2.3522, timezoneId: "Europe/Paris", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "de-berlin", nameAr: "برلين", nameEn: "Berlin", countryEn: "Germany", lat: 52.5200, lng: 13.4050, timezoneId: "Europe/Berlin", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "us-newyork", nameAr: "نيويورك", nameEn: "New York", countryEn: "United States", lat: 40.7128, lng: -74.0060, timezoneId: "America/New_York", defaultMethod: .northAmerica),
        V2OfflineCity(id: "us-chicago", nameAr: "شيكاغو", nameEn: "Chicago", countryEn: "United States", lat: 41.8781, lng: -87.6298, timezoneId: "America/Chicago", defaultMethod: .northAmerica),
        V2OfflineCity(id: "us-losangeles", nameAr: "لوس أنجلوس", nameEn: "Los Angeles", countryEn: "United States", lat: 34.0522, lng: -118.2437, timezoneId: "America/Los_Angeles", defaultMethod: .northAmerica),
        V2OfflineCity(id: "ca-toronto", nameAr: "تورونتو", nameEn: "Toronto", countryEn: "Canada", lat: 43.6532, lng: -79.3832, timezoneId: "America/Toronto", defaultMethod: .northAmerica),
        V2OfflineCity(id: "au-sydney", nameAr: "سيدني", nameEn: "Sydney", countryEn: "Australia", lat: -33.8688, lng: 151.2093, timezoneId: "Australia/Sydney", defaultMethod: .muslimWorldLeague),
        // Egyptian governorate capitals & major cities
        V2OfflineCity(id: "eg-zagazig", nameAr: "الزقازيق", nameEn: "Zagazig", countryEn: "Egypt", lat: 30.5877, lng: 31.502, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-mansoura", nameAr: "المنصورة", nameEn: "Mansoura", countryEn: "Egypt", lat: 31.0409, lng: 31.3785, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-tanta", nameAr: "طنطا", nameEn: "Tanta", countryEn: "Egypt", lat: 30.7865, lng: 31.0004, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-portsaid", nameAr: "بورسعيد", nameEn: "Port Said", countryEn: "Egypt", lat: 31.2653, lng: 32.3019, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-suez", nameAr: "السويس", nameEn: "Suez", countryEn: "Egypt", lat: 29.9668, lng: 32.5498, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-ismailia", nameAr: "الإسماعيلية", nameEn: "Ismailia", countryEn: "Egypt", lat: 30.5965, lng: 32.2715, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-damietta", nameAr: "دمياط", nameEn: "Damietta", countryEn: "Egypt", lat: 31.4165, lng: 31.8133, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-kafrelsheikh", nameAr: "كفر الشيخ", nameEn: "Kafr El-Sheikh", countryEn: "Egypt", lat: 31.1107, lng: 30.9388, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-damanhur", nameAr: "دمنهور", nameEn: "Damanhur", countryEn: "Egypt", lat: 31.0341, lng: 30.4682, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-benha", nameAr: "بنها", nameEn: "Benha", countryEn: "Egypt", lat: 30.466, lng: 31.1848, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-shibinelkom", nameAr: "شبين الكوم", nameEn: "Shibin El-Kom", countryEn: "Egypt", lat: 30.5594, lng: 31.0119, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-fayoum", nameAr: "الفيوم", nameEn: "Fayoum", countryEn: "Egypt", lat: 29.3084, lng: 30.8428, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-benisuef", nameAr: "بني سويف", nameEn: "Beni Suef", countryEn: "Egypt", lat: 29.0661, lng: 31.0994, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-minya", nameAr: "المنيا", nameEn: "Minya", countryEn: "Egypt", lat: 28.1099, lng: 30.7503, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-asyut", nameAr: "أسيوط", nameEn: "Asyut", countryEn: "Egypt", lat: 27.1783, lng: 31.1859, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-sohag", nameAr: "سوهاج", nameEn: "Sohag", countryEn: "Egypt", lat: 26.5591, lng: 31.6948, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-qena", nameAr: "قنا", nameEn: "Qena", countryEn: "Egypt", lat: 26.1551, lng: 32.716, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-hurghada", nameAr: "الغردقة", nameEn: "Hurghada", countryEn: "Egypt", lat: 27.2579, lng: 33.8116, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-sharm", nameAr: "شرم الشيخ", nameEn: "Sharm El-Sheikh", countryEn: "Egypt", lat: 27.9158, lng: 34.33, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-eltor", nameAr: "الطور", nameEn: "El Tor", countryEn: "Egypt", lat: 28.2417, lng: 33.6222, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-marsamatruh", nameAr: "مرسى مطروح", nameEn: "Marsa Matruh", countryEn: "Egypt", lat: 31.3543, lng: 27.2373, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-arish", nameAr: "العريش", nameEn: "Arish", countryEn: "Egypt", lat: 31.1316, lng: 33.7984, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-kharga", nameAr: "الخارجة", nameEn: "Kharga", countryEn: "Egypt", lat: 25.439, lng: 30.5586, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-tenthramadan", nameAr: "العاشر من رمضان", nameEn: "10th of Ramadan", countryEn: "Egypt", lat: 30.2965, lng: 31.7449, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-sixthoctober", nameAr: "السادس من أكتوبر", nameEn: "6th of October", countryEn: "Egypt", lat: 29.9285, lng: 30.9188, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        // Additional MENA & global cities
        V2OfflineCity(id: "ma-rabat", nameAr: "الرباط", nameEn: "Rabat", countryEn: "Morocco", lat: 34.0209, lng: -6.8416, timezoneId: "Africa/Casablanca", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "ly-tripoli", nameAr: "طرابلس", nameEn: "Tripoli", countryEn: "Libya", lat: 32.8872, lng: 13.1913, timezoneId: "Africa/Tripoli", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "sy-damascus", nameAr: "دمشق", nameEn: "Damascus", countryEn: "Syria", lat: 33.5138, lng: 36.2765, timezoneId: "Asia/Damascus", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "ye-sanaa", nameAr: "صنعاء", nameEn: "Sanaa", countryEn: "Yemen", lat: 15.3694, lng: 44.191, timezoneId: "Asia/Aden", defaultMethod: .ummAlQura),
        V2OfflineCity(id: "bh-manama", nameAr: "المنامة", nameEn: "Manama", countryEn: "Bahrain", lat: 26.2285, lng: 50.586, timezoneId: "Asia/Bahrain", defaultMethod: .kuwait),
        V2OfflineCity(id: "bd-dhaka", nameAr: "دكا", nameEn: "Dhaka", countryEn: "Bangladesh", lat: 23.8103, lng: 90.4125, timezoneId: "Asia/Dhaka", defaultMethod: .karachi),
        V2OfflineCity(id: "sg-singapore", nameAr: "سنغافورة", nameEn: "Singapore", countryEn: "Singapore", lat: 1.3521, lng: 103.8198, timezoneId: "Asia/Singapore", defaultMethod: .singapore),
        V2OfflineCity(id: "tr-ankara", nameAr: "أنقرة", nameEn: "Ankara", countryEn: "Turkey", lat: 39.9334, lng: 32.8597, timezoneId: "Europe/Istanbul", defaultMethod: .turkey)
    ]

    /// Alternate transliterations accepted by manual city search.
    static let searchAliases: [String: [String]] = [
        "eg-zagazig": ["Zaqaziq", "al-Zaqaziq", "Zagazig City", "Zaqazig"],
        "eg-portsaid": ["Bur Said"],
        "eg-ismailia": ["Ismailiyya"],
        "eg-sixthoctober": ["October City", "6 October"],
        "eg-tenthramadan": ["10 Ramadan"]
    ]
}
