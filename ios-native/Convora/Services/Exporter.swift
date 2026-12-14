import Foundation
import UIKit
import CoreText

/// What goes into an export.
enum ExportContent: String, CaseIterable, Identifiable {
    case summary, transcript, both
    var id: String { rawValue }
}

/// The file an export is written as.
enum ExportFormat: String, CaseIterable, Identifiable {
    case pdf, word, text
    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .pdf: "pdf"
        case .word: "docx"
        case .text: "txt"
        }
    }

    var titleKey: String {
        switch self {
        case .pdf: "formatPdf"
        case .word: "formatWord"
        case .text: "formatText"
        }
    }
}

/// One piece of an exported document.
enum ExportBlock: Equatable {
    case heading(String)
    case paragraph(String)
    case bullet(String)
    case todo(String, done: Bool)

    var text: String {
        switch self {
        case .heading(let t), .paragraph(let t), .bullet(let t), .todo(let t, _): t
        }
    }
}

/// A recording laid out for export, before it's a PDF, Word or text file.
/// The same layout as the Android app's `buildExportDocument`.
struct ExportDocument: Equatable {
    var title: String
    /// The date and length, under the title.
    var subtitle: String
    var blocks: [ExportBlock]

    init(title: String, subtitle: String, blocks: [ExportBlock]) {
        self.title = title
        self.subtitle = subtitle
        self.blocks = blocks
    }

    init(_ recording: Recording, content: ExportContent, subtitle: String) {
        var blocks: [ExportBlock] = []
        if content != .transcript, let summary = recording.summary {
            if content == .both { blocks.append(.heading(tr("summary"))) }
            let overview = summary.overview.trimmingCharacters(in: .whitespacesAndNewlines)
            if !overview.isEmpty { blocks.append(.paragraph(overview)) }
            if !summary.keyPoints.isEmpty {
                blocks.append(.heading(tr("keyPoints")))
                blocks += summary.keyPoints.map { .bullet($0) }
            }
            if !summary.actionItems.isEmpty {
                blocks.append(.heading(tr("todosTitle")))
                blocks += summary.actionItems.map { .todo($0.text, done: $0.done) }
            }
        }
        let transcript = (recording.transcript ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if content != .summary, !transcript.isEmpty {
            blocks.append(.heading(tr("transcript")))
            for line in transcript.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { blocks.append(.paragraph(trimmed)) }
            }
        }
        self.init(title: recording.displayName, subtitle: subtitle, blocks: blocks)
    }
}

