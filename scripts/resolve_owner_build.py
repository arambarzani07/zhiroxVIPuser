"""Resolve a fresh Owner build while retaining the latest User build as a floor."""
import json
import sys
from pathlib import Path


def read_build(path, edition):
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    build = data["build_number"]
    if data.get("edition") != edition or type(build) is not int or build <= 0:
        raise ValueError(f"invalid {edition} release manifest")
    return build


def resolve_owner_build(user_build, previous_owner_build):
    return max(user_build, previous_owner_build + 1)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: resolve_owner_build.py USER_MANIFEST OWNER_MANIFEST")
    print(resolve_owner_build(read_build(sys.argv[1], "user"), read_build(sys.argv[2], "owner")))
