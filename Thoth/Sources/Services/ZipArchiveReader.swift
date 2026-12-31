//
//  ZipArchiveReader.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Compression
import Foundation
import zlib

/// ZIP の中身を**ディスクに展開せずに**読む。
///
/// 1Password の書き出しファイル（.1pux）は、平文の秘密が入った ZIP である。`unzip` などで展開すると
/// 平文のファイルが一時フォルダに残りうるため、必要な項目だけをメモリ上で取り出す。
/// 対応するのは無圧縮と Deflate だけで、暗号化・分割された ZIP は受け付けない。
struct ZipArchiveReader {

    enum ZipError: Error, Equatable {
        /// ZIP として読めない（壊れている、または途中で切れている）
        case malformed
        /// 対応していない圧縮方式・暗号化
        case unsupported
    }

    struct Entry: Equatable {
        let path: String
        let compressedSize: Int
        let uncompressedSize: Int
        fileprivate let method: UInt16
        fileprivate let flags: UInt16
        fileprivate let crc: UInt32
        fileprivate let headerOffset: Int
    }

    private enum Signature {
        static let localHeader: UInt32      = 0x0403_4b50
        static let centralHeader: UInt32    = 0x0201_4b50
        static let endOfDirectory: UInt32   = 0x0605_4b50
        static let zip64End: UInt32         = 0x0606_4b50
        static let zip64Locator: UInt32     = 0x0706_4b50
    }

    /// Deflate が縮められる限界（約 1032 倍）。これを超える大きさを名乗る項目は、
    /// 小さなファイルで大量のメモリを使わせるためのものとみなして開かない
    private static let maximumRatio = 1_040

    let entries: [Entry]
    private let data: Data

    static func isArchive(_ data: Data) -> Bool {
        return data.starts(with: [0x50, 0x4b, 0x03, 0x04])
    }

    init(data source: Data) throws {
        // スライスを渡されても、0 起点の位置で読めるようにする
        data = source.startIndex == 0 ? source : Data(source)
        entries = try Self.readDirectory(data)
    }

    // MARK: - Read

    /// 項目の中身を取り出し、チェックサムが合うことを確かめてから返す
    /// - Parameter maximumSize: 展開後の大きさの上限。超える項目は、展開せずに断る
    func read(_ entry: Entry, maximumSize: Int = .max) throws -> Data {
        guard entry.uncompressedSize <= maximumSize else { throw ZipError.malformed }
        // bit0 は暗号化
        guard entry.flags & 1 == 0 else { throw ZipError.unsupported }
        guard try data.uint32(at: entry.headerOffset) == Signature.localHeader else { throw ZipError.malformed }
        let nameLength = Int(try data.uint16(at: entry.headerOffset + 26))
        let extraLength = Int(try data.uint16(at: entry.headerOffset + 28))
        let body = try data.slice(at: entry.headerOffset + 30 + nameLength + extraLength, count: entry.compressedSize)

        let content: Data
        switch entry.method {
        case 0:
            guard entry.compressedSize == entry.uncompressedSize else { throw ZipError.malformed }
            content = Data(body)
        case 8:
            content = try Self.inflate(body, size: entry.uncompressedSize)
        default:
            throw ZipError.unsupported
        }
        guard Self.checksum(content) == entry.crc else { throw ZipError.malformed }
        return content
    }