/// Builds export files: the Android app's PDF, Word and text exports.
enum Exporter {
    /// Whether [text] reads right to left: its first letter is Arabic
    /// script (Urdu or Arabic).
    static func isRightToLeft(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0600...0x06FF, 0x0750...0x077F, 0x08A0...0x08FF, 0xFB50...0xFDFF, 0xFE70...0xFEFF:
                return true
            case 0x41...0x5A, 0x61...0x7A:
                return false
            default:
                continue
            }
        }
        return false
    }

    /// A name the file systems on both ends accept, from [name].
    static func fileName(_ name: String, _ format: ExportFormat) -> String {
        var safe = name.unicodeScalars.map { c -> String in
            if c.value < 0x20 || "\\/:*?\"<>|".unicodeScalars.contains(c) { return " " }
            return String(c)
        }.joined()
        safe = safe.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if safe.count > 60 {
            safe = String(safe.prefix(60)).trimmingCharacters(in: .whitespaces)
        }
        return "\(safe.isEmpty ? "Convora" : safe).\(format.fileExtension)"
    }

    /// The document as plain text.
    static func text(_ doc: ExportDocument) -> String {
        var out = "\(doc.title)\n\(doc.subtitle)\n"
        for block in doc.blocks {
            switch block {
            case .heading(let t): out += "\n\(t.uppercased())\n"
            case .paragraph(let t): out += "\n\(t)\n"
            case .bullet(let t): out += "• \(t)\n"
            case .todo(let t, let done): out += "\(done ? "☑" : "☐") \(t)\n"
            }
        }
        return out
    }

    /// The file's bytes in [format].
    static func data(_ doc: ExportDocument, _ format: ExportFormat) -> Data {
        switch format {
        case .pdf: pdf(doc)
        case .word: docx(doc)
        case .text: Data(text(doc).utf8)
        }
    }

    /// Writes the export to a fresh temporary file for the share sheet.
    /// Only the latest export is kept.
    static func write(_ doc: ExportDocument, _ format: ExportFormat) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "exports")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: fileName(doc.title, format))
        try data(doc, format).write(to: url, options: .atomic)
        return url
    }

    // MARK: Word

    private static func xml(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// The document as a Word (.docx) file.
    static func docx(_ doc: ExportDocument) -> Data {
        func para(_ text: String, size: Int = 22, bold: Bool = false, color: String? = nil, after: Int = 120, prefix: String = "") -> String {
            let rtl = isRightToLeft(text)
            var run = "<w:rPr>"
            if bold { run += "<w:b/><w:bCs/>" }
            if let color { run += "<w:color w:val=\"\(color)\"/>" }
            run += "<w:sz w:val=\"\(size)\"/><w:szCs w:val=\"\(size)\"/>"
            if rtl { run += "<w:rtl/>" }
            run += "</w:rPr>"
            return "<w:p><w:pPr>\(rtl ? "<w:bidi/>" : "")<w:spacing w:after=\"\(after)\"/></w:pPr>"
                + "<w:r>\(run)<w:t xml:space=\"preserve\">\(xml(prefix + text))</w:t></w:r></w:p>"
        }
        var body = para(doc.title, size: 36, bold: true, color: "2F5D4E", after: 60)
            + para(doc.subtitle, size: 20, color: "6B6B6B", after: 240)
        for block in doc.blocks {
            switch block {
            case .heading(let t): body += para(t, size: 26, bold: true, after: 80)
            case .paragraph(let t): body += para(t)
            case .bullet(let t): body += para(t, after: 60, prefix: "• ")
            case .todo(let t, let done): body += para(t, after: 60, prefix: done ? "☑ " : "☐ ")
            }
        }
        let ns = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
        let document = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
            + "<w:document xmlns:w=\"\(ns)\"><w:body>\(body)"
            + "<w:sectPr><w:pgSz w:w=\"11906\" w:h=\"16838\"/>"
            + "<w:pgMar w:top=\"1134\" w:right=\"1134\" w:bottom=\"1134\" w:left=\"1134\" w:header=\"0\" w:footer=\"0\" w:gutter=\"0\"/></w:sectPr>"
            + "</w:body></w:document>"
        let types = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
            + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
            + "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
            + "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
            + "<Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/>"
            + "</Types>"
        let rels = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
            + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
            + "<Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/>"
            + "</Relationships>"
        return Zip.archive([
            ("[Content_Types].xml", Data(types.utf8)),
            ("_rels/.rels", Data(rels.utf8)),
            ("word/document.xml", Data(document.utf8)),
        ])
    }

    // MARK: PDF

    /// The document as an A4 PDF, Outfit for Latin text and Noto Naskh
    /// Arabic for Urdu and Arabic, each paragraph in its own direction.
    static func pdf(_ doc: ExportDocument) -> Data {
        let brand = UIColor(red: 0x2F / 255, green: 0x5D / 255, blue: 0x4E / 255, alpha: 1)
        let muted = UIColor(white: 0x6B / 255, alpha: 1)
        let text = NSMutableAttributedString()

        func line(_ s: String, size: CGFloat = 11, bold: Bool = false, color: UIColor = .black, after: CGFloat = 6, before: CGFloat = 0, marker: String? = nil) {
            let rtl = isRightToLeft(s)
            let name = rtl
                ? (bold ? "NotoNaskhArabic-Bold" : "NotoNaskhArabic-Regular")
                : (bold ? "OutfitThin-SemiBold" : "OutfitThin-Regular")
            let font = UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
            let style = NSMutableParagraphStyle()
            style.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
            style.alignment = rtl ? .right : .left
            style.paragraphSpacing = after
            style.paragraphSpacingBefore = before
            style.lineSpacing = rtl ? 4 : 2
            if marker != nil {
                // The marker hangs; wrapped lines line up with the text.
                style.headIndent = 16
                style.tabStops = [NSTextTab(textAlignment: rtl ? .right : .left, location: 16)]
            }
            let body = marker.map { "\($0)\t\(s)" } ?? s
            text.append(NSAttributedString(string: body + "\n", attributes: [
                .font: font, .foregroundColor: color, .paragraphStyle: style,
            ]))
        }

        line(doc.title, size: 20, bold: true, color: brand, after: 2)
        line(doc.subtitle, size: 10, color: muted, after: 14)
        for block in doc.blocks {
            switch block {
            case .heading(let t): line(t, size: 13, bold: true, color: brand, before: 8)
            case .paragraph(let t): line(t)
            case .bullet(let t): line(t, after: 3, marker: "•")
            case .todo(let t, let done): line(t, color: done ? muted : .black, after: 3, marker: done ? "x" : "–")
            }
        }

        let page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        let margin: CGFloat = 48
        let frameRect = page.insetBy(dx: margin, dy: margin)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: doc.title, kCGPDFContextCreator as String: "Convora"]
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        return UIGraphicsPDFRenderer(bounds: page, format: format).pdfData { context in
            var start = 0
            repeat {
                context.beginPage()
                let cg = context.cgContext
                cg.saveGState()
                // Core Text draws with the origin at the bottom left.
                cg.translateBy(x: 0, y: page.height)
                cg.scaleBy(x: 1, y: -1)
                let path = CGPath(rect: CGRect(x: frameRect.minX, y: margin, width: frameRect.width, height: frameRect.height), transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0), path, nil)
                CTFrameDraw(frame, cg)
                cg.restoreGState()
                let shown = CTFrameGetVisibleStringRange(frame).length
                if shown == 0 { break }
                start += shown
            } while start < text.length
        }
    }
}

