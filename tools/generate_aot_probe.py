#!/usr/bin/env python3
"""AOT proof of concept for an ORIGINAL synthetic x86 leaf function.
Not a PE loader, general lifter, or BioShock executable translator.
Supported straight-line subset: mov eax,imm32; add/sub/xor eax,imm32; ret.
No flags, branches, memory, imports, or other registers are modeled.
"""
import argparse
from pathlib import Path

FIXTURE = bytes.fromhex("b8 2a000000 05 17000000 35 ff000000 2d 04000000 c3")
OPS = {0x05: "+", 0x2d: "-", 0x35: "^"}

def translate(code):
    if len(code) > 4096 or not code or code[0] != 0xb8:
        raise ValueError("Expected bounded mov eax immediate function")
    lines = ["#include \"NativeProbe.h\"", "", "uint32_t bs_aot_probe(void) {"] 
    i = 0
    while i < len(code):
        op = code[i]
        i += 1
        if op == 0xc3:
            if i != len(code):
                raise ValueError("Trailing bytes after return")
            lines += ["    return eax;", "}", ""]
            return "\n".join(lines)
        if i + 4 > len(code) or (op != 0xb8 and op not in OPS):
            raise ValueError("Truncated or unsupported instruction")
        value = int.from_bytes(code[i:i+4], "little")
        i += 4
        if op == 0xb8:
            if i != 5:
                raise ValueError("Repeated mov is not supported")
            lines.append(f"    uint32_t eax = UINT32_C({value});")
        else:
            lines.append(f"    eax = (uint32_t)(eax {OPS[op]} UINT32_C({value}));")
    raise ValueError("Missing return")

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    output = Path(__file__).resolve().parents[1] / "Sources/NativeProbe/GeneratedProbe.c"
    generated = translate(FIXTURE)
    if args.check:
        if output.read_text(encoding="utf-8") != generated:
            raise SystemExit("Generated fixture is stale")
    else:
        output.write_text(generated, encoding="utf-8")

if __name__ == "__main__":
    main()
