import Foundation

public struct ResponsesStream {
    public private(set) var text = ""
    public private(set) var completed = false
    private var eventLines = [String]()
    private var wireLine = Data()
    public init() {}
    public mutating func byte(_ byte: UInt8) throws {
        if byte == 10 {
            if wireLine.last == 13 { wireLine.removeLast() }
            guard let value = String(data: wireLine, encoding: .utf8) else { throw StudioError.message("The tutor returned invalid text encoding.") }
            wireLine.removeAll(keepingCapacity: true)
            try line(value)
        } else {
            guard wireLine.count < 1_500_000 else { throw StudioError.message("The AI response exceeded the safe size limit.") }
            wireLine.append(byte)
        }
    }
    public mutating func line(_ line: String) throws {
        guard line.utf8.count <= 1_500_000 else { throw StudioError.message("The AI response exceeded the safe size limit.") }
        if line.isEmpty { try consume(); return }
        if line.hasPrefix("data:") { eventLines.append(String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)) }
    }
    public mutating func finish() throws -> String {
        if !wireLine.isEmpty { try byte(10) }
        try consume()
        guard completed, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw StudioError.message("The tutor response was interrupted. No incomplete response was saved. Try again.")
        }
        return text
    }
    private mutating func consume() throws {
        guard !eventLines.isEmpty else { return }
        let value = eventLines.joined(separator: "\n"); eventLines.removeAll()
        if value == "[DONE]" { return }
        guard let data = value.data(using: .utf8), let event = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = event["type"] as? String else { throw StudioError.message("The tutor returned an unreadable stream.") }
        if type == "response.output_text.delta", let delta = event["delta"] as? String { text += delta }
        if text.utf8.count > 120_000 { throw StudioError.message("The tutor response was too large to save. Ask for a smaller teaching step.") }
        if type == "response.completed" {
            let response = event["response"] as? [String: Any]
            guard response?["status"] as? String == "completed" else { throw StudioError.message("The tutor did not complete its response.") }
            if text.isEmpty, let output = response?["output"] as? [[String: Any]] {
                text = output.flatMap {($0["content"] as? [[String: Any]]) ?? []}.compactMap {$0["type"] as? String == "output_text" ? $0["text"] as? String : nil}.joined(separator: "\n")
            }
            completed = true
        }
        if text.utf8.count > 120_000 { throw StudioError.message("The tutor response was too large to save. Ask for a smaller teaching step.") }
        if ["error", "response.failed", "response.incomplete"].contains(type) {
            let response = event["response"] as? [String: Any]
            let error = (response?["error"] as? [String: Any]) ?? (event["error"] as? [String: Any]) ?? event
            let code = error["code"] as? String ?? ""
            if code.contains("subscription_sharing") || code.contains("rate_limit") {
                throw StudioError.message("ChatGPT plan usage is unavailable or its limit was reached. Check ChatGPT Settings → Usage. MMI Studio will not switch to paid API usage.")
            }
            throw StudioError.message("ChatGPT could not finish this response. Your saved preparation is safe; try again later.")
        }
    }
}
