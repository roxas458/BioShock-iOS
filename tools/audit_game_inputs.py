#!/usr/bin/env python3
"""Read-only local PE32 input audit. No binary execution or extraction."""
import argparse
import hashlib
import json
from pathlib import Path
import struct

PINS = Path(__file__).resolve().parents[1] / "config/game-inputs.json"

def inspect_pe(data):
    def u16(o):
        return struct.unpack_from("<H", data, o)[0]
    def u32(o):
        return struct.unpack_from("<I", data, o)[0]
    if len(data) < 64 or data[:2] != b"MZ":
        raise ValueError("not a DOS/PE file")
    pe = u32(60)
    if pe > len(data)-24 or data[pe:pe+4] != b"PE\0\0":
        raise ValueError("invalid PE signature")
    sections, optsize = u16(pe+6), u16(pe+20)
    opt = pe+24
    if u16(pe+4) != 0x14c or not 1 <= sections <= 96 or optsize < 112 or opt+optsize+sections*40 > len(data) or u16(opt) != 0x10b:
        raise ValueError("unsupported or malformed x86 PE32")
    table = opt+optsize
    ranges = []
    for i in range(sections):
        s = table+i*40
        va, rawsize, raw = u32(s+12), u32(s+16), u32(s+20)
        if rawsize and (raw > len(data) or rawsize > len(data)-raw):
            raise ValueError("section exceeds file")
        ranges.append((va, rawsize, raw))
    def offset(rva, count=1):
        for va, size, raw in ranges:
            if va <= rva and rva-va <= size-count:
                return raw+rva-va
        if rva < u32(opt+60) and rva+count <= min(len(data), u32(opt+60)):
            return rva
        raise ValueError("unmapped RVA")
    def cstring(rva):
        start = offset(rva)
        for n in range(512):
            at = offset(rva+n)
            if at != start+n:
                raise ValueError("non-contiguous string")
            if data[at] == 0:
                return data[start:at].decode("ascii")
        raise ValueError("unterminated import name")
    imports = []
    if u32(opt+92) >= 2:
        irva, isize = u32(opt+104), u32(opt+108)
        if irva:
            terminated = False
            for n in range(min(isize//20, 4096)):
                d = offset(irva+20*n,20)
                original, stamp, chain, name, first = struct.unpack_from("<IIIII",data,d)
                if not any((original,stamp,chain,name,first)):
                    terminated = True
                    break
                if not name or not (original or first):
                    raise ValueError("invalid import descriptor")
                dll = cstring(name)
                symbols = []
                for k in range(16384):
                    thunk = u32(offset((original or first)+k*4,4))
                    if not thunk:
                        break
                    symbols.append("#"+str(thunk&0xffff) if thunk&0x80000000 else cstring(thunk+2))
                else:
                    raise ValueError("unterminated import thunk")
                imports.append({"dll":dll,"symbols":symbols})
            if not terminated:
                raise ValueError("unterminated import directory")
    return {"machine":"x86 PE32","image_base":hex(u32(opt+28)),
            "entry_rva":hex(u32(opt+16)),"imports":imports,
            "limitations":"ordinary import table only; delay loads and runtime resolution not covered"}

def audit(root):
    pins=json.loads(PINS.read_text(encoding="utf-8"))
    results=[]
    for pin in pins["files"]:
        path=root/pin["path"]
        result={"path":pin["path"]}
        try:
            if not path.is_file():
                result["status"]="missing"
            elif path.stat().st_size != pin["size"]:
                result["status"]="mismatch"
                result["reason"]="size"
            else:
                data=path.read_bytes()
                if len(data)!=pin["size"] or hashlib.sha256(data).hexdigest()!=pin["sha256"]:
                    result["status"]="mismatch"
                    result["reason"]="sha256"
                else:
                    result["pe"]=inspect_pe(data)
                    result["status"]="matched"
        except (OSError,ValueError,struct.error) as error:
            result["status"]="error"
            result["reason"]=str(error)
        results.append(result)
    return {"edition":pins["edition"],"files":results,
            "all_inputs_match":all(r["status"]=="matched" for r in results),
            "game_boot_verified":False}

def main():
    p=argparse.ArgumentParser()
    p.add_argument("game_root",type=Path)
    p.add_argument("--out",type=Path,required=True)
    args=p.parse_args()
    report=audit(args.game_root)
    args.out.write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
    print("Matched:",sum(r["status"]=="matched" for r in report["files"]),"/",len(report["files"]))
    return 0 if report["all_inputs_match"] else 1

if __name__=="__main__":
    raise SystemExit(main())
