// OLZip.mm
// STORED writer + STORED/DEFLATE reader. All reads are bounds-checked.

#import "OLZip.h"
#import <zlib.h>

static uint32_t sCRCTable[256];
static dispatch_once_t sCRCOnce;

static void OLBuildCRCTable(void) {
    dispatch_once(&sCRCOnce, ^{
        for (uint32_t i = 0; i < 256; i++) {
            uint32_t c = i;
            for (int k = 0; k < 8; k++) {
                c = (c & 1) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
            }
            sCRCTable[i] = c;
        }
    });
}

static uint32_t OLCRC32(const void *data, size_t len) {
    OLBuildCRCTable();
    const uint8_t *bytes = (const uint8_t *)data;
    uint32_t c = 0xFFFFFFFFu;
    for (size_t i = 0; i < len; i++) {
        c = sCRCTable[(c ^ bytes[i]) & 0xFF] ^ (c >> 8);
    }
    return c ^ 0xFFFFFFFFu;
}

static inline uint16_t rd16(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }
static inline uint32_t rd32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}
static inline void wr16(NSMutableData *d, uint16_t v) {
    uint8_t b[2] = { (uint8_t)(v & 0xFF), (uint8_t)(v >> 8) };
    [d appendBytes:b length:2];
}
static inline void wr32(NSMutableData *d, uint32_t v) {
    uint8_t b[4] = { (uint8_t)(v & 0xFF), (uint8_t)((v >> 8) & 0xFF),
                     (uint8_t)((v >> 16) & 0xFF), (uint8_t)((v >> 24) & 0xFF) };
    [d appendBytes:b length:4];
}

@implementation OLZip

+ (nullable NSData *)archiveWithEntries:(NSDictionary<NSString *, NSData *> *)entries {
    if (entries.count == 0) return nil;

    NSMutableData *out = [NSMutableData data];
    NSMutableData *central = [NSMutableData data];
    NSArray<NSString *> *names = [[entries allKeys] sortedArrayUsingSelector:@selector(compare:)];

    // Fixed DOS timestamp (1980-01-01 00:00) keeps archives reproducible.
    const uint16_t dosTime = 0;
    const uint16_t dosDate = (uint16_t)((0 << 9) | (1 << 5) | 1);

    for (NSString *name in names) {
        NSData *payload = entries[name];
        NSData *nameData = [name dataUsingEncoding:NSUTF8StringEncoding];
        if (!nameData) return nil;
        const uint32_t crc = OLCRC32(payload.bytes, payload.length);
        const uint32_t offset = (uint32_t)out.length;

        // Local file header
        wr32(out, 0x04034b50);
        wr16(out, 20);          // version needed
        wr16(out, 0x0800);      // UTF-8 names
        wr16(out, 0);           // method: stored
        wr16(out, dosTime);
        wr16(out, dosDate);
        wr32(out, crc);
        wr32(out, (uint32_t)payload.length);
        wr32(out, (uint32_t)payload.length);
        wr16(out, (uint16_t)nameData.length);
        wr16(out, 0);
        [out appendData:nameData];
        [out appendData:payload];

        // Central directory entry
        wr32(central, 0x02014b50);
        wr16(central, 20);      // version made by
        wr16(central, 20);      // version needed
        wr16(central, 0x0800);
        wr16(central, 0);
        wr16(central, dosTime);
        wr16(central, dosDate);
        wr32(central, crc);
        wr32(central, (uint32_t)payload.length);
        wr32(central, (uint32_t)payload.length);
        wr16(central, (uint16_t)nameData.length);
        wr16(central, 0);       // extra
        wr16(central, 0);       // comment
        wr16(central, 0);       // disk
        wr16(central, 0);       // internal attrs
        wr32(central, 0);       // external attrs
        wr32(central, offset);
        [central appendData:nameData];
    }

    const uint32_t cdOffset = (uint32_t)out.length;
    [out appendData:central];

    // End of central directory
    wr32(out, 0x06054b50);
    wr16(out, 0);
    wr16(out, 0);
    wr16(out, (uint16_t)names.count);
    wr16(out, (uint16_t)names.count);
    wr32(out, (uint32_t)central.length);
    wr32(out, cdOffset);
    wr16(out, 0);

    return out;
}

