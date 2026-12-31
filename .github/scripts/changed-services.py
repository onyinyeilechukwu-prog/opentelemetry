#!/usr/bin/env python3
"""Print, as JSON, which services need building.

Usage: changed-services.py <base-commit> <head-commit> [--all]

A service needs building when a file inside its Dockerfile's folder changed, or when pb/
(the shared message definitions many services copy in) changed. With --all, or when the
base commit is unknown (first push), every service is listed.
"""
import json
import os
import subprocess
import sys

# The 16 services built from our Dockerfiles (names as in compose.yaml)
SERVICES = [
    "ad", "cart", "checkout", "currency", "email", "flagd-ui", "frontend", "frontend-proxy",
    "image-provider", "load-generator", "payment", "product-catalog", "quote",
    "recommendation", "shipping", "telemetry-docs",
]


def service_folders():
    """Map each service to the folder that holds its Dockerfile, from compose.yaml."""
    out = subprocess.run(
        ["docker", "compose", "config", "--format", "json"],
        check=True, capture_output=True, text=True,
    ).stdout
    services = json.loads(out)["services"]
    root = os.getcwd()
    folders = {}
    for name in SERVICES:
        build = services[name]["build"]
        dockerfile = os.path.join(build["context"], build.get("dockerfile", "Dockerfile"))
        folders[name] = os.path.relpath(os.path.dirname(dockerfile), root) + "/"
    return folders


def main():
    base, head = sys.argv[1], sys.argv[2]
    build_all = "--all" in sys.argv[3:]
    unknown_base = set(base) == {"0"} or not base
    if build_all or unknown_base:
        print(json.dumps(SERVICES))
        return

    changed = subprocess.run(
        ["git", "diff", "--name-only", base, head],
        check=True, capture_output=True, text=True,
    ).stdout.split()

    if any(path.startswith("pb/") for path in changed):
        print(json.dumps(SERVICES))
        return

    folders = service_folders()
    result = [s for s in SERVICES if any(p.startswith(folders[s]) for p in changed)]
    print(json.dumps(result))


if __name__ == "__main__":
    main()
