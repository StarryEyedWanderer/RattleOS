#!/usr/bin/env python3
"""Host-side disk safety tests; no emulator or real disk required."""
import os,tempfile,unittest
from pathlib import Path
from storage_build import open_disk,HEADER,SIZE

class DiskTest(unittest.TestCase):
    def test_create_reopen(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"lab.img"
            fd=open_disk(p)
            try:
                self.assertEqual(os.fstat(fd).st_size,SIZE)
                self.assertEqual(os.pread(fd,512,0),HEADER)
                self.assertEqual(os.pwrite(fd,b"persistent",512),10)
                os.fsync(fd)
                with self.assertRaises(BlockingIOError):open_disk(p)
            finally:os.close(fd)
            fd=open_disk(p)
            try:self.assertEqual(os.pread(fd,10,512),b"persistent")
            finally:os.close(fd)
    def test_refuse_bad_header_or_size(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"lab.img";p.write_bytes(b"not the lab")
            with self.assertRaises(RuntimeError):open_disk(p)
            self.assertEqual(p.read_bytes(),b"not the lab")
    def test_refuse_link(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"lab.img";target=Path(tmp)/"other"
            target.write_bytes(b"untouched");p.symlink_to(target)
            with self.assertRaises(RuntimeError):open_disk(p)
            self.assertEqual(target.read_bytes(),b"untouched")
            p.unlink();os.link(target,p)
            with self.assertRaises(RuntimeError):open_disk(p)
            self.assertEqual(target.read_bytes(),b"untouched")
    def test_refuse_symlink_parent(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp);(p/"dir").mkdir();(p/"link").symlink_to(p/"dir")
            with self.assertRaises(RuntimeError):open_disk(p/"link/lab.img")
            self.assertFalse((p/"dir/lab.img").exists())
if __name__=="__main__":unittest.main()
