import unittest,tempfile
from pathlib import Path
import bentopower as bp

class Power(unittest.TestCase):
    def setUp(self):
        f=tempfile.TemporaryDirectory()
        self.addCleanup(f.cleanup)
        self.root=Path(f.name)
        self.b=self.root/"BAT0"
        self.b.mkdir()
        (self.b/"type").write_text("Battery")
        (self.b/"capacity").write_text("83")
        self.start=self.b/bp.START
        self.end=self.b/bp.END
    def test_missing(self):
        self.assertEqual(bp.batteries(self.root),[self.b])
        self.assertEqual(bp.reading(self.b)["charge"],83)
        self.assertIsNone(bp.reading(self.b)["health"])
        with self.assertRaises(ValueError):bp.set_range(self.b,60,70)
    def test_end_only(self):
        self.end.write_text("100")
        bp.set_range(self.b,None,70)
        self.assertEqual(self.end.read_text().strip(),"70")
        self.assertFalse(self.start.exists())
    def test_restore(self):
        self.start.write_text("90")
        self.end.write_text("100")
        bp.set_range(self.b,60,70)
        self.assertEqual(bp.limits(self.b),(60,70))
        bp.set_range(self.b,90,100)
        self.assertEqual(bp.limits(self.b),(90,100))
        with self.assertRaises(ValueError):bp.set_range(self.b,80,70)
    def test_nonrestorable_originals(self):
        for low, high in [(None,0),(70,70),(75,60),(80,101)]:
            if low is not None:
                self.start.write_text(str(low))
            self.end.write_text(str(high))
            with self.assertRaises(ValueError):
                bp.set_range(self.b,None if low is None else 60,70)
            self.assertEqual(bp.limits(self.b),(low,high))
    def test_rollback(self):
        self.start.write_text("90")
        self.end.write_text("100")
        def fail(p,v):
            if p==self.end and v==70:raise OSError("refused")
            bp.put(p,v)
        with self.assertRaises(OSError):bp.set_range(self.b,60,70,fail)
        self.assertEqual(bp.limits(self.b),(90,100))
    def test_lid(self):
        p=self.root/"test.conf"
        p.write_text("original")
        with self.assertRaises(FileExistsError):bp.lid(p,True)
        self.assertEqual(p.read_text(),"original")
        p.unlink()
        bp.lid(p,True)
        self.assertIn("HandleLidSwitchExternalPower=ignore",p.read_text())
        self.assertNotIn("HandleLidSwitch=ignore",p.read_text())
        bp.lid(p,False)
        self.assertFalse(p.exists())
if __name__=="__main__":unittest.main()
