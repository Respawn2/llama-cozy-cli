#!/usr/bin/env python3
"""mkgguf.py ARCH SIZE FILE — write a fake GGUF whose header says general.architecture=ARCH."""
import struct, sys
arch, size, path = sys.argv[1], int(sys.argv[2]), sys.argv[3]
key, val = b"general.architecture", arch.encode()
head = (b"GGUF" + struct.pack("<IQQ", 3, 0, 1) + struct.pack("<Q", len(key)) + key
        + struct.pack("<I", 8) + struct.pack("<Q", len(val)) + val)
open(path, "wb").write(head + b"\0" * max(0, size - len(head)))
