"""atomic_write follows links (a dotfile in a dotfiles folder stays linked) and
keeps an existing file's permissions. Usage: atomic_write_links.py <module.py>"""
import os, sys, tempfile, importlib.util
from pathlib import Path
spec = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(spec)
sys.path.insert(0, str(Path(sys.argv[1]).parent)); sys.path.insert(0, str(Path(sys.argv[1]).parent.parent))
spec.loader.exec_module(m)
aw = getattr(m, "atomic_write")
d = Path(tempfile.mkdtemp())
real = d / "dotfiles" / "bashrc"; real.parent.mkdir(); real.write_text("old\n"); os.chmod(real, 0o600)
link = d / ".bashrc"; link.symlink_to(real)
aw(link, "new\n")
r = [("link kept", link.is_symlink()), ("real file updated", real.read_text() == "new\n"),
     ("permissions kept", (real.stat().st_mode & 0o777) == 0o600)]
aw(d / "fresh", "x\n"); r.append(("new file 0644", (os.stat(d / "fresh").st_mode & 0o777) == 0o644))
print(" ".join(f"{n}={'ok' if v else 'FAIL'}" for n, v in r)); sys.exit(0 if all(v for _, v in r) else 1)
