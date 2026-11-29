import Foundation

/// What the user typed in a Claude Code `user` record. Sent as plain text, the message's content is a string; sent
/// with images or pasted files, it is a list of parts, and the prompt is its first `text` part with user-authored text.
/// Meta records (`isMeta: true`), tool results, and CLI-injected markup (such as `<local-command-caveat>`) are skipped.
enum ClaudeUserPromptText {
    static func text(ofRecord record: [String: Any]) -> String? {
        guard record["type"] as? String == "user",
              record["isMeta"] as? Bool != true,
              let message = record["message"] as? [String: Any] else { return nil }
        let rawText: String?
        if let text = message["content"] as? String {
            rawText = text
        } else if let parts = message["content"] as? [[String: Any]] {
            rawText = parts.first {
                $0["type"] as? String == "text"
                    && !ConversationMetadata.cleanTitle($0["text"] as? String, fallback: "").isEmpty
            }?["text"] as? String
        } else {
            rawText = nil
        }
        guard let rawText,
              !ConversationMetadata.cleanTitle(rawText, fallback: "").isEmpty else { return nil }
        return rawText
    }
}
