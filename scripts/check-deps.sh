#!/usr/bin/env bash
# Verifies PROM-116 one-way dependency boundaries:
# - Workspace members under crates/ and monolith/ must not depend on distributed/.
# - Workspace members under crates/ and monolith/ must not depend on cloud object-store SDKs.

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

cargo metadata --format-version 1 | python3 -c '
import json, os, sys

meta = json.load(sys.stdin)
ws_root = os.path.realpath(meta["workspace_root"])
packages = {p["id"]: p for p in meta["packages"]}
ws_members = set(meta["workspace_members"])

forbidden_external = {
    "object_store",
    "aws-sdk-s3",
    "google-cloud-storage",
    "azure_storage_blobs",
}

def rel_manifest_dir(pkg):
    rel = os.path.relpath(os.path.realpath(pkg["manifest_path"]), ws_root)
    return rel.replace("\\", "/")

distributed_ids = {
    pid for pid in ws_members
    if rel_manifest_dir(packages[pid]).startswith("distributed/")
}

guarded_ids = [
    pid for pid in ws_members
    if rel_manifest_dir(packages[pid]).startswith(("crates/", "monolith/"))
]

nodes = {n["id"]: n["dependencies"] for n in meta["resolve"]["nodes"]}

errors = []
for root in guarded_ids:
    root_name = packages[root]["name"]
    seen = set()
    stack = list(nodes.get(root, []))
    while stack:
        dep = stack.pop()
        if dep in seen:
            continue
        seen.add(dep)
        dep_name = packages[dep]["name"]
        if dep in distributed_ids:
            errors.append(f"{root_name} must not depend on distributed crate {dep_name}")
        if dep_name in forbidden_external:
            errors.append(f"{root_name} must not depend on cloud object-store SDK {dep_name}")
        stack.extend(nodes.get(dep, []))

if errors:
    for err in errors:
        print(f"ERROR: {err}", file=sys.stderr)
    sys.exit(1)

print(f"OK: checked {len(guarded_ids)} monolith/core workspace crate(s).")
'
