// OLZip.h
// Minimal, bounds-checked ZIP reader/writer used by the .originliquid theme
// container. Export writes STORED entries (no compression); import accepts
// STORED and DEFLATE (via zlib) so themes zipped on a desktop also work.
//
// This is intentionally not a general-purpose archive library: it validates
// every offset and rejects anything that does not look like a ZIP.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLZip : NSObject

// entries: filename -> NSData. Returns nil on failure.
+ (nullable NSData *)archiveWithEntries:(NSDictionary<NSString *, NSData *> *)entries;

// Returns filename -> NSData, or nil if the archive is malformed.
// `maxTotalBytes` guards against decompression bombs.
+ (nullable NSDictionary<NSString *, NSData *> *)unarchive:(NSData *)data
                                             maxTotalBytes:(NSUInteger)maxTotalBytes
                                                     error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
