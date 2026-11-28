//! By convention, root.zig is the root source file when making a library.
const std = @import("std");
const Allocator = std.mem.Allocator;
const expectEqualSlices = std.testing.expectEqualSlices;
const expectEqualStrings = std.testing.expectEqualStrings;
const expectError = std.testing.expectError;

const FILE_READER_BUFFER_SIZE: usize = 4096;
const MAX_FILE_SIZE: usize = 2 << 16;

const INVALID: u8 = 0xFF;
const BASE64_ENCODE_MASK: u32 = 0xFC000000;
const BASE64_DECODE_MASK: u32 = 0xFF000000;
const BASE64_ENCODE: []const u8 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
const BASE64_DECODE: [256]u8 = blk: {
    var table = [_]u8{INVALID} ** 256;
    for (BASE64_ENCODE, 0..) |c, i| table[c] = @intCast(i);
    break :blk table;
};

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

        var byteValues: u32 = (@as(u32, BASE64_DECODE[group[0]]) << 26) | (@as(u32, BASE64_DECODE[group[1]]) << 20) | (@as(u32, BASE64_DECODE[group[2]]) << 14) | (@as(u32, BASE64_DECODE[group[3]]) << 8);
        for (0..3) |j| {
            if (group[j + 1] == '=') {
                break;
            }

            const newByte = (byteValues & BASE64_DECODE_MASK) >> 24;
            if (newByte == INVALID) {
                return error.InvalidCharacter;
            }

            decoded[decodedIdx] = @intCast(newByte);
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
