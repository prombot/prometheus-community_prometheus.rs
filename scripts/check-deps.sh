#!/usr/bin/env bash
# Verifies PROM-116 one-way dependency boundaries:
# - Workspace members under crates/ and monolith/ must not depend on distributed/.
# - Workspace members under crates/ and monolith/ must not depend on cloud object-store SDKs.

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

cargo metadata --format-version 1 --all-features | python3 -c '
import json, os, subprocess, sys

meta = json.load(sys.stdin)
ws_root = os.path.realpath(meta["workspace_root"])
packages = {p["id"]: p for p in meta["packages"]}
ws_members = set(meta["workspace_members"])

forbidden_external = {
    "aws-sdk-s3",
    "google-cloud-storage",
    "azure_storage_blobs",
}

# DataFusion depends on object_store unconditionally for its core trait and
# local filesystem layer, so allow the base crate and forbid its cloud backend
# features instead.
forbidden_features = {
    "object_store": {
        "aws",
        "aws-base",
        "azure",
        "azure-base",
        "cloud",
        "cloud-base",
        "gcp",
        "gcp-base",
        "http",
        "http-base",
    },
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
    feature_checked = set()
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
        if dep_name in forbidden_features:
            feature_checked.add(dep_name)
        stack.extend(nodes.get(dep, []))

    if feature_checked:
        # Resolve features per guarded crate with cargo tree because workspace-wide
        # cargo metadata unifies features across distributed/ and core crates.
        out = subprocess.check_output(
            [
                "cargo",
                "tree",
                "-p",
                root_name,
                "--all-features",
                "--target",
                "all",
                "--prefix",
                "none",
                "--format",
                "{p}\t{f}",
            ],
            text=True,
        )
        bad_by_crate = {}
        for line in out.splitlines():
            if "\t" not in line:
                continue
            pkg_spec, feat_str = line.removesuffix(" (*)").split("\t", 1)
            dep_name = pkg_spec.split(" ", 1)[0]
            if dep_name not in feature_checked:
                continue
            enabled = {f.strip() for f in feat_str.split(",") if f.strip()}
            bad = enabled & forbidden_features[dep_name]
            if bad:
                bad_by_crate.setdefault(dep_name, set()).update(bad)
        for dep_name, bad in sorted(bad_by_crate.items()):
            feats = ", ".join(sorted(bad))
            errors.append(
                f"{root_name} must not enable cloud features on {dep_name}: {feats}"
            )

if errors:
    for err in errors:
        print(f"ERROR: {err}", file=sys.stderr)
    sys.exit(1)

print(f"OK: checked {len(guarded_ids)} monolith/core workspace crate(s).")
'
