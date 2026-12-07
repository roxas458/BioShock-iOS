#!/usr/bin/env python3
"""Group ordinary PE imports; never treat an inventory as a resolved DLL."""
import argparse
import json
from pathlib import Path
from classify_imports import classify

def summarize(report):
    grouped = {}
    for item in classify(report)["imports"]:
        key = item["dll"].lower()
        row = grouped.setdefault(key, {"dll":key,"consumers":set(),"symbols":set(),"partial":set()})
        row["consumers"].add(item["module"])
        row["symbols"].add(item["symbol"])
        if item["status"] == "partial_host_service":
            row["partial"].add(item["symbol"])
    rows=[]
    for key in sorted(grouped):
        r=grouped[key]
        rows.append({"dll":key,"consumers":sorted(r["consumers"]),
                     "named_imports":sorted(s for s in r["symbols"] if not s.startswith("#")),
                     "ordinal_imports":sorted(s for s in r["symbols"] if s.startswith("#")),
                     "partial_host_service_candidates":sorted(r["partial"]),
                     "status":"unbound"})
    return {"modules":rows,"module_count":len(rows),"bound_modules":0,
            "game_boot_verified":False,"scope":"ordinary PE imports only; no delay imports or dynamic resolution"}

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("audit",type=Path)
    parser.add_argument("--out",type=Path,required=True)
    args=parser.parse_args()
    args.out.write_text(json.dumps(summarize(json.loads(args.audit.read_text(encoding="utf-8"))),indent=2)+"\n",encoding="utf-8")
if __name__=="__main__":
    main()
