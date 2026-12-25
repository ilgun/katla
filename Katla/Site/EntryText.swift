import Foundation
import Kanna

/// Renders an entry's HTML as text with links.
enum EntryText {
    static func render(_ content: any Kanna.XMLElement) -> AttributedString {
        var writer = Writer()
        writer.walk(content, link: nil)
        return writer.finished
    }

    private struct Writer {
        private var output = AttributedString()
        private var lastCharacter: Character = "\n"

        mutating func walk(_ node: any Kanna.XMLElement, link: URL?) {
            for child in node.xpath("node()") {
                switch child.tagName {
                case "text": append(child.text ?? "", link: link)
                case "br": appendBreak()
                case "a": walk(child, link: Self.destination(of: child) ?? link)
                case "script", "style", "template", "comment": break
                default: walk(child, link: link)
                }
            }
        }

        var finished: AttributedString {
            var result = output
            while let last = result.characters.last, last.isWhitespace {
                result.characters.removeLast()
            }
            return result
        }

        private mutating func append(_ text: String, link: URL?) {
            var collapsed = ""
            for character in text {
                if character.isWhitespace {
                    if lastCharacter.isWhitespace { continue }
                    collapsed.append(" ")
                    lastCharacter = " "
                } else {
                    collapsed.append(character)
                    lastCharacter = character
                }
            }
            guard !collapsed.isEmpty else { return }
            var piece = AttributedString(collapsed)
            piece.link = link
            output += piece
        }

        private mutating func appendBreak() {
            guard !output.characters.isEmpty else { return }
            output += AttributedString("\n")
            lastCharacter = "\n"
        }

        /// Only web links; anything else ("javascript:", "tel:") stays plain text.
        private static func destination(of link: any Kanna.XMLElement) -> URL? {
            guard let href = link["href"],
                  let url = URL(string: href, relativeTo: SitePath.origin)?.absoluteURL,
                  url.scheme == "https" || url.scheme == "http"
            else { return nil }
            return url
        }
    }
}
