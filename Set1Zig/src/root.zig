//! By convention, root.zig is the root source file when making a library.
const std = @import("std");
const Allocator = std.mem.Allocator;
const expectEqualSlices = std.testing.expectEqualSlices;
const expectEqualStrings = std.testing.expectEqualStrings;
const expectError = std.testing.expectError;

const FILE_READER_BUFFER_SIZE: usize = 4096;
const MAX_FILE_SIZE: usize = 2 << 16;
const AES_BLOCK_SIZE: usize = 16;
const AES_128_KEYSIZE: usize = 16;
const AES_192_KEYSIZE: usize = 24;
const AES_256_KEYSIZE: usize = 32;
const AES_128_NUMROUNDS: usize = 10;
const AES_192_NUMROUNDS: usize = 12;
const AES_198_NUMROUNDS: usize = 14;

const INVALID: u8 = 0xFF;
const BASE64_ENCODE_MASK: u32 = 0xFC000000;
const BASE64_DECODE_MASK: u32 = 0xFF000000;
const BASE64_ENCODE: []const u8 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
const BASE64_DECODE: [256]u8 = blk: {
    var table = [_]u8{INVALID} ** 256;
    for (BASE64_ENCODE, 0..) |c, i| table[c] = @intCast(i);
    break :blk table;
};

