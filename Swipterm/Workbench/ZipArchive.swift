import Compression
import Foundation

enum ZipArchiveError: LocalizedError {
    case invalidArchive
    case zip64Unsupported
    case encryptedEntry(String)
    case unsupportedMethod(Int, String)
    case unsafePath(String)
    case tooLarge
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidArchive:
            return WorkbenchSettings.localizedText("ZIPファイルとして読み取れませんでした。", "Could not read this file as a ZIP archive.")
        case .zip64Unsupported:
            return WorkbenchSettings.localizedText("Zip64形式のアーカイブには対応していません。", "Zip64 archives are not supported.")
        case let .encryptedEntry(name):
            return WorkbenchSettings.localizedText("暗号化された項目は展開できません: \(name)", "Encrypted entries cannot be extracted: \(name)")
        case let .unsupportedMethod(method, name):
            return WorkbenchSettings.localizedText("未対応の圧縮方式 (\(method)) です: \(name)", "Unsupported compression method (\(method)): \(name)")
        case let .unsafePath(name):
            return WorkbenchSettings.localizedText("安全でないパスを含む項目を拒否しました: \(name)", "Rejected an entry with an unsafe path: \(name)")
        case .tooLarge:
            return WorkbenchSettings.localizedText("4GBを超えるファイルはZIPにできません。", "Files over 4 GB cannot be zipped.")
        case let .writeFailed(message):
            return message
        }
    }
}

// 最小限のZIP読み書き。書き込みは無圧縮 (stored)、読み込みは stored / deflate 対応。
enum ZipArchive {
    private struct Entry {
        var name: String
        var isDirectory: Bool
        var method: UInt16
        var crc: UInt32
        var compressedSize: UInt32
        var uncompressedSize: UInt32
        var localHeaderOffset: UInt32
        var externalAttributes: UInt32
        var dosTime: UInt16
        var dosDate: UInt16
    }

    // MARK: - 書き込み

