import unittest
from dll_dependency_report import summarize

class DLLDependencyTests(unittest.TestCase):
    def test_group_names_and_ordinals(self):
        report={"files":[{"path":"a.exe","pe":{"imports":[{"dll":"KERNEL32.dll","symbols":["ReadFile","#2"]}]}},
                         {"path":"b.dll","pe":{"imports":[{"dll":"kernel32.dll","symbols":["ReadFile","CreateThread"]}]}}]}
        result=summarize(report)
        self.assertEqual(result["module_count"],1)
        row=result["modules"][0]
        self.assertEqual(row["consumers"],["a.exe","b.dll"])
        self.assertEqual(row["ordinal_imports"],["#2"])
        self.assertEqual(row["named_imports"],["CreateThread","ReadFile"])
        self.assertEqual(row["partial_host_service_candidates"],["ReadFile"])
        self.assertEqual(row["status"],"unbound")
        self.assertEqual(result["bound_modules"],0)
    def test_missing_audit(self):
        self.assertEqual(summarize({"files":[]})["module_count"],0)
        self.assertFalse(summarize({})["game_boot_verified"])
if __name__=="__main__":
    unittest.main()
