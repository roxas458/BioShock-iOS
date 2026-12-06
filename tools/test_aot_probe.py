import unittest
from generate_aot_probe import translate, FIXTURE

class AOTTests(unittest.TestCase):
    def test_fixture(self):
        self.assertIn("return eax;", translate(FIXTURE))
    def test_reject_unsupported(self):
        for code in (b"", bytes.fromhex("b8 00000000 90 c3"), bytes.fromhex("b8 00000000"), bytes.fromhex("b8 00"), FIXTURE + b"\x00", bytes.fromhex("b8 00000000 b8 00000000 c3")):
            with self.subTest(code=code):
                with self.assertRaises(ValueError):
                    translate(code)
    def test_wraparound_source(self):
        self.assertIn("UINT32_C(4294967295)", translate(bytes.fromhex("b8 ffffffff 05 01000000 c3")))

if __name__ == "__main__":
    unittest.main()
