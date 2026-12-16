"""Check store/listing.md's fields against Apple's length limits (run: python3 store/check_listing.py)."""
import re, sys, pathlib

LIMITS = {"Name": 30, "Subtitle": 30, "Promotional text": 170, "Description": 4000, "Keywords": 100}
text = (pathlib.Path(__file__).parent / "listing.md").read_text()
sections = dict(re.findall(r"^## ([^\n(]+?)(?: \([^)]*\))?\n(.*?)(?=^## |\Z)", text, re.S | re.M))
bad = 0
for field, limit in LIMITS.items():
    body = sections[field].strip()
    n = len(body)
    ok = n <= limit and n > 0
    if field == "Keywords":
        ok = ok and " " not in body and "\n" not in body
    print(f"{'ok ' if ok else 'BAD'} {field}: {n}/{limit}")
    bad += not ok
sys.exit(bad)
