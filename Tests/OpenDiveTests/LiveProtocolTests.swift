import Foundation
import Testing
@testable import OpenDive

struct LiveProtocolTests {
    @Test func oneMessageCanCarrySeveralEvents() {
        let json = """
        {"serverContent":{"interrupted":true,"turnComplete":true,"outputTranscription":{"text":"Hi"},
         "modelTurn":{"parts":[{"inlineData":{"mimeType":"audio/pcm;rate=24000","data":"AQID"}}]}}}
        """
        #expect(LiveProtocol.events(from: Data(json.utf8))
            == [.interrupted, .modelTranscript("Hi"), .turnComplete])
    }

    @Test func parsesToolCallsAndIgnoresUnknownMessages() {
        let json = #"{"toolCall":{"functionCalls":[{"id":"1","name":"use_computer","args":{"request":"hi"}}]}}"#
        #expect(LiveProtocol.events(from: Data(json.utf8))
            == [.toolCalls([ToolCall(id: "1", name: "use_computer", arguments: ["request": "hi"])])])
        #expect(LiveProtocol.events(from: Data(#"{"usageMetadata":{}}"#.utf8)).isEmpty)
        #expect(LiveProtocol.events(from: Data("not json".utf8)).isEmpty)
    }

    @Test func parsesDotEnv() {
        let values = AppEnvironment.parseDotEnv("# note\nGEMINI_API_KEY=\"a=b\"\n\n OTHER = x \n")
        #expect(values == ["GEMINI_API_KEY": "a=b", "OTHER": "x"])
    }
}
