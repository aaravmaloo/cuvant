import CoreGraphics
import Foundation
import Testing
@testable import OpenDive

struct ActionTests {
    @Test func everyDeclaredActionCanBeParsed() throws {
        let schema = try #require(ActTool.specification["inputSchema"] as? [String: Any])
        let actions = try #require((schema["properties"] as? [String: [String: Any]])?["actions"])
        let variants = try #require((actions["items"] as? [String: Any])?["anyOf"] as? [[String: Any]])
        let examples: [String: Any] = [
            "x": 1, "y": 2, "to_x": 3, "to_y": 4, "id": 0, "purpose": "p", "text": "t", "keys": "cmd+t",
            "direction": "down", "name": "Safari", "url": "https://example.com", "seconds": 1,
            "width": 100, "height": 50,
        ]
        #expect(variants.count == 15)
        for variant in variants {
            let properties = try #require(variant["properties"] as? [String: [String: Any]])
            var values = examples
            values["type"] = try #require((properties["type"]?["enum"] as? [String])?.first)
            let json = String(decoding: try JSONSerialization.data(withJSONObject: values), as: UTF8.self)
            #expect(throws: Never.self) { try action(json) }
        }
    }

    @Test func rejectsBadArguments() {
        for json in [
            #"{"type":"click","x":1920,"y":5,"purpose":"p"}"#, #"{"type":"click","x":12,"purpose":"p"}"#,
            #"{"type":"format_disk"}"#, #"{"type":"press_keys","keys":"cmd+banana","purpose":"p"}"#,
            #"{"type":"click","x":1,"y":1,"purpose":"p","modifiers":"hyper"}"#,
            #"{"type":"open_url","url":"file:///etc/passwd"}"#, #"{"type":"open_url","url":"shortcuts://run"}"#,
        ] { #expect(throws: OpenDiveError.self) { try action(json) } }
    }

    @Test func mapsScreenshotPixelsOntoEitherDisplay() throws {
        let json = #"{"type":"move","x":960,"y":540}"#
        #expect(try action(json) == .move(CGPoint(x: 1280, y: 720)))
        let second = CGRect(x: -1280, y: 100, width: 1280, height: 832)
        #expect(try action(json, display: second) == .move(CGPoint(x: -640, y: 516)))
    }

    @Test func drawingsAreScaledLikeClicks() throws {
        let circle = try action(#"{"type":"draw_circle","x":960,"y":540,"width":192,"height":108}"#)
        #expect(circle == .draw(.circle(CGRect(x: 1280, y: 720, width: 256, height: 144))))
    }

    @Test func findsTheTopmostWindow() {
        let front = WindowMap.Window(id: 1, owner: 10, bounds: CGRect(x: 0, y: 0, width: 100, height: 100))
        let back = WindowMap.Window(id: 2, owner: 20, bounds: CGRect(x: 50, y: 50, width: 100, height: 100))
        let map = WindowMap(windows: [front, back])
        #expect(map.window(at: CGPoint(x: 60, y: 60)) == front)
        #expect(map.window(at: CGPoint(x: 120, y: 120)) == back)
        #expect(map.window(at: CGPoint(x: 300, y: 300)) == nil)
    }

    @Test func normalizesShortcuts() throws {
        #expect(try KeyCombo("Shift + Command + 4").name == "cmd+shift+4")
        #expect(try KeyCombo("Enter").isReturn)
        #expect(try KeyCombo("cmd++").name == "cmd+shift+=")
        #expect(try KeyCombo("+").name == "shift+=")
        #expect(try KeyCombo("*").name == "shift+8")
        #expect(try KeyCombo("cmd+?").name == "cmd+shift+/")
        #expect(try KeyCombo.modifierFlags("cmd+shift") == [.maskCommand, .maskShift])
        #expect(try KeyCombo.modifierFlags("") == [])
    }

    @Test func findsTheKeyForACharacter() throws {
        for (character, code, flags) in [("1", 18, []), ("*", 28, .maskShift), ("A", 0, .maskShift), ("?", 44, .maskShift),
                                         ("\"", 39, .maskShift), ("~", 50, .maskShift), (" ", 49, [])]
            as [(Character, CGKeyCode, CGEventFlags)] {
            let key = try #require(KeyCombo.key(for: character))
            #expect(key.code == code && key.flags == flags, "\(character)")
        }
        #expect(KeyCombo.key(for: "ö") == nil)
    }

    @Test func detectsOnlyQuickDoubleTaps() {
        var detector = DoubleTapDetector(interval: 1)
        let results = [0.0, 2.0, 2.5].map { detector.tap(at: $0) }
        #expect(results == [false, false, true])
    }

    @Test func neverOpensAnUnrelatedApp() throws {
        let names = ["DaVinci Resolve", "Safari", "Vivaldi", "Microsoft Word", "Microsoft Excel"]
        let catalog = AppCatalog(apps: Dictionary(uniqueKeysWithValues: names.map { ($0, URL(filePath: "/\($0).app")) }))
        #expect(throws: OpenDiveError.self) { try catalog.find("Chrome") }
        #expect(throws: OpenDiveError.self) { try catalog.find("Microsoft") }
        #expect(throws: OpenDiveError.self) { try catalog.find("") }
        #expect(try catalog.find("davinci").lastPathComponent == "DaVinci Resolve.app")
        #expect(try catalog.find("safari.app").lastPathComponent == "Safari.app")
    }
}