    private static func inflate(_ body: Data, size: Int) throws -> Data {
        guard size > 0 else { return Data() }
        guard !body.isEmpty, size / maximumRatio <= body.count else { throw ZipError.malformed }
        var output = Data(count: size)
        let written = output.withUnsafeMutableBytes { destination -> Int in
            body.withUnsafeBytes { source -> Int in
                guard let destinationBase = destination.bindMemory(to: UInt8.self).baseAddress,
                      let sourceBase = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                // COMPRESSION_ZLIB はヘッダーの無い Deflate そのもの（ZIP と同じ）
                return compression_decode_buffer(destinationBase, size, sourceBase, body.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written == size else { throw ZipError.malformed }
        return output
    }

    private static func checksum(_ content: Data) -> UInt32 {
        return content.withUnsafeBytes { buffer in
            UInt32(truncatingIfNeeded: crc32_z(0, buffer.bindMemory(to: UInt8.self).baseAddress, buffer.count))
        }
    }

    // MARK: - Central Directory

    private static func readDirectory(_ data: Data) throws -> [Entry] {
        let end = try endOfDirectoryOffset(data)
        var count = Int(try data.uint16(at: end + 10))
        var offset = Int(try data.uint32(at: end + 16))
        // 収まらない値は、手前にある ZIP64 の記録に書かれている
        if count == 0xffff || offset == 0xffff_ffff {
            guard try data.uint32(at: end - 20) == Signature.zip64Locator else { throw ZipError.malformed }
            let record = try data.int(at: end - 12)
            guard try data.uint32(at: record) == Signature.zip64End else { throw ZipError.malformed }
            count = try data.int(at: record + 32)
            offset = try data.int(at: record + 48)
        }

        var entries: [Entry] = []
        for _ in 0..<count {
            guard try data.uint32(at: offset) == Signature.centralHeader else { throw ZipError.malformed }
            let nameLength = Int(try data.uint16(at: offset + 28))
            let extraLength = Int(try data.uint16(at: offset + 30))
            let commentLength = Int(try data.uint16(at: offset + 32))
            let name = try data.slice(at: offset + 46, count: nameLength)
            let extra = try data.slice(at: offset + 46 + nameLength, count: extraLength)
            var sizes = [Int(try data.uint32(at: offset + 24)), Int(try data.uint32(at: offset + 20)),
                         Int(try data.uint32(at: offset + 42))]
            try expandZip64(&sizes, extra: Data(extra))
            entries.append(Entry(path: String(bytes: name, encoding: .utf8) ?? String(bytes: name, encoding: .isoLatin1) ?? "",
                                 compressedSize: sizes[1], uncompressedSize: sizes[0],
                                 method: try data.uint16(at: offset + 10), flags: try data.uint16(at: offset + 8),
                                 crc: try data.uint32(at: offset + 16), headerOffset: sizes[2]))
            offset += 46 + nameLength + extraLength + commentLength
        }
        return entries
    }

    /// 32 ビットに収まらなかった値だけが、追加の欄に「展開後・圧縮後・位置」の順で並んでいる
    private static func expandZip64(_ sizes: inout [Int], extra: Data) throws {
        guard sizes.contains(0xffff_ffff) else { return }
        var position = 0
        while position + 4 <= extra.count {
            let identifier = try extra.uint16(at: position)
            let length = Int(try extra.uint16(at: position + 2))
            position += 4
            guard identifier == 1 else { position += length; continue }
            for index in sizes.indices where sizes[index] == 0xffff_ffff {
                sizes[index] = try extra.int(at: position)
                position += 8
            }
            return
        }
        throw ZipError.malformed
    }

    /// 末尾の記録は、後ろにコメント（最大 65535 バイト）が付くことがあるので、後ろから探す
    private static func endOfDirectoryOffset(_ data: Data) throws -> Int {
        var position = data.count - 22
        let limit = max(0, position - 0xffff)
        while position >= limit {
            if try data.uint32(at: position) == Signature.endOfDirectory { return position }
            position -= 1
        }
        throw ZipError.malformed
    }
}

// MARK: - Little Endian

private extension Data {

    func slice(at offset: Int, count: Int) throws -> Data {
        guard offset >= 0, count >= 0, offset <= self.count, count <= self.count - offset else {
            throw ZipArchiveReader.ZipError.malformed
        }
        return self[(startIndex + offset)..<(startIndex + offset + count)]
    }

    private func integer(at offset: Int, bytes: Int) throws -> UInt64 {
        return try slice(at: offset, count: bytes).reversed().reduce(0) { $0 << 8 | UInt64($1) }
    }

    func uint16(at offset: Int) throws -> UInt16 { UInt16(try integer(at: offset, bytes: 2)) }

    func uint32(at offset: Int) throws -> UInt32 { UInt32(try integer(at: offset, bytes: 4)) }

    /// 8 バイトの値。ファイルの中の位置や大きさとしてありえないものは弾く
    func int(at offset: Int) throws -> Int {
        guard let value = Int(exactly: try integer(at: offset, bytes: 8)), value <= Int(UInt32.max) * 1_024 else {
            throw ZipArchiveReader.ZipError.malformed
        }
        return value
    }
}
