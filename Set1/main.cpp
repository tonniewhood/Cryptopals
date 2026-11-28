
#include <bitset>
#include <cstdint>
#include <iostream>
#include <memory>
#include <string.h>

static constexpr char base64Mapping[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
static constexpr char TEST_STR[] = "49276d206b696c6c696e6720796f757220627261696e206c696b65206120706f69736f6e6f7573206d757368726f6f6d"; 
static constexpr size_t MAX_STRLEN = 4096;
static constexpr uint32_t BASE64_MASK = 0x3F;

/**
 * @brief Base64 encodes a hex string
 * 
 * @param hex - The hex string to encode
 *  
 * @return The base64 encoded string
 */
std::string base64Encode(const std::unique_ptr<uint8_t> hex) {

    size_t hexLen = strnlen(reinterpret_cast<const char*>(hex.get()), MAX_STRLEN);
    std::string base64Str(((hexLen + 2) / 3) * 4, '\0');

    for (size_t hexIdx = 0, base64Idx = 0; hexIdx < hexLen; hexIdx += 3) {
        uint32_t bytes =
            hex.get()[hexIdx] |
            ((hexIdx+1 < hexLen) ? hex.get()[hexIdx+1] : uint8_t{0}) << 8 |
            ((hexIdx+2 < hexLen) ? hex.get()[hexIdx+2] : uint8_t{0}) << 16;

        size_t nextIdx = hexIdx + 3;
        size_t numPadding = nextIdx <= hexLen ? 0 : nextIdx - hexLen;
        for (size_t j = 0; j < 4; j++) {
            base64Str[base64Idx++] = j < 4 - numPadding ? base64Mapping[bytes & BASE64_MASK] : '=';
            bytes >>= 6;
        }
    }

    return base64Str;
}

/**
 * @brief Binary decodes an ASCII string
 * 
 * @param hexStr - The hex string to decode
 * 
 * @throw std::invalid_argument - if the input hex string isn't a valid hex string
 * 
 * @return a unique_ptr to the allocated string.
 */

int main(int argc, char *argv[]) {

    std::cout << "Yeet" << std::endl;

    return 0;
}