+ (nullable NSDictionary<NSString *, NSData *> *)unarchive:(NSData *)data
                                             maxTotalBytes:(NSUInteger)maxTotalBytes
                                                     error:(NSError **)error {
    if (data.length < 22) {
        if (error) *error = [NSError errorWithDomain:@"OLZip" code:1
                                            userInfo:@{NSLocalizedDescriptionKey: @"archive too small"}];
        return nil;
    }
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    const NSUInteger len = data.length;

    // Locate the EOCD signature (scan backwards over a possible comment).
    NSInteger eocd = -1;
    const NSInteger maxScan = (NSInteger)MIN(len, (NSUInteger)(22 + 65535));
    for (NSInteger i = (NSInteger)len - 22; i >= (NSInteger)len - maxScan && i >= 0; --i) {
        if (rd32(bytes + i) == 0x06054b50) { eocd = i; break; }
    }
    if (eocd < 0) {
        if (error) *error = [NSError errorWithDomain:@"OLZip" code:2
                                            userInfo:@{NSLocalizedDescriptionKey: @"no end-of-central-directory record"}];
        return nil;
    }

    const uint16_t count = rd16(bytes + eocd + 10);
    const uint32_t cdSize = rd32(bytes + eocd + 12);
    const uint32_t cdOffset = rd32(bytes + eocd + 16);
    if ((uint64_t)cdOffset + cdSize > len) {
        if (error) *error = [NSError errorWithDomain:@"OLZip" code:3
                                            userInfo:@{NSLocalizedDescriptionKey: @"central directory out of bounds"}];
        return nil;
    }

    NSMutableDictionary<NSString *, NSData *> *result = [NSMutableDictionary dictionary];
    NSUInteger total = 0;
    NSUInteger p = cdOffset;

    for (uint16_t n = 0; n < count; n++) {
        if (p + 46 > len || rd32(bytes + p) != 0x02014b50) {
            if (error) *error = [NSError errorWithDomain:@"OLZip" code:4
                                                userInfo:@{NSLocalizedDescriptionKey: @"bad central directory entry"}];
            return nil;
        }
        const uint16_t method = rd16(bytes + p + 10);
        const uint32_t crc = rd32(bytes + p + 16);
        const uint32_t csize = rd32(bytes + p + 20);
        const uint32_t usize = rd32(bytes + p + 24);
        const uint16_t nameLen = rd16(bytes + p + 28);
        const uint16_t extraLen = rd16(bytes + p + 30);
        const uint16_t commentLen = rd16(bytes + p + 32);
        const uint32_t localOffset = rd32(bytes + p + 42);

        if (p + 46 + nameLen + extraLen + commentLen > len) {
            if (error) *error = [NSError errorWithDomain:@"OLZip" code:5
                                                userInfo:@{NSLocalizedDescriptionKey: @"name out of bounds"}];
            return nil;
        }
        NSData *nameData = [NSData dataWithBytes:bytes + p + 46 length:nameLen];
        NSString *name = [[NSString alloc] initWithData:nameData encoding:NSUTF8StringEncoding];
        p += 46 + nameLen + extraLen + commentLen;

        if (!name.length) continue;
        // Reject absolute paths and traversal: an imported theme must never be
        // able to write outside its own directory.
        if ([name hasPrefix:@"/"] || [name containsString:@".."]) {
            if (error) *error = [NSError errorWithDomain:@"OLZip" code:6
                                                userInfo:@{NSLocalizedDescriptionKey: @"unsafe path in archive"}];
            return nil;
        }

        if ((uint64_t)localOffset + 30 > len || rd32(bytes + localOffset) != 0x04034b50) {
            if (error) *error = [NSError errorWithDomain:@"OLZip" code:7
                                                userInfo:@{NSLocalizedDescriptionKey: @"bad local header"}];
            return nil;
        }
        const uint16_t lNameLen = rd16(bytes + localOffset + 26);
        const uint16_t lExtraLen = rd16(bytes + localOffset + 28);
        const uint64_t dataStart = (uint64_t)localOffset + 30 + lNameLen + lExtraLen;
        if (dataStart + csize > len) {
            if (error) *error = [NSError errorWithDomain:@"OLZip" code:8
                                                userInfo:@{NSLocalizedDescriptionKey: @"entry data out of bounds"}];
            return nil;
        }
        total += usize;
        if (total > maxTotalBytes) {
            if (error) *error = [NSError errorWithDomain:@"OLZip" code:9
                                                userInfo:@{NSLocalizedDescriptionKey: @"archive exceeds size limit"}];
            return nil;
        }

        const uint8_t *src = bytes + dataStart;
        NSData *payload = nil;

        if (method == 0) {
            payload = [NSData dataWithBytes:src length:csize];
        } else if (method == 8) {
            NSMutableData *inflated = [NSMutableData dataWithLength:MAX(usize, 1u)];
            z_stream zs;
            memset(&zs, 0, sizeof(zs));
            if (inflateInit2(&zs, -MAX_WBITS) != Z_OK) {
                if (error) *error = [NSError errorWithDomain:@"OLZip" code:10
                                                    userInfo:@{NSLocalizedDescriptionKey: @"inflate init failed"}];
                return nil;
            }
            zs.next_in = (Bytef *)src;
            zs.avail_in = csize;
            zs.next_out = (Bytef *)inflated.mutableBytes;
            zs.avail_out = (uInt)inflated.length;
            int rc = inflate(&zs, Z_FINISH);
            inflateEnd(&zs);
            if (rc != Z_STREAM_END) {
                if (error) *error = [NSError errorWithDomain:@"OLZip" code:11
                                                    userInfo:@{NSLocalizedDescriptionKey: @"inflate failed"}];
                return nil;
            }
            inflated.length = zs.total_out;
            payload = inflated;
        } else {
            if (error) *error = [NSError errorWithDomain:@"OLZip" code:12
                                                userInfo:@{NSLocalizedDescriptionKey:
                                                               [NSString stringWithFormat:@"unsupported compression method %u", method]}];
            return nil;
        }

        // Always verify. CRC 0 is a perfectly valid checksum (e.g. an empty
        // entry), so skipping verification when the stored value is 0 would
        // let a corrupted entry through.
        if (OLCRC32(payload.bytes, payload.length) != crc) {
            if (error) *error = [NSError errorWithDomain:@"OLZip" code:13
                                                userInfo:@{NSLocalizedDescriptionKey:
                                                               [NSString stringWithFormat:@"CRC mismatch for %@", name]}];
            return nil;
        }

        result[name] = payload;
    }

    return result;
}

@end