    // items の各項目を、その名前をルートとして格納する。
    static func write(items: [URL], to destination: URL) throws {
        var entries: [(url: URL, name: String, isDirectory: Bool)] = []
        for item in items {
            try collect(item, name: item.lastPathComponent, into: &entries)
        }
        guard entries.count <= 0xFFFF else { throw ZipArchiveError.tooLarge }

        FileManager.default.createFile(atPath: destination.path, contents: nil)
        guard let handle = try? FileHandle(forWritingTo: destination) else {
            throw ZipArchiveError.writeFailed(destination.lastPathComponent)
        }
        defer { try? handle.close() }

        var offset: UInt64 = 0
        var central = Data()
        func emit(_ data: Data) throws {
            do {
                try handle.write(contentsOf: data)
            } catch {
                throw ZipArchiveError.writeFailed(error.localizedDescription)
            }
            offset += UInt64(data.count)
        }

        for entry in entries {
            guard offset <= 0xFFFF_FFFF else { throw ZipArchiveError.tooLarge }
            let localOffset = UInt32(offset)
            let nameData = Data(entry.name.utf8)
            let modified = (try? entry.url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            let (dosTime, dosDate) = dosDateTime(modified)
            var crc: UInt32 = 0
            var size: UInt64 = 0
            if !entry.isDirectory {
                let values = try? entry.url.resourceValues(forKeys: [.fileSizeKey])
                size = UInt64(values?.fileSize ?? 0)
                guard size <= 0xFFFF_FFFF else { throw ZipArchiveError.tooLarge }
                crc = try crc32(ofFileAt: entry.url)
            }

            var local = Data()
            local.appendLE(UInt32(0x0403_4B50))
            local.appendLE(UInt16(20))
            local.appendLE(UInt16(0x0800)) // UTF-8
            local.appendLE(UInt16(0)) // stored
            local.appendLE(dosTime)
            local.appendLE(dosDate)
            local.appendLE(crc)
            local.appendLE(UInt32(size))
            local.appendLE(UInt32(size))
            local.appendLE(UInt16(nameData.count))
            local.appendLE(UInt16(0))
            local.append(nameData)
            try emit(local)

            if !entry.isDirectory {
                guard let reader = try? FileHandle(forReadingFrom: entry.url) else {
                    throw ZipArchiveError.writeFailed(entry.name)
                }
                while true {
                    let chunk: Data?
                    do {
                        chunk = try reader.read(upToCount: 1 << 20)
                    } catch {
                        try? reader.close()
                        throw ZipArchiveError.writeFailed(error.localizedDescription)
                    }
                    guard let chunk, !chunk.isEmpty else { break }
                    try emit(chunk)
                }
                try? reader.close()
            }

            let externalAttributes: UInt32 = entry.isDirectory
                ? (0o040_755 << 16) | 0x10
                : (0o100_644 << 16)
            central.appendLE(UInt32(0x0201_4B50))
            central.appendLE(UInt16((3 << 8) | 20)) // Unix, version 2.0
            central.appendLE(UInt16(20))
            central.appendLE(UInt16(0x0800))
            central.appendLE(UInt16(0))
            central.appendLE(dosTime)
            central.appendLE(dosDate)
            central.appendLE(crc)
            central.appendLE(UInt32(size))
            central.appendLE(UInt32(size))
            central.appendLE(UInt16(nameData.count))
            central.appendLE(UInt16(0)) // extra
            central.appendLE(UInt16(0)) // comment
            central.appendLE(UInt16(0)) // disk
            central.appendLE(UInt16(0)) // internal attributes
            central.appendLE(externalAttributes)
            central.appendLE(localOffset)
            central.append(nameData)
        }

        guard offset <= 0xFFFF_FFFF else { throw ZipArchiveError.tooLarge }
        let centralOffset = UInt32(offset)
        try emit(central)
        var end = Data()
        end.appendLE(UInt32(0x0605_4B50))
        end.appendLE(UInt16(0))
        end.appendLE(UInt16(0))
        end.appendLE(UInt16(entries.count))
        end.appendLE(UInt16(entries.count))
        end.appendLE(UInt32(central.count))
        end.appendLE(centralOffset)
        end.appendLE(UInt16(0))
        try emit(end)
    }

    private static func collect(
        _ url: URL,
        name: String,
        into entries: inout [(url: URL, name: String, isDirectory: Bool)]
    ) throws {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        let isDirectory = values?.isDirectory == true && values?.isSymbolicLink != true
        if isDirectory {
            entries.append((url, name + "/", true))
            let children = (try? FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: nil, options: []
            )) ?? []
            for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                try collect(child, name: name + "/" + child.lastPathComponent, into: &entries)
            }
        } else {
            entries.append((url, name, false))
        }
    }

    // MARK: - 読み込み

    // 展開したファイル数を返す。
    @discardableResult
    static func extract(archive: URL, to outputDirectory: URL) throws -> Int {
        let data: Data
        do {
            data = try Data(contentsOf: archive, options: [.mappedIfSafe])
        } catch {
            throw ZipArchiveError.invalidArchive
        }
        let entries = try readCentralDirectory(data)
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let rootPath = outputDirectory.standardizedFileURL.path
        var extracted = 0

        for entry in entries {
            let components = entry.name.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
            guard !components.isEmpty,
                  !entry.name.hasPrefix("/"),
                  !components.contains("..")
            else {
                throw ZipArchiveError.unsafePath(entry.name)
            }
            var destination = outputDirectory
            for component in components {
                destination.appendPathComponent(component)
            }
            guard destination.standardizedFileURL.path.hasPrefix(rootPath + "/") else {
                throw ZipArchiveError.unsafePath(entry.name)
            }

            // シンボリックリンクは展開しない
            let unixMode = entry.externalAttributes >> 16
            if unixMode & 0o170_000 == 0o120_000 { continue }

            if entry.isDirectory {
                try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
                continue
            }

            let payload = try entryData(data, entry: entry)
            try FileManager.default.createDirectory(
                at: destination.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            do {
                try payload.write(to: destination, options: [.atomic])
            } catch {
                throw ZipArchiveError.writeFailed(error.localizedDescription)
            }
            if let date = date(dosTime: entry.dosTime, dosDate: entry.dosDate) {
                try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: destination.path)
            }
            extracted += 1
        }
        return extracted
    }

    private static func readCentralDirectory(_ data: Data) throws -> [Entry] {
        guard data.count >= 22 else { throw ZipArchiveError.invalidArchive }
        let tailCount = min(data.count, 65_557)
        let tail = [UInt8](data.suffix(tailCount))
        var endIndex: Int?
        var index = tail.count - 22
        while index >= 0 {
            if readLE32(tail, index) == 0x0605_4B50 {
                let commentLength = Int(readLE16(tail, index + 20))
                if index + 22 + commentLength == tail.count {
                    endIndex = index
                    break
                }
            }
            index -= 1
        }
        guard let endIndex else { throw ZipArchiveError.invalidArchive }
        let totalEntries = readLE16(tail, endIndex + 10)
        let centralSize = readLE32(tail, endIndex + 12)
        let centralOffset = readLE32(tail, endIndex + 16)
        if totalEntries == 0xFFFF || centralSize == 0xFFFF_FFFF || centralOffset == 0xFFFF_FFFF {
            throw ZipArchiveError.zip64Unsupported
        }
        let start = Int(centralOffset)
        let end = start + Int(centralSize)
        guard start >= 0, end <= data.count else { throw ZipArchiveError.invalidArchive }
        let central = [UInt8](data[start ..< end])

        var entries: [Entry] = []
        var cursor = 0
        for _ in 0 ..< Int(totalEntries) {
            guard cursor + 46 <= central.count,
                  readLE32(central, cursor) == 0x0201_4B50
            else { throw ZipArchiveError.invalidArchive }
            let flags = readLE16(central, cursor + 8)
            let method = readLE16(central, cursor + 10)
            let dosTime = readLE16(central, cursor + 12)
            let dosDate = readLE16(central, cursor + 14)
            let crc = readLE32(central, cursor + 16)
            let compressedSize = readLE32(central, cursor + 20)
            let uncompressedSize = readLE32(central, cursor + 24)
            let nameLength = Int(readLE16(central, cursor + 28))
            let extraLength = Int(readLE16(central, cursor + 30))
            let commentLength = Int(readLE16(central, cursor + 32))
            let externalAttributes = readLE32(central, cursor + 38)
            let localOffset = readLE32(central, cursor + 42)
            let nameStart = cursor + 46
            let nameEnd = nameStart + nameLength
            guard nameEnd + extraLength + commentLength <= central.count else {
                throw ZipArchiveError.invalidArchive
            }
            let nameBytes = Array(central[nameStart ..< nameEnd])
            let name = String(bytes: nameBytes, encoding: .utf8)
                ?? String(bytes: nameBytes, encoding: .shiftJIS)
                ?? ""
            if compressedSize == 0xFFFF_FFFF || uncompressedSize == 0xFFFF_FFFF || localOffset == 0xFFFF_FFFF {
                throw ZipArchiveError.zip64Unsupported
            }
            if flags & 0x0001 != 0 {
                throw ZipArchiveError.encryptedEntry(name)
            }
            let unixMode = externalAttributes >> 16
            let isDirectory = name.hasSuffix("/") || unixMode & 0o170_000 == 0o040_000
            entries.append(Entry(
                name: name,
                isDirectory: isDirectory,
                method: method,
                crc: crc,
                compressedSize: compressedSize,
                uncompressedSize: uncompressedSize,
                localHeaderOffset: localOffset,
                externalAttributes: externalAttributes,
                dosTime: dosTime,
                dosDate: dosDate
            ))
            cursor = nameEnd + extraLength + commentLength
        }
        return entries
    }

    private static func entryData(_ data: Data, entry: Entry) throws -> Data {
        let offset = Int(entry.localHeaderOffset)
        guard offset + 30 <= data.count else { throw ZipArchiveError.invalidArchive }
        let header = [UInt8](data[offset ..< offset + 30])
        guard readLE32(header, 0) == 0x0403_4B50 else { throw ZipArchiveError.invalidArchive }
        let nameLength = Int(readLE16(header, 26))
        let extraLength = Int(readLE16(header, 28))
        let dataStart = offset + 30 + nameLength + extraLength
        let dataEnd = dataStart + Int(entry.compressedSize)
        guard dataStart >= 0, dataEnd <= data.count else { throw ZipArchiveError.invalidArchive }
        let compressed = data.subdata(in: dataStart ..< dataEnd)

        switch entry.method {
        case 0:
            return compressed
        case 8:
            if entry.uncompressedSize == 0 { return Data() }
            var output = [UInt8](repeating: 0, count: Int(entry.uncompressedSize))
            let written = compressed.withUnsafeBytes { source -> Int in
                guard let base = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(
                    &output, output.count, base, compressed.count, nil, COMPRESSION_ZLIB
                )
            }
            guard written == output.count else { throw ZipArchiveError.invalidArchive }
            return Data(output)
        default:
            throw ZipArchiveError.unsupportedMethod(Int(entry.method), entry.name)
        }
    }

    // MARK: - 補助

    private static func readLE16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readLE32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    private static func dosDateTime(_ date: Date) -> (UInt16, UInt16) {
        let parts = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: date
        )
        let year = max(1980, min(2107, parts.year ?? 1980))
        let dosDate = UInt16(((year - 1980) << 9) | ((parts.month ?? 1) << 5) | (parts.day ?? 1))
        let dosTime = UInt16(((parts.hour ?? 0) << 11) | ((parts.minute ?? 0) << 5) | ((parts.second ?? 0) / 2))
        return (dosTime, dosDate)
    }

    private static func date(dosTime: UInt16, dosDate: UInt16) -> Date? {
        guard dosDate != 0 else { return nil }
        var parts = DateComponents()
        parts.year = Int(dosDate >> 9) + 1980
        parts.month = Int((dosDate >> 5) & 0xF)
        parts.day = Int(dosDate & 0x1F)
        parts.hour = Int(dosTime >> 11)
        parts.minute = Int((dosTime >> 5) & 0x3F)
        parts.second = Int(dosTime & 0x1F) * 2
        return Calendar.current.date(from: parts)
    }

    private static let crcTable: [UInt32] = (0 ..< 256).map { value in
        var crc = UInt32(value)
        for _ in 0 ..< 8 {
            crc = (crc & 1) != 0 ? (0xEDB8_8320 ^ (crc >> 1)) : (crc >> 1)
        }
        return crc
    }

    private static func crc32(ofFileAt url: URL) throws -> UInt32 {
        guard let reader = try? FileHandle(forReadingFrom: url) else {
            throw ZipArchiveError.writeFailed(url.lastPathComponent)
        }
        defer { try? reader.close() }
        var crc: UInt32 = 0xFFFF_FFFF
        while true {
            let chunk: Data?
            do {
                chunk = try reader.read(upToCount: 1 << 20)
            } catch {
                throw ZipArchiveError.writeFailed(error.localizedDescription)
            }
            guard let chunk, !chunk.isEmpty else { break }
            for byte in chunk {
                crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
            }
        }
        return crc ^ 0xFFFF_FFFF
    }
}

private extension Data {
    mutating func appendLE(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
    }

    mutating func appendLE(_ value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }
}