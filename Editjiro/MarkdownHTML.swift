import Foundation

// Markdown を、リッチテキストとしてペーストするための HTML に変換する。
enum MarkdownHTML {
    private typealias Block = PresentationIntent.IntentType

    // Markdown の記法が含まれないテキストは nil を返す(プレーンテキストのままコピーする)。
    static func convert(_ markdown: String) -> String? {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .full)
        guard let parsed = try? AttributedString(markdown: normalizeListIndentation(markdown), options: options),
              parsed.runs.contains(where: isFormatted) else { return nil }

        var html = ""
        var openBlocks: [Block] = [] // 外側のブロックが先頭

        for run in parsed.runs {
            // components は内側のブロックが先頭なので逆順にする
            let blocks = Array((run.presentationIntent?.components ?? []).reversed())
            let common = zip(openBlocks, blocks).prefix { $0.identity == $1.identity }.count
            html += closingTags(openBlocks, from: common)
            for index in common..<blocks.count {
                if !isListItemParagraph(blocks, at: index) {
                    html += openingTag(blocks[index])
                } else if !html.hasSuffix("<li>") {
                    html += "<br>"
                }
            }
            openBlocks = blocks
            html += inlineHTML(run, text: String(parsed[run.range].characters), in: blocks)
        }
        html += closingTags(openBlocks, from: 0)

        return "<meta charset=\"utf-8\">" + html
    }

    // CommonMark では子のリストを親の本文の開始位置まで字下げする必要があり、"1. " の下は半角スペース3個になる。
    // 2個でもネストするように、親より2個以上深いリスト項目は字下げを補ってからパースする。
    private static func normalizeListIndentation(_ markdown: String) -> String {
        // 親の項目の「元の字下げ」と「補正後の本文の開始位置」
        var parents: [(indent: Int, contentColumn: Int)] = []
        var isInCodeFence = false

        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let line = String(line)
            let indent = line.prefix { $0 == " " }.count
            let body = line.dropFirst(indent)

            if body.hasPrefix("```") || body.hasPrefix("~~~") {
                isInCodeFence.toggle()
                return line
            }
            // 空行ではリストは終わらない
            if isInCodeFence || body.allSatisfy(\.isWhitespace) { return line }

            // "- - -" のような区切り線はリスト項目ではない
            guard body.wholeMatch(of: /([-*_] *){3,}/) == nil,
                  let item = body.prefixMatch(of: /([-*+]|[0-9]{1,9}[.)])( +|$)/) else {
                parents.removeAll { $0.indent >= indent }
                return line
            }

            parents.removeAll { indent < $0.indent + 2 }
            // 親がなく4個以上字下げされた行はコードブロックなので触らない
            if parents.isEmpty, indent >= 4 { return line }

            let newIndent = parents.last?.contentColumn ?? indent
            parents.append((indent, newIndent + item.output.0.count))
            return String(repeating: " ", count: newIndent) + body
        }
        return lines.joined(separator: "\n")
    }

    // リスト内の <p> はペースト先で余分な空行になるので出力しない
    private static func isListItemParagraph(_ blocks: [Block], at index: Int) -> Bool {
        guard index > 0, blocks[index].kind == .paragraph,
              case .listItem = blocks[index - 1].kind else { return false }
        return true
    }

    private static func closingTags(_ blocks: [Block], from start: Int) -> String {
        (start..<blocks.count).reversed()
            .filter { !isListItemParagraph(blocks, at: $0) }
            .map { closingTag(blocks[$0]) }
            .joined()
    }

    private static func isFormatted(_ run: AttributedString.Runs.Run) -> Bool {
        let hasBlockSyntax = run.presentationIntent?.components.contains { $0.kind != .paragraph } ?? false
        let inlineSyntax: InlinePresentationIntent = [.emphasized, .stronglyEmphasized, .code, .strikethrough]
        let hasInlineSyntax = !(run.inlinePresentationIntent ?? []).isDisjoint(with: inlineSyntax)
        return hasBlockSyntax || hasInlineSyntax || run.link != nil || run.imageURL != nil
    }

    private static func inlineHTML(_ run: AttributedString.Runs.Run, text: String, in blocks: [Block]) -> String {
        if blocks.contains(where: { $0.kind == .thematicBreak }) { return "" }
        if blocks.contains(where: { if case .codeBlock = $0.kind { true } else { false } }) {
            return escape(text.hasSuffix("\n") ? String(text.dropLast()) : text)
        }

        let intent = run.inlinePresentationIntent ?? []
        // メモとして書いた改行がそのまま残るように、soft break も改行として扱う
        if intent.contains(.softBreak) || intent.contains(.lineBreak) { return "<br>" }

        var html = escape(text).replacingOccurrences(of: "\n", with: "<br>")
        if intent.contains(.code) { html = "<code>\(html)</code>" }
        if intent.contains(.strikethrough) { html = "<s>\(html)</s>" }
        if intent.contains(.emphasized) { html = "<i>\(html)</i>" }
        if intent.contains(.stronglyEmphasized) { html = "<b>\(html)</b>" }
        if let url = run.link ?? run.imageURL {
            html = "<a href=\"\(escape(url.absoluteString))\">\(html)</a>"
        }
        return html
    }

    private static func openingTag(_ block: Block) -> String {
        switch block.kind {
        case .paragraph: "<p>"
        // 見出しに対応していないペースト先でも目立つように太字にする
        case .header(let level): "<h\(level)><b>"
        case .orderedList: "<ol>"
        case .unorderedList: "<ul>"
        case .listItem: "<li>"
        case .codeBlock: "<pre><code>"
        case .blockQuote: "<blockquote>"
        case .thematicBreak: "<hr>"
        case .table: "<table border=\"1\">"
        case .tableHeaderRow, .tableRow: "<tr>"
        case .tableCell: "<td>"
        @unknown default: ""
        }
    }

    private static func closingTag(_ block: Block) -> String {
        switch block.kind {
        case .paragraph: "</p>"
        case .header(let level): "</b></h\(level)>"
        case .orderedList: "</ol>"
        case .unorderedList: "</ul>"
        case .listItem: "</li>"
        case .codeBlock: "</code></pre>"
        case .blockQuote: "</blockquote>"
        case .thematicBreak: ""
        case .table: "</table>"
        case .tableHeaderRow, .tableRow: "</tr>"
        case .tableCell: "</td>"
        @unknown default: ""
        }
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