const AES_SBOX: [256]u8 = [_]u8{ 0x63, 0x7C, 0x77, 0x7B, 0xF2, 0x6B, 0x6F, 0xC5, 0x30, 0x01, 0x67, 0x2B, 0xFE, 0xD7, 0xAB, 0x76, 0xCA, 0x82, 0xC9, 0x7D, 0xFA, 0x59, 0x47, 0xF0, 0xAD, 0xD4, 0xA2, 0xAF, 0x9C, 0xA4, 0x72, 0xC0, 0xB7, 0xFD, 0x93, 0x26, 0x36, 0x3F, 0xF7, 0xCC, 0x34, 0xA5, 0xE5, 0xF1, 0x71, 0xD8, 0x31, 0x15, 0x04, 0xC7, 0x23, 0xC3, 0x18, 0x96, 0x05, 0x9A, 0x07, 0x12, 0x80, 0xE2, 0xEB, 0x27, 0xB2, 0x75, 0x09, 0x83, 0x2C, 0x1A, 0x1B, 0x6E, 0x5A, 0xA0, 0x52, 0x3B, 0xD6, 0xB3, 0x29, 0xE3, 0x2F, 0x84, 0x53, 0xD1, 0x00, 0xED, 0x20, 0xFC, 0xB1, 0x5B, 0x6A, 0xCB, 0xBE, 0x39, 0x4A, 0x4C, 0x58, 0xCF, 0xD0, 0xEF, 0xAA, 0xFB, 0x43, 0x4D, 0x33, 0x85, 0x45, 0xF9, 0x02, 0x7F, 0x50, 0x3C, 0x9F, 0xA8, 0x51, 0xA3, 0x40, 0x8F, 0x92, 0x9D, 0x38, 0xF5, 0xBC, 0xB6, 0xDA, 0x21, 0x10, 0xFF, 0xF3, 0xD2, 0xCD, 0x0C, 0x13, 0xEC, 0x5F, 0x97, 0x44, 0x17, 0xC4, 0xA7, 0x7E, 0x3D, 0x64, 0x5D, 0x19, 0x73, 0x60, 0x81, 0x4F, 0xDC, 0x22, 0x2A, 0x90, 0x88, 0x46, 0xEE, 0xB8, 0x14, 0xDE, 0x5E, 0x0B, 0xDB, 0xE0, 0x32, 0x3A, 0x0A, 0x49, 0x06, 0x24, 0x5C, 0xC2, 0xD3, 0xAC, 0x62, 0x91, 0x95, 0xE4, 0x79, 0xE7, 0xC8, 0x37, 0x6D, 0x8D, 0xD5, 0x4E, 0xA9, 0x6C, 0x56, 0xF4, 0xEA, 0x65, 0x7A, 0xAE, 0x08, 0xBA, 0x78, 0x25, 0x2E, 0x1C, 0xA6, 0xB4, 0xC6, 0xE8, 0xDD, 0x74, 0x1F, 0x4B, 0xBD, 0x8B, 0x8A, 0x70, 0x3E, 0xB5, 0x66, 0x48, 0x03, 0xF6, 0x0E, 0x61, 0x35, 0x57, 0xB9, 0x86, 0xC1, 0x1D, 0x9E, 0xE1, 0xF8, 0x98, 0x11, 0x69, 0xD9, 0x8E, 0x94, 0x9B, 0x1E, 0x87, 0xE9, 0xCE, 0x55, 0x28, 0xDF, 0x8C, 0xA1, 0x89, 0x0D, 0xBF, 0xE6, 0x42, 0x68, 0x41, 0x99, 0x2D, 0x0F, 0xB0, 0x54, 0xBB, 0x16 };
const AES_INV_SBOX: [256]u8 = [_]u8{ 0x52, 0x09, 0x6A, 0xD5, 0x30, 0x36, 0xA5, 0x38, 0xBF, 0x40, 0xA3, 0x9E, 0x81, 0xF3, 0xD7, 0xFB, 0x7C, 0xE3, 0x39, 0x82, 0x9B, 0x2F, 0xFF, 0x87, 0x34, 0x8E, 0x43, 0x44, 0xC4, 0xDE, 0xE9, 0xCB, 0x54, 0x7B, 0x94, 0x32, 0xA6, 0xC2, 0x23, 0x3D, 0xEE, 0x4C, 0x95, 0x0B, 0x42, 0xFA, 0xC3, 0x4E, 0x08, 0x2E, 0xA1, 0x66, 0x28, 0xD9, 0x24, 0xB2, 0x76, 0x5B, 0xA2, 0x49, 0x6D, 0x8B, 0xD1, 0x25, 0x72, 0xF8, 0xF6, 0x64, 0x86, 0x68, 0x98, 0x16, 0xD4, 0xA4, 0x5C, 0xCC, 0x5D, 0x65, 0xB6, 0x92, 0x6C, 0x70, 0x48, 0x50, 0xFD, 0xED, 0xB9, 0xDA, 0x5E, 0x15, 0x46, 0x57, 0xA7, 0x8D, 0x9D, 0x84, 0x90, 0xD8, 0xAB, 0x00, 0x8C, 0xBC, 0xD3, 0x0A, 0xF7, 0xE4, 0x58, 0x05, 0xB8, 0xB3, 0x45, 0x06, 0xD0, 0x2C, 0x1E, 0x8F, 0xCA, 0x3F, 0x0F, 0x02, 0xC1, 0xAF, 0xBD, 0x03, 0x01, 0x13, 0x8A, 0x6B, 0x3A, 0x91, 0x11, 0x41, 0x4F, 0x67, 0xDC, 0xEA, 0x97, 0xF2, 0xCF, 0xCE, 0xF0, 0xB4, 0xE6, 0x73, 0x96, 0xAC, 0x74, 0x22, 0xE7, 0xAD, 0x35, 0x85, 0xE2, 0xF9, 0x37, 0xE8, 0x1C, 0x75, 0xDF, 0x6E, 0x47, 0xF1, 0x1A, 0x71, 0x1D, 0x29, 0xC5, 0x89, 0x6F, 0xB7, 0x62, 0x0E, 0xAA, 0x18, 0xBE, 0x1B, 0xFC, 0x56, 0x3E, 0x4B, 0xC6, 0xD2, 0x79, 0x20, 0x9A, 0xDB, 0xC0, 0xFE, 0x78, 0xCD, 0x5A, 0xF4, 0x1F, 0xDD, 0xA8, 0x33, 0x88, 0x07, 0xC7, 0x31, 0xB1, 0x12, 0x10, 0x59, 0x27, 0x80, 0xEC, 0x5F, 0x60, 0x51, 0x7F, 0xA9, 0x19, 0xB5, 0x4A, 0x0D, 0x2D, 0xE5, 0x7A, 0x9F, 0x93, 0xC9, 0x9C, 0xEF, 0xA0, 0xE0, 0x3B, 0x4D, 0xAE, 0x2A, 0xF5, 0xB0, 0xC8, 0xEB, 0xBB, 0x3C, 0x83, 0x53, 0x99, 0x61, 0x17, 0x2B, 0x04, 0x7E, 0xBA, 0x77, 0xD6, 0x26, 0xE1, 0x69, 0x14, 0x63, 0x55, 0x21, 0x0C, 0x7D };
const AES_RCON: [11]u32 = [_]u32{ 0x00, 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1B, 0x36 };

