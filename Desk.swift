import SwiftUI
import AppKit

struct Desk: View {
    @ObservedObject var guardApp: Guard
    @State private var draft = ""
    @State private var attachment: URL?
    @State private var copied = false

    private var link: URL? {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.contains(where: { $0.isWhitespace }), let url = URL(string: text),
              ["https", "http"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
        return url
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 5) {
                    Text(guardApp.status).font(.system(size: 17, weight: .semibold))
                    Text(guardApp.instruction).foregroundStyle(.secondary)
                }
                Spacer()
            }
            HStack(spacing: 10) {
                Button(action: guardApp.prepare) {
                    Label("准备使用 Skydive", systemImage: "eye.slash").frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).tint(Color(red: 0.02, green: 0.46, blue: 0.44))
                Button(action: guardApp.chat) {
                    Label("切到微信…", systemImage: "bubble.left").frame(maxWidth: .infinity)
                }
            }.controlSize(.large).disabled(guardApp.switching)
            Divider()
            HStack {
                Text("草稿与分享").font(.headline)
                Spacer()
                Button("清空") { draft = ""; attachment = nil; copied = false }
                    .buttonStyle(.link).disabled(draft.isEmpty && attachment == nil)
            }
            Text("可让 Skydive 在这里起草。文字可复制，链接和文件可分享到微信。")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $draft)
                    .font(.system(size: 14)).scrollContentBackground(.hidden)
                    .accessibilityLabel("消息草稿或网页链接")
                    .onChange(of: draft) { copied = false }
                if draft.isEmpty {
                    Text("输入消息，或粘贴一条完整的网页链接").foregroundStyle(.tertiary)
                        .padding(.leading, 5).padding(.top, 1).allowsHitTesting(false)
                }
            }.frame(height: 100).padding(10)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(.quaternary))
            HStack {
                Button {
                    NSPasteboard.general.clearContents()
                    copied = NSPasteboard.general.setString(draft, forType: .string)
                } label: {
                    Label(copied ? "已复制" : "复制文字", systemImage: copied ? "checkmark" : "doc.on.doc")
                }.disabled(draft.isEmpty)
                if let link {
                    ShareLink(item: link) { Label("分享链接", systemImage: "square.and.arrow.up") }
                }
                Spacer()
                Button {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = false
                    panel.allowsMultipleSelection = false
                    panel.prompt = "选择"
                    if panel.runModal() == .OK { attachment = panel.url }
                } label: {
                    Label("选择文件…", systemImage: "paperclip")
                }
            }
            if let attachment {
                HStack {
                    Text(attachment.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    ShareLink(item: attachment) { Label("分享文件", systemImage: "square.and.arrow.up") }
                    Button { self.attachment = nil } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("移除文件")
                }.padding(9).background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 9))
            }
            Divider()
            Label("隐藏窗口只能减少同屏机会。请自行核对分享对象和内容，分享后清空草稿。", systemImage: "info.circle")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(22).frame(width: 490).fixedSize(horizontal: false, vertical: true)
    }
}
