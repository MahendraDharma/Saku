import Foundation
import Testing
@testable import SakuCore

// Profil sintetis: plist karangan diapit byte acak (meniru bungkus CMS). Tanpa sertifikat/UDID asli.

private let jakarta = TimeZone(identifier: "Asia/Jakarta")!

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
    let c = DateComponents(timeZone: jakarta, year: y, month: m, day: d, hour: h, minute: min)
    return Calendar(identifier: .gregorian).date(from: c)!
}

private var calendar: Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = jakarta
    return cal
}

private func blob(_ plist: [String: Any]) throws -> Data {
    let xml = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    var data = Data([0x30, 0x82, 0x1F, 0x3C, 0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02])
    data.append(xml)
    data.append(Data([0xA0, 0x82, 0x0D, 0x00, 0x30, 0x82, 0x04, 0x34, 0x00, 0xFF]))
    return data
}

@Suite struct ProvisioningProfileTests {
    @Test func parsesExpiryAndMetadata() throws {
        let expiry = date(2026, 12, 15, 10, 30)
        let data = try blob([
            "ExpirationDate": expiry,
            "CreationDate": date(2026, 12, 8, 10, 30),
            "Name": "iOS Team Provisioning Profile: com.example.app",
            "TeamName": "Contoh Tim",
            "ProvisionedDevices": ["00000000-0000000000000000"],
        ])
        let info = try #require(ProvisioningProfile.parse(data))
        #expect(info.expirationDate == expiry)
        #expect(info.creationDate == date(2026, 12, 8, 10, 30))
        #expect(info.name == "iOS Team Provisioning Profile: com.example.app")
        #expect(info.teamName == "Contoh Tim")
    }

    @Test func metadataOptional() throws {
        let info = try #require(ProvisioningProfile.parse(try blob(["ExpirationDate": date(2027, 1, 1, 0)])))
        #expect(info.name == nil && info.teamName == nil && info.creationDate == nil)
    }

    @Test func rejectsNonProfiles() throws {
        #expect(ProvisioningProfile.parse(Data()) == nil)
        #expect(ProvisioningProfile.parse(Data([0x00, 0x01, 0x02])) == nil)
        #expect(ProvisioningProfile.parse(Data("<?xml version=\"1.0\"?> tanpa penutup".utf8)) == nil)
        #expect(ProvisioningProfile.parse(try blob(["Name": "tanpa tanggal"])) == nil)
        #expect(ProvisioningProfile.parse(try blob(["ExpirationDate": "bukan tanggal"])) == nil)
    }
}

@Suite struct InstallExpiryTests {
    let expiry = date(2026, 12, 15, 10, 30)

    @Test func urgencyLevels() {
        #expect(InstallExpiry.urgency(expiry: expiry, now: date(2026, 12, 12, 10, 0)) == .none)
        #expect(InstallExpiry.urgency(expiry: expiry, now: date(2026, 12, 13, 10, 30)) == .soon)
        #expect(InstallExpiry.urgency(expiry: expiry, now: date(2026, 12, 15, 4, 29)) == .soon)
        #expect(InstallExpiry.urgency(expiry: expiry, now: date(2026, 12, 15, 4, 30)) == .critical)
        #expect(InstallExpiry.urgency(expiry: expiry, now: expiry) == .expired)
    }

    @Test func fullSchedule() {
        let r = InstallExpiry.reminders(expiry: expiry, now: date(2026, 12, 8, 12), calendar: calendar)
        #expect(r.map(\.slot) == ["h2", "h1", "3h"])
        #expect(r.map(\.fireDate) == [date(2026, 12, 13, 9), date(2026, 12, 14, 9), date(2026, 12, 15, 7, 30)])
        #expect(r.map(\.daysBefore) == [2, 1, nil])
    }

    @Test func skipsPastReminders() {
        let r = InstallExpiry.reminders(expiry: expiry, now: date(2026, 12, 14, 9, 0), calendar: calendar)
        #expect(r.map(\.slot) == ["3h"])
        #expect(InstallExpiry.reminders(expiry: expiry, now: date(2026, 12, 15, 8), calendar: calendar).isEmpty)
        #expect(InstallExpiry.reminders(expiry: expiry, now: date(2026, 12, 20, 8), calendar: calendar).isEmpty)
    }

    @Test func earlyMorningExpiryKeepsOrderAndLimit() {
        // Habis pukul 02.00: "3 jam sebelum" = 23.00 malam sebelumnya, setelah H-1 09.00.
        let early = date(2026, 12, 15, 2)
        let r = InstallExpiry.reminders(expiry: early, now: date(2026, 12, 1, 0), calendar: calendar)
        #expect(r.map(\.slot) == ["h2", "h1", "3h"])
        #expect(r.last?.fireDate == date(2026, 12, 14, 23))
        #expect(r.count <= 3)
    }

    @Test func identifierUsesUTCStamp() {
        // 10.30 WIB = 03.30 UTC.
        #expect(InstallExpiry.identifier(expiry: expiry, slot: "h1") == "app-expiry-202612150330-h1")
        #expect(InstallExpiry.identifier(expiry: expiry, slot: "3h").hasPrefix(InstallExpiry.identifierPrefix))
    }

    @Test func indonesianTexts() {
        #expect(InstallExpiry.dateText(expiry, timeZone: jakarta) == "Selasa, 15 Des 2026 pukul 10.30")
        #expect(InstallExpiry.remainingText(expiry: expiry, now: date(2026, 12, 13, 7, 30)) == "2 hari 3 jam")
        #expect(InstallExpiry.remainingText(expiry: expiry, now: date(2026, 12, 15, 5, 20)) == "5 jam 10 menit")
        #expect(InstallExpiry.remainingText(expiry: expiry, now: date(2026, 12, 15, 10, 18)) == "12 menit")
        #expect(InstallExpiry.remainingText(expiry: expiry, now: expiry) == "sudah habis")
    }
}