/// Relative frequency of each letter in English text, indexed by `letter - 'a'`.
/// Values are fractions (sum ≈ 1.0), from the commonly cited Lewand / Wikipedia table.
const LETTER_FREQUENCY = [26]f32{
    0.08200, // a
    0.01500, // b
    0.02800, // c
    0.04300, // d
    0.12700, // e
    0.02200, // f
    0.02000, // g
    0.06100, // h
    0.07000, // i
    0.00150, // j
    0.00770, // k
    0.04000, // l
    0.02400, // m
    0.06700, // n
    0.07500, // o
    0.01900, // p
    0.00095, // q
    0.06000, // r
    0.06300, // s
    0.09100, // t
    0.02800, // u
    0.00980, // v
    0.02400, // w
    0.00150, // x
    0.02000, // y
    0.00074, // z
};
const SPACE_FREQUENCY: f32 = 0.15;
const SYMBOL_FREQUENCY: f32 = 0.02;

const CHALLENGE1_STR: []const u8 = "49276d206b696c6c696e6720796f757220627261696e206c696b65206120706f69736f6e6f7573206d757368726f6f6d";
const CHALLENGE1_ANSWER: []const u8 = "SSdtIGtpbGxpbmcgeW91ciBicmFpbiBsaWtlIGEgcG9pc29ub3VzIG11c2hyb29t";

const CHALLENGE2_STR1: []const u8 = "1c0111001f010100061a024b53535009181c";
const CHALLENGE2_STR2: []const u8 = "686974207468652062756c6c277320657965";
const CHALLENGE2_ANSWER: []const u8 = "746865206b696420646f6e277420706c6179";

const CHALLENGE3_HEX: []const u8 = "1b37373331363f78151b7f2b783431333d78397828372d363c78373e783a393b3736";
const CHALLENGE3_ANSWER: []const u8 = "Cooking MC's like a pound of bacon";

const CHALLENGE4_FILENAME: []const u8 = "challenge4.txt";
const CHALLENGE4_ANSWER: []const u8 = "Now that the party is jumping\n";

const CHALLENGE5_TEXT: []const u8 = "Burning 'em, if you ain't quick and nimble\nI go crazy when I hear a cymbal";
const CHALLENGE5_KEY: []const u8 = "ICE";
const CHALLENGE5_ANSWER: []const u8 = "0b3637272a2b2e63622c2e69692a23693a2a3c6324202d623d63343c2a26226324272765272a282b2f20430a652e2c652a3124333a653e2b2027630c692b20283165286326302e27282f";

const CHALLENGE6_FILENAME: []const u8 = "challenge6.txt";

const CHALLENGE7_FILENAME: []const u8 = "challenge7.txt";
const CHALLENGE7_KEY: []const u8 = "YELLOW SUBMARINE";
const CHALLENGE7_FIRST_LINE: []const u8 = "I'm back and I'm ringin' the bell";

const BestXOR = struct { key: u8, score: f32, str: []const u8 };

pub fn base64Encode(hex: []const u8, alloc: Allocator) ![]u8 {
    const base64Str = try alloc.alloc(u8, ((hex.len + 2) / 3) * 4);

    var base64Idx: usize = 0;
    var iter = std.mem.window(u8, hex, 3, 3);
    while (iter.next()) |chunk| {
        var group = [_]u8{0} ** 3;
        @memcpy(group[0..chunk.len], chunk);

        var byteValues: u32 = (@as(u32, group[0]) << 24) | (@as(u32, group[1]) << 16) | (@as(u32, group[2]) << 8);
        for (0..4) |j| {
            base64Str[base64Idx] = if (j < 1 + chunk.len) BASE64_ENCODE[(byteValues & BASE64_ENCODE_MASK) >> 26] else '=';
            byteValues <<= 6;
            base64Idx += 1;
        }
    }

    return base64Str;
}

pub fn base64Decode(base64: []const u8, alloc: Allocator) ![]u8 {
    const decoded = try alloc.alloc(u8, (base64.len / 4 * 3));

    var decodedIdx: usize = 0;
    var iter = std.mem.window(u8, base64, 4, 4);
    while (iter.next()) |chunk| {
        var group = [_]u8{0} ** 4;
        @memcpy(group[0..chunk.len], chunk);

        const byte0 = BASE64_DECODE[group[0]];
        const byte1 = BASE64_DECODE[group[1]];
        const byte2 = if (group[2] == '=') 0 else BASE64_DECODE[group[2]];
        const byte3 = if (group[3] == '=') 0 else BASE64_DECODE[group[3]];
        if (byte0 == INVALID or byte1 == INVALID or byte2 == INVALID or byte3 == INVALID) {
            return error.InvalidCharacter;
        }

        const byteValues1: u32 = (@as(u32, byte0) << 26) | (@as(u32, byte1) << 20) | (@as(u32, byte2) << 14) | (@as(u32, byte3) << 8);
        var byteValues = byteValues1;
        for (0..3) |j| {
            if (group[j + 1] == '=') {
                break;
            }

            decoded[decodedIdx] = @intCast((byteValues & BASE64_DECODE_MASK) >> 24);
            byteValues <<= 8;
            decodedIdx += 1;
        }
    }

    return decoded[0..decodedIdx];
}

