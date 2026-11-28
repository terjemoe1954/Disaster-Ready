import CoreText
import PDFKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor
enum PreparednessReportPDF {
    static func render(_ content: PreparednessReportContent, copies: [Data] = []) throws -> Data {
        let bounds = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        let margin: CGFloat = 40
        let width = bounds.width - margin * 2
        var y: CGFloat = 0
        var page = 0
        let result = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            func newPage() {
                context.beginPage()
                page += 1
                y = margin
                ("Disaster Ready · \(page)" as NSString).draw(
                    at: CGPoint(x: margin, y: 805),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: UIColor.darkGray])
            }
            func draw(_ text: String, size: CGFloat = 12, bold: Bool = false, color: UIColor = .black, x: CGFloat = margin, textWidth: CGFloat = width) {
                let paragraph = NSMutableParagraphStyle()
                paragraph.lineSpacing = 3
                let attributed = NSAttributedString(
                    string: text.isEmpty ? "—" : text,
                    attributes: [
                        .font: bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size),
                        .foregroundColor: color, .paragraphStyle: paragraph,
                    ])
                let typesetter = CTTypesetterCreateWithAttributedString(attributed)
                var index = 0
                while index < attributed.length {
                    let count = max(1, CTTypesetterSuggestLineBreak(typesetter, index, Double(textWidth)))
                    let line = CTTypesetterCreateLine(typesetter, CFRange(location: index, length: count))
                    var ascent: CGFloat = 0
                    var descent: CGFloat = 0
                    var leading: CGFloat = 0
                    CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
                    let height = max(size + 5, ascent + descent + leading + 3)
                    if y + height > 780 { newPage() }
                    let cg = context.cgContext
                    cg.saveGState()
                    cg.textMatrix = .identity
                    cg.translateBy(x: x, y: y + ascent)
                    cg.scaleBy(x: 1, y: -1)
                    cg.textPosition = .zero
                    CTLineDraw(line, cg)
                    cg.restoreGState()
                    y += height
                    index += count
                }
                y += 8
            }
            func measuredHeight(_ text: String, size: CGFloat, bold: Bool = false, textWidth: CGFloat = width) -> CGFloat {
                let attributed = NSAttributedString(string: text.isEmpty ? "—" : text, attributes: [.font: bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)])
                let typesetter = CTTypesetterCreateWithAttributedString(attributed)
                var index = 0
                var total: CGFloat = 8
                while index < attributed.length {
                    let count = max(1, CTTypesetterSuggestLineBreak(typesetter, index, Double(textWidth)))
                    let line = CTTypesetterCreateLine(typesetter, CFRange(location: index, length: count))
                    var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
                    CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
                    total += max(size + 5, ascent + descent + leading + 3)
                    index += count
                }
                return total
            }
            newPage()
            draw(content.title, size: 22, bold: true)
            draw(content.scenario, size: 13)
            for section in content.sections {
                let sectionHeight = measuredHeight(section.title, size: 15, bold: true) + section.lines.reduce(0) { $0 + measuredHeight($1, size: 12) } + 8
                let firstPortraitSpace: CGFloat = section.portraits[0] == nil ? 0 : measuredHeight(section.title, size: 15, bold: true) + 100
                if y > 700 || (firstPortraitSpace > 0 && y + firstPortraitSpace > 780) || (section.keepTogether && sectionHeight <= 740 && y + sectionHeight > 780) { newPage() }
                let color: UIColor =
                    switch section.emphasis {
                    case .normal: .black
                    case .essential: UIColor(red: 0.55, green: 0.22, blue: 0, alpha: 1)
                    case .optional: UIColor(red: 0.1, green: 0.3, blue: 0.55, alpha: 1)
                    case .warning: UIColor(red: 0.6, green: 0.12, blue: 0.12, alpha: 1)
                    }
                draw(section.title, size: 15, bold: true, color: color)
                for (index, line) in section.lines.enumerated() {
                    guard let data = section.portraits[index], let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else {
                        draw(line); continue
                    }
                    let photoWidth: CGFloat = 80, photoHeight: CGFloat = 100, gap: CGFloat = 16
                    let textWidth = width - photoWidth - gap
                    let height = max(photoHeight, measuredHeight(line, size: 12, textWidth: textWidth))
                    if y + (height <= 740 ? height : photoHeight) > 780 { newPage() }
                    let start = y, startPage = page
                    let box = CGRect(x: margin, y: start, width: photoWidth, height: photoHeight)
                    UIColor(white: 0.95, alpha: 1).setFill()
                    UIBezierPath(rect: box).fill()
                    let scale = min(photoWidth / image.size.width, photoHeight / image.size.height)
                    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                    image.draw(in: CGRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height))
                    draw(line, x: margin + photoWidth + gap, textWidth: textWidth)
                    if page == startPage { y = max(y, start + photoHeight) }
                    y += 16
                }
                y += 8
            }
            draw(content.footer, size: 10)
        }
        guard !copies.isEmpty else { return result }
        guard let combined = PDFDocument(data: result) else { throw DocumentLibraryError.invalidDocument }
        for data in copies {
            _ = try ProtectedDocumentLibrary.validatedPageCount(data)
            guard let document = PDFDocument(data: data) else { throw DocumentLibraryError.invalidDocument }
            for index in 0..<document.pageCount {
                guard let copy = document.page(at: index)?.copy() as? PDFPage else {
                    throw DocumentLibraryError.invalidDocument
                }
                combined.insert(copy, at: combined.pageCount)
            }
        }
        guard let data = combined.dataRepresentation() else { throw DocumentLibraryError.invalidDocument }
        return data
    }
}

struct ReportPDFView: UIViewRepresentable {
    let data: Data
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.document = PDFDocument(data: data)
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {}
}

struct ReportPDFPreview: View {
    @Environment(\.dismiss) private var dismiss
    let data: Data
    let title: String
    let language: AppLanguage
    @State private var exporting = false
    @State private var error = false
    var body: some View {
        NavigationStack {
            ReportPDFView(data: data).accessibilityIdentifier("reportPreview")
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(ReportText.pick(language, "Close", "Lukk", "ปิด")) { dismiss() }
                    }
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button {
                            exporting = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }.accessibilityLabel(ReportText.pick(language, "Save PDF", "Lagre PDF", "บันทึก PDF"))
                        Button {
                            let controller = UIPrintInteractionController.shared
                            let info = UIPrintInfo(dictionary: nil)
                            info.jobName = title
                            info.outputType = .general
                            controller.printInfo = info
                            controller.printingItem = data
                            controller.present(animated: true) { _, _, printError in
                                if printError != nil { error = true }
                            }
                        } label: {
                            Image(systemName: "printer")
                        }.accessibilityLabel(ReportText.pick(language, "Print", "Skriv ut", "พิมพ์"))
                    }
                }
                .fileExporter(
                    isPresented: $exporting, document: FamilyPlanPDFDocument(data: data), contentType: .pdf,
                    defaultFilename: "Disaster-Ready-rapport"
                ) { result in if case .failure = result { error = true } }
                .alert(
                    ReportText.pick(
                        language, "Could not export or print", "Kunne ikke eksportere eller skrive ut",
                        "ส่งออกหรือพิมพ์ไม่ได้"), isPresented: $error
                ) { Button("OK", role: .cancel) {} }
        }
    }
}
