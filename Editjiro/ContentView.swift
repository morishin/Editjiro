import AppKit
import SwiftUI

// SwiftUI の TextEditor は長文 + 日本語IMEの組み合わせで、高速入力時に変換中テキストの位置が
// ずれる既知の未解決バグがある(Apple Developer Forums 等で "TextEditor bouncing/jumping on
// long text input" として複数報告あり)。外側からの回避策がないため、NSTextView を直接ラップして
// バインディングを自前で制御する。
enum CopyFormat: String {
    static let storageKey = "copyFormat"

    case richText
    case plainText
}

// コピー・カット時に、Markdown をレンダリングした HTML もクリップボードに載せる。
// プレーンテキストには元の Markdown を残すので、HTML 非対応のペースト先では原文のまま貼られる。
final class MarkdownTextView: NSTextView {
    override func copy(_ sender: Any?) {
        let selection = selectedText
        super.copy(sender)
        addRichText(for: selection)
    }

    override func cut(_ sender: Any?) {
        let selection = selectedText
        super.cut(sender)
        addRichText(for: selection)
    }

    @objc func copyAsPlainText(_ sender: Any?) {
        super.copy(sender)
    }

    override func insertTab(_ sender: Any?) {
        insertText("    ", replacementRange: selectedRange())
    }

    private var selectedText: String {
        selectedRanges
            .map { (string as NSString).substring(with: $0.rangeValue) }
            .joined(separator: "\n")
    }

    private func addRichText(for selection: String) {
        let format = UserDefaults.standard.string(forKey: CopyFormat.storageKey)
        guard format != CopyFormat.plainText.rawValue,
              let html = MarkdownHTML.convert(selection) else { return }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(html, forType: .html)
        pasteboard.setString(selection, forType: .string)
    }
}

struct MacTextEditor: NSViewRepresentable {
    @Binding var text: String
    var fontSize: Double

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = MarkdownTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }

        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.appearance = NSAppearance(named: .darkAqua)
        textView.font = .systemFont(ofSize: fontSize)
        textView.textColor = NSColor(named: "EditorTextColor")
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 8, height: 16)
        textView.string = text

        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor(named: "EditorBackgroundColor") ?? .clear
        scrollView.appearance = NSAppearance(named: .darkAqua)

        DispatchQueue.main.async {
            // hiddenTitleBar はアプリ名も隠すので、名前だけ表示し直す
            scrollView.window?.titleVisibility = .visible
            scrollView.window?.makeFirstResponder(textView)
        }

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        // 外部からの text 変更はここでしか反映されない。変換中(marked text)はいじらない。
        if textView.string != text, !textView.hasMarkedText() {
            textView.string = text
        }
        if textView.font?.pointSize != CGFloat(fontSize) {
            textView.font = .systemFont(ofSize: fontSize)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        private let text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text.wrappedValue = textView.string
        }
    }
}

struct CopyFormatMenu: View {
    @AppStorage(CopyFormat.storageKey) private var copyFormat: CopyFormat = .richText

    var body: some View {
        Menu {
            Picker("Copy Format", selection: $copyFormat) {
                Text("Rich Text (Render Markdown)").tag(CopyFormat.richText)
                Text("Plain Text").tag(CopyFormat.plainText)
            }
            .pickerStyle(.inline)
        } label: {
            // plain スタイルのボタンには標準の矢印が出ず、Image を並べても1つしか描画されないので Text にまとめる
            Text("\(Image(systemName: "doc.on.clipboard")) \(Image(systemName: "chevron.down"))")
                .accessibilityLabel("Copy Format")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .foregroundStyle(.secondary)
        .fixedSize()
        .help("Copy Format")
    }
}

struct ContentView: View {
    // @AppStorage を直接バインドすると、TextEditor への書き込み → UserDefaults 変更通知 → 値の読み戻しが
    // 毎キーストローク発生し、その往復の間に次の入力が来ると古い値で上書きされてカーソルが末尾へ飛ぶ。
    // そのため @State で保持し、UserDefaults へは書き込むだけの一方向同期にする。
    @State private var text = UserDefaults.standard.string(forKey: "text") ?? ""
    @AppStorage("fontSize") private var fontSize: Double = 18

    var body: some View {
        // 本文はタイトルバーの下に置き、背景色だけをタイトルバーまで広げる
        GeometryReader { geometry in
            MacTextEditor(text: $text, fontSize: fontSize)
                .background(Color("EditorBackgroundColor"))
                .overlay {
                    titleBarItems(height: geometry.safeAreaInsets.top)
                }
        }
        .preferredColorScheme(.dark)
        .onChange(of: text) { _, newValue in
            UserDefaults.standard.set(newValue, forKey: "text")
        }
    }

    // タイトルバーの右端に置く項目
    private func titleBarItems(height: CGFloat) -> some View {
        HStack {
            Spacer()
            CopyFormatMenu()
        }
        .padding(.trailing, 10)
        .frame(height: height)
        .frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
    }
}

#Preview {
    ContentView()
}