pub fn binaryDecodeAscii(hexStr: []const u8, alloc: Allocator) ![]u8 {
    const strStart: usize = if (std.mem.eql(u8, hexStr[0..2], "0x") or std.mem.eql(u8, hexStr[0..2], "0X")) 2 else 0;
    const byteSlice = try alloc.alloc(u8, (hexStr.len - strStart) / 2);

    var end = hexStr.len;
    var bytesIdx = byteSlice.len - 1;
    while (end > strStart) {
        const start = @max(end -| 2, strStart);
        const chunk = hexStr[start..end];
        var pair = [_]u8{'0'} ** 2;
        if (chunk.len == 2) {
            pair[0] = chunk[0];
            pair[1] = chunk[1];
        } else {
            pair[1] = chunk[0];
        }

        if (!std.ascii.isHex(pair[0]) or !std.ascii.isHex(pair[1])) {
            alloc.free(byteSlice);
            return error.InvalidCharacter;
        }

        const upper = if (std.ascii.isAlphabetic(pair[0])) std.ascii.toLower(pair[0]) - 'a' + 10 else pair[0] - '0';
        const lower = if (std.ascii.isAlphabetic(pair[1])) std.ascii.toLower(pair[1]) - 'a' + 10 else pair[1] - '0';
        byteSlice[bytesIdx] = (upper << 4) | lower;

        bytesIdx = bytesIdx -| 1;
        end = start;
    }

    return byteSlice;
}

pub fn bufferXOR(buf1: []const u8, buf2: []const u8, alloc: Allocator) ![]u8 {
    if (buf1.len != buf2.len) {
        return error.BufferLengthsDontMatch;
    }

    const xorBuf = try alloc.alloc(u8, buf1.len);
    for (buf1, buf2, 0..buf1.len) |b1, b2, i| {
        xorBuf[i] = b1 ^ b2;
    }

    return xorBuf;
}

pub fn keyedXOR(buf: []const u8, key: []const u8, alloc: Allocator) ![]u8 {
    const xorBuf = try alloc.alloc(u8, buf.len);
    for (buf, 0..buf.len) |b, i| {
        xorBuf[i] = b ^ key[i % key.len];
    }

    return xorBuf;
}

pub fn hammingDistance(buf1: []const u8, buf2: []const u8) !u32 {
    if (buf1.len != buf2.len) {
        return error.BufferLengthsDontMatch;
    }

    var distance: u32 = 0;
    for (buf1, buf2) |b1, b2| {
        distance += @as(u32, @intCast(@popCount(b1 ^ b2)));
    }

    return distance;
}

pub fn scoreString(str: []const u8) f32 {
    var letterCount = [_]f32{0} ** 26;
    var spaceCount: f32 = 0.0;
    var nonPrints: f32 = 0.0;
    var symbols: f32 = 0.0;

    for (str) |char| {
        if (std.ascii.isAlphabetic(char)) {
            letterCount[std.ascii.toLower(char) - 'a'] += 1.0;
        } else if (std.ascii.isWhitespace(char)) {
            spaceCount += 1.0;
        } else if (char < ' ' or char > '~') {
            nonPrints += 1.0;
        } else {
            symbols += 1.0;
        }
    }

    var chiSquared: f32 = 0.0;
    for (letterCount, LETTER_FREQUENCY) |count, baseFreq| {
        const strFreq = count / @as(f32, @floatFromInt(str.len));
        const diff = strFreq - baseFreq;
        chiSquared += diff * diff / baseFreq;
    }

    const spaceFreq = spaceCount / @as(f32, @floatFromInt(str.len));
    var diff = spaceFreq - SPACE_FREQUENCY;
    chiSquared += diff * diff / SPACE_FREQUENCY;

    const symbolFreq = symbols / @as(f32, @floatFromInt(str.len));
    diff = symbolFreq - SYMBOL_FREQUENCY;
    chiSquared += diff * diff / SYMBOL_FREQUENCY;

    var score = 1 / chiSquared;
    if (nonPrints > 0) {
        score *= std.math.pow(f32, 0.18, nonPrints);
    }

    return score;
}

