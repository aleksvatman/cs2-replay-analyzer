import XCTest
@testable import CS2Analyzer

final class InventoryItemKindTests: XCTestCase {
    func testKindsByName() {
        let cases: [(String, InventoryItemKind)] = [
            ("AK-47", .primary), ("M4A1-S", .primary), ("AWP", .primary), ("ak47", .primary), ("MP9", .primary),
            ("Glock-18", .pistol), ("USP-S", .pistol), ("Desert Eagle", .pistol), ("R8 Revolver", .pistol),
            ("usp_silencer", .pistol), ("deagle", .pistol), ("CZ75-Auto", .pistol),
            ("knife", .knife), ("knife_t", .knife), ("M9 Bayonet", .knife), ("Bowie Knife", .knife),
            ("Huntsman Knife", .knife),
            ("High Explosive Grenade", .grenade(.he)), ("hegrenade", .grenade(.he)),
            ("Smoke Grenade", .grenade(.smoke)), ("smokegrenade", .grenade(.smoke)),
            ("Flashbang", .grenade(.flash)),
            ("Molotov", .grenade(.fire)), ("Incendiary Grenade", .grenade(.fire)), ("inferno", .grenade(.fire)),
            ("Decoy Grenade", .grenade(.decoy)),
            ("C4 Explosive", .bomb), ("c4", .bomb),
            ("Zeus x27", .equipment),
            ("unknown", .unknown), ("", .unknown),
        ]
        for (name, expected) in cases {
            XCTAssertEqual(InventoryItemKind.kind(ofItemNamed: name), expected, "«\(name)»")
        }
    }

    func testMatchingIgnoresCase() {
        XCTAssertEqual(InventoryItemKind.kind(ofItemNamed: "SMOKE GRENADE"), .grenade(.smoke))
        XCTAssertEqual(InventoryItemKind.kind(ofItemNamed: "glock-18"), .pistol)
    }

    func testSymbolNamePerKind() {
        XCTAssertEqual(InventoryItemKind.primary.symbolName, WeaponNames.Icon.gun.rawValue)
        XCTAssertEqual(InventoryItemKind.pistol.symbolName, WeaponNames.Icon.gun.rawValue)
        XCTAssertEqual(InventoryItemKind.knife.symbolName, WeaponNames.Icon.knife.rawValue)
        XCTAssertEqual(InventoryItemKind.grenade(.flash).symbolName, WeaponNames.Icon.grenade.rawValue)
        XCTAssertEqual(InventoryItemKind.unknown.symbolName, WeaponNames.Icon.unknown.rawValue)
        XCTAssertNotEqual(InventoryItemKind.bomb.symbolName, WeaponNames.Icon.unknown.rawValue)
    }

    /// Реальный словарь предметов подложенного матча: ни один предмет, кроме служебного `unknown`,
    /// не должен остаться неопознанным — иначе в панели он пропадёт или получит значок «?».
    func testEveryItemOfTheSampleMatchIsRecognised() throws {
        let gzipped = try MatchModelTestsHelpers.sampleMirageGzipped()
        let match = try MatchModel.decode(from: gzipped.gunzipped())

        XCTAssertGreaterThan(match.weapons.count, 20)
        for name in match.weapons where name != "unknown" {
            XCTAssertNotEqual(InventoryItemKind.kind(ofItemNamed: name), .unknown, "«\(name)» не опознан")
        }
        // Выборочно с известными ответами.
        XCTAssertEqual(InventoryItemKind.kind(ofItemNamed: "Huntsman Knife"), .knife)
        XCTAssertEqual(InventoryItemKind.kind(ofItemNamed: "Incendiary Grenade"), .grenade(.fire))
    }
}
