#!/usr/bin/env python3
"""Prints why Milebook crashed, from the reports that macOS keeps. Usage: crash.py <folder>"""
import glob, json, os, sys

for path in sorted(glob.glob(os.path.join(sys.argv[1], "**", "Milebook-*.ips"), recursive=True))[-3:]:
    head, _, body = open(path).read().partition("\n")
    report = json.loads(body)
    print("==", os.path.basename(path), report.get("exception"), report.get("termination", {}).get("indicator"))
    print(json.dumps(report.get("asi", {}))[:900])
    images = report["usedImages"]
    for frame in report["threads"][report.get("faultingThread", 0)]["frames"][:45]:
        print(" ", images[frame["imageIndex"]].get("name"), frame.get("symbol"), frame.get("sourceFile", ""), frame.get("sourceLine", ""))
