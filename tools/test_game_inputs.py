import tempfile
import unittest
from pathlib import Path
from audit_game_inputs import audit, inspect_pe
import struct

class InputAuditTests(unittest.TestCase):
    def test_missing(self):
        with tempfile.TemporaryDirectory() as d:
            result=audit(Path(d))
            self.assertEqual(len(result["files"]),7)
            self.assertFalse(result["all_inputs_match"])
            self.assertTrue(all(x["status"]=="missing" for x in result["files"]))
    def test_wrong_size(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/"Builds/Release"
            p.mkdir(parents=True)
            (p/"Bioshock.exe").write_bytes(b"bad")
            self.assertEqual(audit(Path(d))["files"][1]["status"],"mismatch")
    def test_malformed(self):
        with self.assertRaises(ValueError):
            inspect_pe(b"MZ"+b"\0"*62)
    def test_minimal_pe(self):
        b=bytearray(1024)
        b[:2]=b"MZ"
        struct.pack_into("<I",b,60,128)
        b[128:132]=b"PE\0\0"
        struct.pack_into("<HH",b,132,0x14c,1)
        struct.pack_into("<H",b,148,224)
        opt=152
        struct.pack_into("<H",b,opt,0x10b)
        struct.pack_into("<I",b,opt+16,0x1000)
        struct.pack_into("<I",b,opt+28,0x400000)
        struct.pack_into("<I",b,opt+60,512)
        struct.pack_into("<I",b,opt+92,16)
        struct.pack_into("<III",b,opt+224+12,0x1000,512,512)
        self.assertEqual(inspect_pe(bytes(b))["entry_rva"],"0x1000")
        self.assertEqual(inspect_pe(bytes(b))["imports"],[])

if __name__=="__main__":
    unittest.main()
