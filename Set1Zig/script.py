
import numpy as np

from functools import reduce


def addGF(a, b):
    """Add two elements in GF(2^8)"""
    return a ^ b

def xTimes(a):
    shifted = (a << 1) & 0xFE
    return shifted if not a & 0x80 else shifted ^ 0b00011011

def mulGF(a, b):
    """Multiply two elements in GF(2^8)"""
    p = 0
    for _ in range(8):
        if b & 1:
            p ^= a
        a = xTimes(a)
        b >>= 1
    return p

def deg(p):
    return p.bit_length() - 1

def poly_divmod(a, b):
    """Polynomial long division over GF(2): returns (quotient, remainder)."""
    q = 0
    while a and deg(a) >= deg(b):
        shift = deg(a) - deg(b)
        q ^= 1 << shift      # add x^shift to the quotient
        a ^= b << shift      # subtract (XOR) shifted divisor
    return q, a

def clmul(a, b):
    """Carry-less multiply (polynomial multiply, no reduction)."""
    r = 0
    while b:
        if b & 1:
            r ^= a
        a <<= 1
        b >>= 1
    return r

def invGF(b):
    """Find the multiplicative inverse of an element in GF(2^8)"""
    if b == 0:
        return 0
    
    # Use Extended Euclidean Algorithm to find the multiplicative inverse in GF(2^8)
    r0, r1 = 0x11b, b
    t0, t1 = 0, 1
    while r1 != 0:
        q, r = poly_divmod(r0, r1)
        r0, r1 = r1, r
        t0, t1 = t1, t0 ^ clmul(q, t1)
    return t0 % 256

def rotl8(x, n):
    return ((x << n) | (x >> (8 - n))) & 0xFF

def affine_rot(b):
    return b ^ rotl8(b, 1) ^ rotl8(b, 2) ^ rotl8(b, 3) ^ rotl8(b, 4) ^ 0x63

def sbox(byte):
    """Compute the AES S-box value for a given byte."""
    return affine_rot(invGF(byte))

inv_sbox = [0] * 256
for i in range(256):
    if i % 16 == 0:
        print()
    inv_sbox[sbox(i)] = i
    print(f"0x{sbox(i):02X}", end=", ")
    
print("\n")

for i in range(256):
    if i % 16 == 0:
        print()
    print(f"0x{inv_sbox[i]:02X}", end=", ")
    
print()