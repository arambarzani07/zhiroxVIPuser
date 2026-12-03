"""Find retired VIP Supabase refs in tracked Git blobs; never print values."""
import argparse
import base64
from collections import Counter
import hashlib
import json
import re
import subprocess
import sys


# SHA-256 of retired project refs. Keep operational URLs and keys out of this gate.
DENY = frozenset({
    "4952307e7ff1c2c0dc49738e34cde641b7b20bb38c7ecb4886a56bbce409acef",
    "7365d9b880a9fd32ea9aeec2fb0d15cdf33bc59bdfd252edca641473b3822eec",
})
FINAL_REF = b"ryzgbajgjctmliwhvezo"
REF = re.compile(rb"(?<![A-Za-z0-9])[a-z0-9]{20}(?![A-Za-z0-9])", re.I)
SUPABASE_HOST = re.compile(rb"(?<![A-Za-z0-9])[a-z0-9]{20}(?=\.(?:functions\.)?supabase\.co(?![A-Za-z0-9.-]))", re.I)
JWT = re.compile(rb"eyJ[A-Za-z0-9_-]{1,512}\.([A-Za-z0-9_-]{1,4096})\.[A-Za-z0-9_-]{16,1024}")


def sha(value):
    return hashlib.sha256(value).hexdigest()


def reasons(blob, denied=DENY):
    kinds = Counter()
    for ref in REF.finditer(blob):
        if sha(ref.group().lower()) in denied:
            kinds["project-ref"] += 1
    for ref in SUPABASE_HOST.finditer(blob):
        value = ref.group().lower()
        if value != FINAL_REF and sha(value) not in denied:
            kinds["non-final-supabase-host"] += 1
    for token in JWT.finditer(blob):
        payload = token.group(1)
        try:
            params = json.loads(base64.urlsafe_b64decode(payload + b"=" * (-len(payload) % 4)))
        except (UnicodeError, ValueError, RecursionError):
            continue
        if isinstance(params, dict):
            ref = params.get("ref")
            if isinstance(ref, str) and sha(ref.lower().encode("utf-8", errors="replace")) in denied:
                kinds["legacy-key-ref"] += 1
    return kinds


def git(*args):
    return subprocess.check_output(["git", *args])


def scan(tree):
    findings = Counter()
    tree_id = git("rev-parse", "--verify", "--end-of-options", tree + "^{tree}").strip().decode()
    entries = git("ls-tree", "-r", "-z", tree_id).split(b"\0")
    cache = {}
    for entry in filter(None, entries):
        metadata, raw_path = entry.split(b"\t", 1)
        _, kind, oid = metadata.split()
        path = raw_path.decode("utf-8", errors="backslashreplace")
        if kind != b"blob":
            # Submodules do not carry scanned Git blobs. Keep them blocked even
            # in inventory mode unless they are unwired and independently audited.
            findings[(path, "unscanned-submodule", "")] += 1
            continue
        if (flag := reasons(raw_path)):
            findings[(path, "filename", "")] += sum(flag.values())
        if oid not in cache:
            raw = git("cat-file", "blob", oid.decode("ascii"))
            match_lines = Counter()
            for line in raw.split(b"\n"):
                for hit, count in reasons(line).items():
                    match_lines[(hit, sha(line))] += count
            cache[oid] = match_lines
        for (hit, digest), count in cache[oid].items():
            findings[(path, hit, digest)] += count
    return findings


def path_report(findings):
    rows = Counter()
    for (path, kind, _), count in findings.items():
        safe = REF.sub(lambda m: b"[retired-ref]" if sha(m.group().lower()) in DENY else m.group(),
                       path.encode("utf-8")).decode("utf-8")
        safe = JWT.sub("[redacted-key]".encode(), safe.encode("utf-8")).decode("utf-8")
        rows[(safe, kind)] += count
    for (path, kind), count in sorted(rows.items()):
        print(f"{json.dumps(path, ensure_ascii=True)}: {kind} x{count}")
    return len({path for path, _ in rows}), sum(rows.values())


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--head", default="HEAD")
    cli.add_argument("--baseline", help="Reviewed base revision: reject any new/changed occurrences")
    args = cli.parse_args()
    if args.head.startswith("-") or (args.baseline and args.baseline.startswith("-")):
        cli.error("provide a Git revision, not an option")
    current = scan(args.head)
    baseline = scan(args.baseline) if args.baseline else Counter()
    blocked = current - baseline
    for key, count in current.items():
        if key[1] == "unscanned-submodule":
            blocked[key] = count
    if blocked:
        count, matches = path_report(blocked)
        noun = "New or changed legacy references" if args.baseline else "Legacy cutover blocked"
        print(f"{noun}: {matches} occurrence(s) across {count} path(s).", file=sys.stderr)
        return 1
    if args.baseline and current:
        print(f"No new references. Strict cutover remains blocked: {sum(current.values())} known occurrences.")
    else:
        print("No tracked legacy database references found.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
