"""Put your GitHub username into every file that contains the repository link.

    python tools/set_github.py <github-username>

Replaces YOUR-GITHUB-USERNAME in src/*.asm, include/*.inc, README.md,
docs/LINKEDIN_POST.md and tools/make_docs.py. Run tools/make_docs.py
afterwards to rebuild the PDFs.
"""
import glob, os, sys

PLACEHOLDER = "YOUR-GITHUB-USERNAME"
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))

if len(sys.argv) != 2:
    sys.exit(__doc__)
user = sys.argv[1].strip().lstrip("@")
files = (glob.glob(os.path.join(ROOT, "src", "*.asm")) + glob.glob(os.path.join(ROOT, "include", "*.inc"))
         + [os.path.join(ROOT, p) for p in ("README.md", "docs/LINKEDIN_POST.md", "tools/make_docs.py")])
changed = 0
for f in files:
    if not os.path.exists(f):
        continue
    with open(f, encoding="latin-1") as h:
        text = h.read()
    if PLACEHOLDER in text:
        with open(f, "w", encoding="latin-1", newline="") as h:
            h.write(text.replace(PLACEHOLDER, user))
        changed += 1
print(f"updated {changed} files with https://github.com/{user}/NightVault")