pub fn findBestKey(challengeHex: []const u8, allocator: Allocator, verbose: bool) !BestXOR {
    var bestKey: usize = 0;
    var bestKeyScore: f32 = 0.0;

    if (verbose) {
        std.debug.print("Decoded Lines & Scores\n", .{});
        std.debug.print("{s}\n", .{[_]u8{'='} ** 25});
        std.debug.print("hex val: {s}\n", .{challengeHex});
        std.debug.print("{s}\n", .{[_]u8{'-'} ** 25});
    }

    const keyBuf = try allocator.alloc(u8, challengeHex.len);
    for (0..256) |key| {
        @memset(keyBuf, @intCast(key));
        const xorStr = try bufferXOR(keyBuf, challengeHex, allocator);
        const keyScore = scoreString(xorStr);

        if (keyScore > bestKeyScore) {
            bestKey = key;
            bestKeyScore = keyScore;
        }

        if (verbose) {
            std.debug.print("{s} --> key={}, score={}\n", .{ xorStr, key, keyScore });
        }
    }

    if (verbose) {
        std.debug.print("\n{s}\n", .{[_]u8{'-'} ** 25});
        std.debug.print("Best key: {} - (score={})\n", .{ bestKey, bestKeyScore });
    }

    @memset(keyBuf, @intCast(bestKey));

    const outStr = try bufferXOR(keyBuf, challengeHex, allocator);

    if (verbose) {
        std.debug.print("Output Str: {s}\n", .{outStr});
    }

    return BestXOR{ .key = @as(u8, @intCast(bestKey)), .score = bestKeyScore, .str = outStr };
}

pub fn pkcs7Pad(buf: []const u8, blockSize: usize, alloc: Allocator) ![]u8 {
    const paddingNeeded = blockSize - (buf.len % blockSize);
    var padded: []u8 = @ptrCast(try alloc.alloc(u32, std.math.divCeil(usize, buf.len + paddingNeeded, 4) catch unreachable));
    @memcpy(padded[0..buf.len], buf);

    for (padded[buf.len..]) |*byte| {
        byte.* = @as(u8, @intCast(paddingNeeded));
    }

    return padded;
}

pub fn xTimes32(w: u32) u32 {
    return ((w & 0x7f7f7f7f) << 1) ^ (((w >> 7) & 0x01010101) * 0x1B);
}

pub fn xTimes(b: u8) u8 {
    return (b << 1) ^ ((b >> 7) * 0x1B);
}

pub fn shiftWordLeft(word: [4]u8, shift: i32) [4]u8 {
    return [4]u8{ word[@as(usize, @intCast(@mod(shift, 4)))], word[@as(usize, @intCast(@mod(shift + 1, 4)))], word[@as(usize, @intCast(@mod(shift + 2, 4)))], word[@as(usize, @intCast(@mod(shift + 3, 4)))] };
}

pub fn shiftWordRight(word: [4]u8, shift: i32) [4]u8 {
    return [4]u8{ word[@as(usize, @intCast(@mod(-shift, 4)))], word[@as(usize, @intCast(@mod(1 - shift, 4)))], word[@as(usize, @intCast(@mod(2 - shift, 4)))], word[@as(usize, @intCast(@mod(3 - shift, 4)))] };
}

pub fn mixColumn(col: [4]u8) [4]u8 {
    const colWord: u32 = @bitCast(col);
    const rotated = std.math.rotr(u32, colWord, 8);
    return @bitCast(xTimes32(colWord ^ rotated) ^ rotated ^ std.math.rotr(u32, colWord, 16) ^ std.math.rotr(u32, colWord, 24));
}

pub fn invMixColumn(col: [4]u8) [4]u8 {
    const u = xTimes(xTimes(col[0] ^ col[2]));
    const v = xTimes(xTimes(col[1] ^ col[3]));
    const newCol = [4]u8{ col[0] ^ u, col[1] ^ v, col[2] ^ u, col[3] ^ v };
    return @bitCast(mixColumn(newCol));
}

pub fn subWord(word: u32) u32 {
    const highestByte: u32 = @intCast(AES_SBOX[@as(usize, (word & 0xFF000000) >> 24)]);
    const upperByte: u32 = @intCast(AES_SBOX[@as(usize, (word & 0x00FF0000) >> 16)]);
    const lowerByte: u32 = @intCast(AES_SBOX[@as(usize, (word & 0x0000FF00) >> 8)]);
    const lowestByte: u32 = @intCast(AES_SBOX[@as(usize, word & 0x000000FF)]);

    return highestByte << 24 | upperByte << 16 | lowerByte << 8 | lowestByte;
}

