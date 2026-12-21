"""Host configuration regression tests; never invokes the prover or QEMU."""
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import candidate_build
from proof_threads import proof_threads


class ThreadTests(unittest.TestCase):
    def test_auto_uses_affinity(self):
        with patch.dict(os.environ, {}, clear=True), patch("os.sched_getaffinity", return_value={3, 7, 11}):
            self.assertEqual(proof_threads(), 3)

    def test_auto_fallback(self):
        with patch.dict(os.environ, {"RATTLE_THREADS": "auto"}), patch("os.sched_getaffinity", side_effect=OSError), patch("os.cpu_count", return_value=22):
            self.assertEqual(proof_threads(), 22)

    def test_explicit_worker_count(self):
        for value in ("1", "2", "12", "22", "128"):
            with self.subTest(value=value), patch.dict(os.environ, {"RATTLE_THREADS": value}):
                self.assertEqual(proof_threads(), int(value))

    def test_reject_bad_settings(self):
        for value in ("", "0", "-1", "2.5", "01", " 8", "8 ", "1;echo", "9"*100):
            with self.subTest(value=value), patch.dict(os.environ, {"RATTLE_THREADS": value}):
                with self.assertRaises(ValueError):
                    proof_threads()

    def test_candidate_proof_options(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, {"RATTLE_THREADS": "22"}):
            out = Path(tmp)
            (out/"logic.args").write_text("std=/src/std\n")
            args = candidate_build.proof_options(out, "testcore")
            self.assertEqual(args[:2], ["--threads", "22"])
            self.assertIn("--logic-hashes", args)
            self.assertEqual(args[-2:], ["--logic", "std=/src/std"])


if __name__ == "__main__":
    unittest.main()
