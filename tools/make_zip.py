"""Build the submission archive required by the brief:

    GroupNumber_EnrollmentNumbers_COALProject.zip
      - .asm / .inc files and the Visual Studio project
      - documentation PDF (+ proposal and source listing)
      - screenshots
      - links.txt (GitHub repository and LinkedIn post)

usage:  python tools/make_zip.py [group-number]
The zip is written next to the project folder (outside the git repository).
Run build.bat and tools/make_docs.py first so the exe and PDFs are current.
"""
import os, sys, zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ENROLLMENT = "01-134251-057"

group = sys.argv[1] if len(sys.argv) > 1 else "XX"
name = f"Group{group}_{ENROLLMENT}_COALProject.zip"
out = os.path.join(os.path.dirname(ROOT), name)

FILES = ["README.md", "links.txt", "build.bat", "NightVault.sln", "NightVault.vcxproj",
         "bin/NightVault.exe", "bin/SDL2.dll", "bin/SDL2_mixer.dll"]
FOLDERS = {"src": (".asm",), "include": (".inc",), "levels": (".txt",),
           "lib": (".lib", ".txt"), "tools": (".py", ".sh"),
           "docs": (".pdf", ".md"), "docs/screenshots": (".png",)}

missing = [f for f in FILES + ["docs/NightVault_Documentation.pdf"]
           if not os.path.exists(os.path.join(ROOT, f))]
if missing:
    sys.exit("missing: " + ", ".join(missing) + "  (run build.bat and tools/make_docs.py)")

count = 0
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    def add(rel):
        global count
        z.write(os.path.join(ROOT, rel), "NightVault/" + rel)
        count += 1
    for f in FILES:
        add(f)
    for folder, exts in FOLDERS.items():
        for f in sorted(os.listdir(os.path.join(ROOT, folder))):
            if f.lower().endswith(exts) and os.path.isfile(os.path.join(ROOT, folder, f)):
                add(f"{folder}/{f}")
print(f"wrote {out}: {count} files, {os.path.getsize(out) // 1024} KB")
