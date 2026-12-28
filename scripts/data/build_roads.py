"""Numbered roads in the United States, for the shields on the map.
Source: Natural Earth 10m roads (public domain). Usage: python3 build_roads.py ne_10m_roads.geojson roads.bin"""
import json, re, struct, sys
import shapely

roads = {}
for f in json.load(open(sys.argv[1]))["features"]:
    p = f["properties"]
    kind = {"Interstate": 1, "Federal": 2}.get(p.get("level"))
    name = str(p.get("name") or "")
    if p.get("sov_a3") != "USA" or not kind or not re.fullmatch(r"\d{1,3}", name) or not f["geometry"]:
        continue
    g = shapely.geometry.shape(f["geometry"]).simplify(0.01)
    for line in getattr(g, "geoms", [g]):
        # A point at least every 6 km or so, for finding the road beside a route.
        line = shapely.segmentize(line, 0.06)
        roads.setdefault((kind, int(name)), []).append(list(line.coords))
out = [b"MBRD", struct.pack("<I", sum(len(v) for v in roads.values()))]
n = 0
for (kind, number), lines in sorted(roads.items()):
    for line in lines:
        out.append(struct.pack("<BHH", kind, number, len(line)))
        out += [struct.pack("<ii", round(y * 1e5), round(x * 1e5)) for x, y, *_ in line]
        n += len(line)
open(sys.argv[2], "wb").write(b"".join(out))
print(len(roads), "roads,", n, "points")
