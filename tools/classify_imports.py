#!/usr/bin/env python3
"""Categorize ordinary PE imports from audit_game_inputs.py. No API is
reported as linked: candidate means a partial host service exists."""
import argparse
import json
from pathlib import Path

CANDIDATES = {
    "CreateFileA","CreateFileW","ReadFile","CloseHandle","GetFileSize","GetFileSizeEx",
    "SetFilePointer","SetFilePointerEx","GetLastError","VirtualAlloc","GetTickCount",
    "GetTickCount64","QueryPerformanceCounter","QueryPerformanceFrequency"
}
def classify(report):
    result=[]
    for module in report.get("files", []):
        for library in module.get("pe", {}).get("imports", []):
            dll=library["dll"]
            for symbol in library["symbols"]:
                status="partial_host_service" if dll.lower() in ("kernel32.dll","kernelbase.dll") and symbol in CANDIDATES else "unimplemented_or_unassessed"
                result.append({"module":module["path"],"dll":dll,"symbol":symbol,"status":status})
    return {"imports":result,"total":len(result),
            "partial_host_service":sum(x["status"]=="partial_host_service" for x in result),
            "linked_win32_exports":0,"game_boot_verified":False,
            "note":"Ordinary imports only; partial services are not exact Win32 implementations."}
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("audit",type=Path)
    parser.add_argument("--out",type=Path,required=True)
    args=parser.parse_args()
    args.out.write_text(json.dumps(classify(json.loads(args.audit.read_text(encoding="utf-8"))),indent=2)+"\n",encoding="utf-8")
if __name__=="__main__":
    main()