pub fn invSubWord(word: u32) u32 {
    const highestByte: u32 = @intCast(AES_INV_SBOX[@as(usize, (word & 0xFF000000) >> 24)]);
    const upperByte: u32 = @intCast(AES_INV_SBOX[@as(usize, (word & 0x00FF0000) >> 16)]);
    const lowerByte: u32 = @intCast(AES_INV_SBOX[@as(usize, (word & 0x0000FF00) >> 8)]);
    const lowestByte: u32 = @intCast(AES_INV_SBOX[@as(usize, word & 0x000000FF)]);

    return highestByte << 24 | upperByte << 16 | lowerByte << 8 | lowestByte;
}

pub fn subBytes(block: []u32) []u32 {
    for (block) |*word| {
        word.* = subWord(word.*);
    }

    return block;
}

pub fn invSubBytes(block: []u32) []u32 {
    for (block) |*word| {
        word.* = invSubWord(word.*);
    }

    return block;
}

pub fn shiftRows(block: []u32) []u32 {
    for (0..AES_BLOCK_SIZE / 4) |i| {
        const shift: u5 = @intCast(8 * i);
        const mask = @as(u32, 0xFF) << shift;

        var row = [_]u8{
            @as(u8, @intCast((block[0] >> shift & @as(u32, 0xFF)))),
            @as(u8, @intCast((block[1] >> shift & @as(u32, 0xFF)))),
            @as(u8, @intCast((block[2] >> shift & @as(u32, 0xFF)))),
            @as(u8, @intCast((block[3] >> shift & @as(u32, 0xFF)))),
        };

        row = shiftWordLeft(row, @as(i32, @intCast(i)));

        block[3] = (block[3] & ~mask) | (@as(u32, row[3]) << shift);
        block[2] = (block[2] & ~mask) | (@as(u32, row[2]) << shift);
        block[1] = (block[1] & ~mask) | (@as(u32, row[1]) << shift);
        block[0] = (block[0] & ~mask) | (@as(u32, row[0]) << shift);
    }

    return block;
}

pub fn invShiftRows(block: []u32) []u32 {
    for (0..AES_BLOCK_SIZE / 4) |i| {
        const shift: u5 = @intCast(8 * i);
        const mask = @as(u32, 0xFF) << shift;

        var row = [_]u8{
            @as(u8, @intCast((block[0] >> shift & @as(u32, 0xFF)))),
            @as(u8, @intCast((block[1] >> shift & @as(u32, 0xFF)))),
            @as(u8, @intCast((block[2] >> shift & @as(u32, 0xFF)))),
            @as(u8, @intCast((block[3] >> shift & @as(u32, 0xFF)))),
        };
        row = shiftWordRight(row, @as(i32, @intCast(i)));

        block[3] = (block[3] & ~mask) | (@as(u32, row[3]) << shift);
        block[2] = (block[2] & ~mask) | (@as(u32, row[2]) << shift);
        block[1] = (block[1] & ~mask) | (@as(u32, row[1]) << shift);
        block[0] = (block[0] & ~mask) | (@as(u32, row[0]) << shift);
    }

    return block;
}

pub fn mixColumns(block: []u32) []u32 {
    for (block) |*col| {
        col.* = @bitCast(mixColumn(@bitCast(col.*)));
    }

    return block;
}

pub fn invMixColumns(block: []u32) []u32 {
    for (block) |*col| {
        col.* = @bitCast(invMixColumn(@bitCast(col.*)));
    }

    return block;
}

pub fn makeKeySchedule(key: []const u8, numRounds: usize, alloc: Allocator) ![]u32 {
    if (key.len != AES_128_KEYSIZE and key.len != AES_192_KEYSIZE and key.len != AES_256_KEYSIZE) {
        return error.InvalidKeySize;
    }

    const numWordsInKey = key.len / 4;
    const keySchedule = try alloc.alloc(u8, key.len * (numRounds + 1));
    @memcpy(keySchedule[0..key.len], key);

    const words: []u32 = @alignCast(std.mem.bytesAsSlice(u32, keySchedule));
    for (numWordsInKey..(4 * numRounds + 4)) |i| {
        var temp: u32 = @bitCast(words[i - 1]);
        if (i % numWordsInKey == 0) {
            temp = subWord(std.math.rotr(u32, temp, 8)) ^ AES_RCON[i / numWordsInKey];
        } else if (numWordsInKey > 6 and i % numWordsInKey == 4) {
            temp = subWord(temp);
        }
        words[i] = words[i - numWordsInKey] ^ temp;
    }

    return words;
}