/// A minimal zip writer: files stored as they are, which every Word
/// reader opens.
enum Zip {
    static func archive(_ files: [(name: String, data: Data)]) -> Data {
        var out = Data()
        var central = Data()
        for (name, data) in files {
            let nameData = Data(name.utf8)
            let crc = crc32(data)
            let offset = UInt32(out.count)
            // Local file header.
            out.le32(0x04034B50); out.le16(20); out.le16(0x0800); out.le16(0)
            out.le16(0); out.le16(0x21) // 00:00, 1980-01-01
            out.le32(crc); out.le32(UInt32(data.count)); out.le32(UInt32(data.count))
            out.le16(UInt16(nameData.count)); out.le16(0)
            out.append(nameData); out.append(data)
            // Central directory entry.
            central.le32(0x02014B50); central.le16(20); central.le16(20); central.le16(0x0800); central.le16(0)
            central.le16(0); central.le16(0x21)
            central.le32(crc); central.le32(UInt32(data.count)); central.le32(UInt32(data.count))
            central.le16(UInt16(nameData.count)); central.le16(0); central.le16(0)
            central.le16(0); central.le16(0); central.le32(0); central.le32(offset)
            central.append(nameData)
        }
        let centralOffset = UInt32(out.count)
        out.append(central)
        out.le32(0x06054B50); out.le16(0); out.le16(0)
        out.le16(UInt16(files.count)); out.le16(UInt16(files.count))
        out.le32(UInt32(central.count)); out.le32(centralOffset); out.le16(0)
        return out
    }

    private static let table: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for byte in data { c = table[Int((c ^ UInt32(byte)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }
}

private extension Data {
    mutating func le16(_ v: UInt16) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    mutating func le32(_ v: UInt32) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
}
