import os, pathlib, re, sys
# usage: stamp-version.py <file> ; env VERSION
p = pathlib.Path(sys.argv[1]); t = p.read_text()
t2 = re.sub(r"CURRENT_VERSION\s*=\s*['\"][^'\"]*['\"]", "CURRENT_VERSION = \"" + os.environ["VERSION"] + "\"", t, count=1)
assert t2 != t, "CURRENT_VERSION stamp failed"
p.write_text(t2); print("stamped", sys.argv[1], os.environ["VERSION"])