pub fn addRoundKey(block: []u32, key: []const u32) ![]u32 {
    if (block.len != key.len) {
        return error.DifferingLengthsOfKeyAndBlock;
    }

    for (block, key) |*blockWord, keyWord| {
        blockWord.* ^= keyWord;
    }

    return block;
}

pub fn aes128Encrypt(cyphertext: []const u8, key: []const u8, alloc: Allocator) ![]u8 {
    const paddedText: []u32 = @alignCast(std.mem.bytesAsSlice(u32, try pkcs7Pad(cyphertext, AES_BLOCK_SIZE, alloc)));
    const keySchedule: []u32 = try makeKeySchedule(key, AES_128_NUMROUNDS, alloc);

    for (0..std.math.divCeil(usize, paddedText.len, AES_BLOCK_SIZE / 4) catch unreachable) |i| {
        var block: []u32 = paddedText[AES_BLOCK_SIZE / 4 * i .. AES_BLOCK_SIZE / 4 * (i + 1)];

        block = try addRoundKey(block, keySchedule[0 .. AES_128_KEYSIZE / 4]);
        for (1..AES_128_NUMROUNDS) |j| {
            block = subBytes(block);
            block = shiftRows(block);
            block = mixColumns(block);
            block = try addRoundKey(block, keySchedule[AES_128_KEYSIZE / 4 * j .. AES_128_KEYSIZE / 4 * (j + 1)]);
        }

        block = subBytes(block);
        block = shiftRows(block);
        block = try addRoundKey(block, keySchedule[AES_128_KEYSIZE / 4 * AES_128_NUMROUNDS ..]);
    }

    return @as([]u8, @ptrCast(paddedText));
}

pub fn aes128Decrypt(cyphertext: []const u8, key: []const u8, alloc: Allocator) ![]u8 {
    const decrypted: []u8 = @ptrCast(@alignCast(try alloc.alloc(u32, cyphertext.len / 4)));
    const decryptedU32: []u32 = @ptrCast(@alignCast(decrypted));
    @memcpy(decrypted, cyphertext);
    const keySchedule: []u32 = try makeKeySchedule(key, AES_128_NUMROUNDS, alloc);

    for (0..std.math.divCeil(usize, decryptedU32.len, AES_BLOCK_SIZE / 4) catch unreachable) |i| {
        var block: []u32 = decryptedU32[AES_BLOCK_SIZE / 4 * i .. AES_BLOCK_SIZE / 4 * (i + 1)];

        block = try addRoundKey(block, keySchedule[4 * AES_128_NUMROUNDS .. 4 * AES_128_NUMROUNDS + 4]);
        var j: usize = AES_128_NUMROUNDS - 1;
        while (j > 0) {
            block = invShiftRows(block);
            block = invSubBytes(block);
            block = try addRoundKey(block, keySchedule[AES_128_KEYSIZE / 4 * j .. AES_128_KEYSIZE / 4 * (j + 1)]);
            block = invMixColumns(block);
            j -= 1;
        }

        block = invShiftRows(block);
        block = invSubBytes(block);
        block = try addRoundKey(block, keySchedule[0 .. AES_128_KEYSIZE / 4]);
    }

    const padValue = decrypted[decrypted.len - 1];

    if (padValue > 16) {
        return error.CorruptedDataDeccrypted;
    }

    return @as([]u8, @ptrCast(decrypted))[0..(decrypted.len - padValue - 1)];
}

test "Challenge 1" {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();

    const bytesTest = try binaryDecodeAscii(CHALLENGE1_STR, arena.allocator());
    const base64Test = try base64Encode(bytesTest, arena.allocator());
    try expectEqualStrings(CHALLENGE1_ANSWER, base64Test);
}

test "Challenge 2" {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();

    const b1 = try binaryDecodeAscii(CHALLENGE2_STR1, arena.allocator());
    const b2 = try binaryDecodeAscii(CHALLENGE2_STR2, arena.allocator());
    const ans = try binaryDecodeAscii(CHALLENGE2_ANSWER, arena.allocator());

    const buff = try bufferXOR(b1, b2, arena.allocator());
    try expectEqualSlices(u8, ans, buff);
}

test "Challenge 3" {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();

    const hexBytes = try binaryDecodeAscii(CHALLENGE3_HEX, arena.allocator());
    const best = try findBestKey(hexBytes, arena.allocator(), false);

    try expectEqualStrings(CHALLENGE3_ANSWER, best.str);
}

