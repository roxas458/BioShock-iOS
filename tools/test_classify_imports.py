import unittest
from classify_imports import classify
class ImportClassificationTests(unittest.TestCase):
    def test_partial_not_linked(self):
        report={"files":[{"path":"fixture.exe","pe":{"imports":[{"dll":"KERNEL32.dll","symbols":["ReadFile","CreateThread","#5"]},{"dll":"other.dll","symbols":["ReadFile"]}]}}]}
        result=classify(report)
        self.assertEqual(result["total"],4)
        self.assertEqual(result["partial_host_service"],1)
        self.assertEqual(result["linked_win32_exports"],0)
        self.assertFalse(result["game_boot_verified"])
    def test_missing_data(self):
        self.assertEqual(classify({"files":[{"status":"missing"}]})["total"],0)
if __name__=="__main__":
    unittest.main()
