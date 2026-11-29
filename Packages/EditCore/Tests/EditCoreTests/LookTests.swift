import XCTest

@testable import EditCore

final class LookTests: XCTestCase {
    func testALookStaysOnTheTakeAndComesOff() throws {
        var p = Project(name: "Looks")
        let look = Look(id: "builtin:koda", name: "KODA", intensity: 1.4)
        XCTAssertEqual(look.intensity, 1)
        let source = SourceAsset(
            fileName: "t.mov", duration: MediaTime(seconds: 2), width: 2, height: 2, isTake: true, look: look)
        try AddToBinCommand(sources: [source]).apply(to: &p)
        XCTAssertTrue(p.usesLooks)
        let back = try JSONDecoder().decode(Project.self, from: try JSONEncoder().encode(p))
        XCTAssertEqual(back.sources[0].look, look)
        try SetSourceLookCommand(sourceID: source.id, look: nil).apply(to: &p)
        XCTAssertNil(p.sources[0].look)
        XCTAssertFalse(p.usesLooks)
        let json = String(data: try JSONEncoder().encode(p), encoding: .utf8)!
        XCTAssertFalse(json.contains("\"look\""))
        XCTAssertThrowsError(try SetSourceLookCommand(sourceID: UUID(), look: look).apply(to: &p))
    }

    func testAFlavorMixesASecondLUTAndOlderLooksStillRead() throws {
        let noir = Look(id: "builtin:noir", name: "NOIR")
        let look = Look(
            id: "builtin:koda", name: "KODA", intensity: 0.6,
            flavor: .init(id: "builtin:noir", name: "NOIR", amount: 1.7))
        XCTAssertEqual(look.flavor?.amount, 1)
        XCTAssertEqual(look.title, "KODA + NOIR")
        let back = try JSONDecoder().decode(Look.self, from: try JSONEncoder().encode(look))
        XCTAssertEqual(back, look)

        // A look written before flavors reads with none, and one without a flavor writes none.
        let old = try JSONDecoder().decode(
            Look.self, from: Data(#"{"id":"builtin:koda","name":"KODA","intensity":1}"#.utf8))
        XCTAssertNil(old.flavor)
        XCTAssertFalse(String(data: try JSONEncoder().encode(old), encoding: .utf8)!.contains("flavor"))

        // A new first LUT keeps the levels and the flavor, unless it is the flavor.
        let chrome = look.replacingFirst(with: Look(id: "builtin:chrome", name: "CHROME"))
        XCTAssertEqual(chrome.intensity, 0.6)
        XCTAssertEqual(chrome.flavor?.id, "builtin:noir")
        XCTAssertNil(look.replacingFirst(with: noir).flavor)
    }

    func testTheLeversAreKeptAndOnlyWrittenOffRest() throws {
        var look = Look(id: "builtin:koda", name: "KODA", contrast: 2, clarity: -0.4, modulation: -1)
        XCTAssertEqual(look.contrast, 1)
        XCTAssertEqual(look.modulation, 0)
        look.modulation = 0.3
        let back = try JSONDecoder().decode(Look.self, from: try JSONEncoder().encode(look))
        XCTAssertEqual(back, look)

        let plain = String(data: try JSONEncoder().encode(Look(id: "builtin:koda", name: "KODA")), encoding: .utf8)!
        for key in ["contrast", "clarity", "modulation"] { XCTAssertFalse(plain.contains(key)) }

        // A new LUT keeps the levers; taking the LUT off keeps them too, or leaves nothing.
        XCTAssertEqual(look.replacingFirst(with: Look(id: "builtin:noir", name: "NOIR")).clarity, -0.4)
        let clean = try XCTUnwrap(look.withoutLUT())
        XCTAssertTrue(clean.isClean)
        XCTAssertEqual(clean.modulation, 0.3)
        XCTAssertNil(Look(id: "builtin:koda", name: "KODA").withoutLUT())
    }
}