test "Challenge 4" {
    const file = try std.fs.cwd().openFile(CHALLENGE4_FILENAME, .{});
    defer file.close();

    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var threaded: std.Io.Threaded = .init(allocator);
    defer threaded.deinit();
    const io = threaded.io();

    var readerBuf: [FILE_READER_BUFFER_SIZE]u8 = undefined;
    var fileReader = file.reader(io, &readerBuf);
    var reader = &fileReader.interface;

    var checkBuf = try allocator.alloc(u8, 256);
    var bestLine: []const u8 = undefined;
    var bestLineScore: f32 = 0.0;
    while (try reader.takeDelimiter('\n')) |line| {
        if (line.len > checkBuf.len) {
            checkBuf = try allocator.realloc(checkBuf, line.len * 3 / 2);
        }

        const decodedLine = try binaryDecodeAscii(line, allocator);
        const bestXOR = try findBestKey(decodedLine, allocator, false);

        if (bestXOR.score > bestLineScore) {
            bestLine = bestXOR.str;
            bestLineScore = bestXOR.score;
        }
    }

    try expectEqualStrings(CHALLENGE4_ANSWER, bestLine);
}

test "Challenge 5" {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    const encryptedHex = try keyedXOR(CHALLENGE5_TEXT, CHALLENGE5_KEY, allocator);
    const answerBytes = try binaryDecodeAscii(CHALLENGE5_ANSWER, allocator);

    try expectEqualSlices(u8, answerBytes, encryptedHex);
}

test "Challenge 6" {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    const contents = try std.fs.cwd().readFileAlloc(CHALLENGE6_FILENAME, allocator, .limited(MAX_FILE_SIZE));
    var w: usize = 0;
    for (contents) |c| {
        if (c != '\r' and c != '\n') {
            contents[w] = c;
            w += 1;
        }
    }
    const b64 = contents[0..w];
    const rawContents = try base64Decode(b64, allocator);

    const S = struct { keysize: usize, dist: f32 };
    var keysizeDist: [40]S = undefined;
    for (1..41) |keysize| {
        const numBlockPairs = rawContents.len / (2 * keysize);
        const block1 = try allocator.alloc(u8, keysize);
        const block2 = try allocator.alloc(u8, keysize);
        var normDistSum: f32 = 0.0;

        for (0..numBlockPairs) |i| {
            @memcpy(block1, rawContents[2 * i * keysize .. (2 * i * keysize + keysize)]);
            @memcpy(block2, rawContents[(2 * i * keysize + keysize)..(2 * i * keysize + 2 * keysize)]);
            const dist = try hammingDistance(block1, block2);
            normDistSum += @as(f32, @floatFromInt(dist)) / @as(f32, @floatFromInt(keysize));
        }

        const avgNormDist = normDistSum / @as(f32, @floatFromInt(numBlockPairs));
        keysizeDist[keysize - 1] = .{ .keysize = keysize, .dist = avgNormDist };
    }

    std.mem.sort(S, &keysizeDist, {}, struct {
        fn lessThan(_: void, a: S, b: S) bool {
            return a.dist < b.dist;
        }
    }.lessThan);

    const bestKeysize = keysizeDist[0];
    const key = try allocator.alloc(u8, bestKeysize.keysize);
    var transposedBlock = try allocator.alloc(u8, std.math.divCeil(usize, rawContents.len, bestKeysize.keysize) catch unreachable);
    for (0..bestKeysize.keysize) |i| {
        const keysizeBlockSize = (rawContents.len - i + bestKeysize.keysize - 1) / bestKeysize.keysize;
        for (0..keysizeBlockSize) |j| {
            transposedBlock[j] = rawContents[i + j * bestKeysize.keysize];
        }

        const bestXOR = try findBestKey(transposedBlock[0..keysizeBlockSize], allocator, false);
        key[i] = bestXOR.key;
    }

    try expectEqualStrings("Terminator X: Bring the noise", key);
}

test "Challenge 7" {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    const contents = try std.fs.cwd().readFileAlloc(CHALLENGE7_FILENAME, allocator, .limited(MAX_FILE_SIZE));
    var w: usize = 0;
    for (contents) |c| {
        if (c != '\r' and c != '\n') {
            contents[w] = c;
            w += 1;
        }
    }

    const b64 = contents[0..w];
    const rawContents = try base64Decode(b64, allocator);
    const decrypted = try aes128Decrypt(rawContents, CHALLENGE7_KEY, allocator);
    try expectEqualStrings(CHALLENGE7_FIRST_LINE, decrypted[0..CHALLENGE7_FIRST_LINE.len]);
}
