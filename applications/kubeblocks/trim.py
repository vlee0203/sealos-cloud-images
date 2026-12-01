#!/usr/bin/env python3
"""Trim KubeBlocks addon chart values to the selected service versions.

Usage: trim.py <addon> <values.yaml> <output.yaml>

Only the versions that are embedded in the KubeBlocks cluster image are
kept, so the Addon ComponentVersions never advertise an image that cannot
be pulled offline.
"""

import sys

import yaml

KEEP = {
    "mongodb": {"5": "5.0.29", "6": "6.0.27", "7": "7.0.28", "8": "8.0.17"},
    "postgresql": {"14": "14.18.0", "15": "15.13.0", "16": "16.9.0"},
    "redis": {"7": "7.4.7", "8": "8.4.0"},
    "etcd": {"3.5": "3.5.15", "3.6": "3.6.1"},
}


def trim_mongodb(values):
    out = []
    for entry in values["versions"]:
        if entry["major"] in KEEP["mongodb"]:
            target = KEEP["mongodb"][entry["major"]]
            entry["minors"] = [m for m in entry["minors"] if m[0] == target]
            out.append(entry)
    values["versions"] = out


def trim_postgresql(values):
    out = []
    for entry in values["versions"]:
        if entry["major"] in KEEP["postgresql"]:
            target = KEEP["postgresql"][entry["major"]]
            entry["serviceVersion"] = target
            entry["minors"] = [m for m in entry["minors"] if m["version"] == target]
            out.append(entry)
    values["versions"] = out


def trim_redis(values):
    out = []
    for entry in values["redisVersions"]:
        if entry["major"] in KEEP["redis"]:
            target = KEEP["redis"][entry["major"]]
            entry["serviceVersion"] = target
            entry["defaultImageTag"] = next(
                m["imageTag"] for m in entry["mirrorVersions"] if m["version"] == target
            )
            entry["mirrorVersions"] = [
                m for m in entry["mirrorVersions"] if m["version"] == target
            ]
            out.append(entry)
    values["redisVersions"] = out
    # Backup/restore actions use the top-level redis-stack image.  Keep the
    # latest 7.x stack image (already in the 7.x mirror list).
    values["image"]["tag"]["major7"]["minor72"] = "7.4.0-v8"


def trim_kafka(values):
    kafka = values["images"]["kafka"]
    kafka["versions"]["v2"] = []
    kafka["versions"]["v3"] = [
        m for m in kafka["versions"]["v3"] if m["version"] == "3.9.0"
    ]
    # OpsDefinitions reference this tag directly.
    kafka["tag"]["v3_3_2"] = "3.9.0-debian-12-r13"


def trim_etcd(values):
    values["etcdVersions"] = [
        m for m in values["etcdVersions"] if str(m["version"]) in ("3.5.15", "3.6.1")
    ]


def trim_clickhouse(values):
    values["clickhouseVersions"] = [
        m for m in values["clickhouseVersions"] if m["version"] == "25.9.7"
    ]


TRIM = {
    "mongodb": trim_mongodb,
    "postgresql": trim_postgresql,
    "redis": trim_redis,
    "kafka": trim_kafka,
    "etcd": trim_etcd,
    "clickhouse": trim_clickhouse,
}


def main():
    addon, src, dst = sys.argv[1], sys.argv[2], sys.argv[3]
    with open(src) as f:
        values = yaml.safe_load(f)
    if addon in TRIM:
        TRIM[addon](values)
    with open(dst, "w") as f:
        yaml.safe_dump(values, f, sort_keys=False)


if __name__ == "__main__":
    main()
