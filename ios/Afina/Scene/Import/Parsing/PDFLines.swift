//
//  PDFLines.swift
//  Afina
//
//  Turns a PDF page into lines of text.
//
//  `PDFPage.string` returns one paragraph per *text run*, which splits a table
//  row into its columns and puts the columns of one row on separate lines
//  (`17.11.2026 06:58 Перевод СБП ` / `+2 178 005,34 2 178 005,34`). A statement
//  is a table, so the columns of one visual line have to be joined again:
//  the line selections keep the geometry, and segments of a page that share
//  their vertical position belong to the same row.
//

import Foundation
import PDFKit

/// A piece of a page: some text at a known place.
struct PDFTextSegment: Equatable {
    var page: Int
    /// distance from the bottom of the page, PDF coordinates
    var minY: Double
    /// distance from the left edge of the page
    var minX: Double
    var text: String
}

enum PDFLines {
    /// the text of the PDF at `url`, one string per visual line, in reading order
    static func lines(at url: URL) throws -> [String] {
        guard let document = PDFDocument(url: url) else {
            throw StatementImportError.unreadableFile
        }
        return join(segments(in: document))
    }

    /// the lines of a document which is already open (used by the tests)
    static func join(_ segments: [PDFTextSegment]) -> [String] {
        var lines = [String]()
        // segments arrive page by page, top to bottom; a row is a group of
        // segments of one page sharing their vertical position
        var currentPage = Int.min
        var currentY = Double.nan
        var buffer = [PDFTextSegment]()

        func flush() {
            guard !buffer.isEmpty else { return }
            let text = buffer
                .sorted { $0.minX < $1.minX }
                .map(\.text)
                .joined(separator: " ")
                .replacingOccurrences(of: "\u{00a0}", with: " ")
                .split(whereSeparator: \.isWhitespace)
                .joined(separator: " ")
            if !text.isEmpty {
                lines.append(text)
            }
            buffer.removeAll()
        }

        for segment in segments.sorted(by: { lhs, rhs in
            if lhs.page != rhs.page { return lhs.page < rhs.page }
            if lhs.minY != rhs.minY { return lhs.minY > rhs.minY }
            return lhs.minX < rhs.minX
        }) {
            // the tolerance covers the baseline jitter of one visual row
            let sameLine = segment.page == currentPage && abs(segment.minY - currentY) < 3
            if !sameLine {
                flush()
                currentPage = segment.page
                currentY = segment.minY
            }
            buffer.append(segment)
        }
        flush()
        return lines
    }

    /// every text segment of every page, in the order the PDF reports them
    static func segments(in document: PDFDocument) -> [PDFTextSegment] {
        var result = [PDFTextSegment]()
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            guard let selection = page.selection(for: page.bounds(for: .mediaBox)) else { continue }
            for line in selection.selectionsByLine() {
                let bounds = line.bounds(for: page)
                guard let text = line.string, !text.isEmpty else { continue }
                result.append(PDFTextSegment(
                    page: index,
                    minY: Double(bounds.minY),
                    minX: Double(bounds.minX),
                    text: text.replacingOccurrences(of: "\n", with: " ")
                ))
            }
        }
        return result
    }
}