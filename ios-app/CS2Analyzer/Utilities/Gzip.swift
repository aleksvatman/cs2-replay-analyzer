import Compression
import Foundation

enum GzipError: Error, LocalizedError {
    case notGzip
    case truncated
    case decompressionFailed

    var errorDescription: String? {
        switch self {
        case .notGzip: return "Not a gzip file (missing 1f 8b signature)"
        case .truncated: return "The gzip file is truncated"
        case .decompressionFailed: return "Could not decompress gzip"
        }
    }
}

extension Data {
    /// Unpacks gzip (`match.json.gz` from the server or from local parsing). The compression is always
    /// deflate (CM=8): the header and the trailer (CRC32 + ISIZE) are removed by hand, the body
    /// is unpacked as raw deflate with `Compression` (`COMPRESSION_ZLIB` in this API is
    /// the deflate algorithm without the zlib wrapper, despite its name).
    func gunzipped() throws -> Data {
        guard count >= 18 else { throw GzipError.truncated }
        let bytes = [UInt8](self)
        guard bytes[0] == 0x1f, bytes[1] == 0x8b else { throw GzipError.notGzip }
        guard bytes[2] == 8 else { throw GzipError.decompressionFailed } // CM must be deflate

        let flags = bytes[3]
        var offset = 10
        func requireRoom(_ extra: Int) throws {
            guard offset + extra <= bytes.count else { throw GzipError.truncated }
        }
        if flags & 0x04 != 0 { // FEXTRA
            try requireRoom(2)
            let xlen = Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8)
            offset += 2
            try requireRoom(xlen)
            offset += xlen
        }
        if flags & 0x08 != 0 { // FNAME
            while offset < bytes.count, bytes[offset] != 0 { offset += 1 }
            offset += 1
        }
        if flags & 0x10 != 0 { // FCOMMENT
            while offset < bytes.count, bytes[offset] != 0 { offset += 1 }
            offset += 1
        }
        if flags & 0x02 != 0 { // FHCRC
            try requireRoom(2)
            offset += 2
        }
        guard offset + 8 <= bytes.count else { throw GzipError.truncated }

        let isizeBytes = bytes.suffix(4)
        let isize = isizeBytes.reversed().reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let deflateStart = offset
        let deflateEnd = bytes.count - 8
        guard deflateEnd > deflateStart else { throw GzipError.truncated }

        // ISIZE is the size modulo 2^32; 0 means "unknown" (an empty file or >= 4 GB).
        // Our data never has such a size, so the buffer grows when it is too small.
        var capacity = isize > 0 ? Int(isize) : Swift.max(deflateEnd - deflateStart, 1) * 4
        while true {
            var destination = [UInt8](repeating: 0, count: capacity)
            let produced = destination.withUnsafeMutableBytes { dst -> Int in
                bytes.withUnsafeBytes { src -> Int in
                    let srcStart = src.baseAddress!.advanced(by: deflateStart)
                    return compression_decode_buffer(
                        dst.bindMemory(to: UInt8.self).baseAddress!, capacity,
                        srcStart.assumingMemoryBound(to: UInt8.self), deflateEnd - deflateStart,
                        nil, COMPRESSION_ZLIB
                    )
                }
            }
            if produced == 0, capacity < (deflateEnd - deflateStart) * 64 {
                // The buffer did not fit (the ISIZE estimate was wrong): try again with a bigger one.
                capacity *= 2
                continue
            }
            guard produced > 0 else { throw GzipError.decompressionFailed }
            return Data(destination.prefix(produced))
        }
    }
}
