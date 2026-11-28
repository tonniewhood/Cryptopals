
# from math import ceil

# my_array = [x for x in range(42)]

# keysize = 3
# block = [0 for _ in range(ceil(len(my_array) / keysize))]
# print(f"Block size: {ceil(len(my_array) / keysize)}")
# print(f"Standard: {keysize} + {len(my_array)} % -{keysize} --> {keysize + len(my_array) % -keysize}")
# for i in range(keysize):
#     this_block_length = len(block) if (i + 1) <= (keysize + len(my_array) % -keysize) else len(block) - 1
#     for j in range(this_block_length):
#         block[j] = my_array[i + j * keysize]
#     print(f"Block {i+1} length: {this_block_length}")
#     print(f"\tcontents: {block[:this_block_length]}\n")
    

thing = [x for x in range(100)]

keysize = 3
num_block_pairs = len(thing) // (2 * keysize)
b1 = [0 for _ in range(keysize)]
b2 = [0 for _ in range(keysize)]

for i in range(num_block_pairs):
    b1 = thing[i * 2 * keysize : i * 2 * keysize + keysize]
    b2 = thing[i * 2 * keysize + keysize : i * 2 * keysize + 2 * keysize]
    print(f"Block pair {i+1}:")
    print(f"\tb1: {b1}")
    print(f"\tb2: {b2}\n")
