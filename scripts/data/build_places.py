"""Builds the place data that ships inside the app, so that naming a place never needs a connection.

Run from a folder that holds the source files (all open data, listed in CREDITS.md):
  c500.json                     GeoNames cities500, CC BY 4.0
  airports.csv                  OurAirports, public domain
  ne_10m_*.geojson              Natural Earth, public domain
  ov_land.json, ov_land_use.json  Peaks and national parks out of Overture Maps (OpenStreetMap, ODbL)
Usage: python3 build_places.py <MilebookCore/Resources>
"""
import csv, json, math, struct, sys, unicodedata
from collections import defaultdict
import numpy as np
import shapely
from scipy.spatial import cKDTree
from shapely.geometry import shape

out = sys.argv[1]
US = dict(l.split(":") for l in """Alabama:AL|Alaska:AK|Arizona:AZ|Arkansas:AR|California:CA|Colorado:CO|Connecticut:CT|Delaware:DE|District of Columbia:DC|Florida:FL|Georgia:GA|Hawaii:HI|Idaho:ID|Illinois:IL|Indiana:IN|Iowa:IA|Kansas:KS|Kentucky:KY|Louisiana:LA|Maine:ME|Maryland:MD|Massachusetts:MA|Michigan:MI|Minnesota:MN|Mississippi:MS|Missouri:MO|Montana:MT|Nebraska:NE|Nevada:NV|New Hampshire:NH|New Jersey:NJ|New Mexico:NM|New York:NY|North Carolina:NC|North Dakota:ND|Ohio:OH|Oklahoma:OK|Oregon:OR|Pennsylvania:PA|Rhode Island:RI|South Carolina:SC|South Dakota:SD|Tennessee:TN|Texas:TX|Utah:UT|Vermont:VT|Virginia:VA|Washington:WA|West Virginia:WV|Wisconsin:WI|Wyoming:WY""".split("|"))


def xyz(lat, lon):
    la, lo = np.radians(lat), np.radians(lon)
    return np.stack([np.cos(la) * np.cos(lo), np.cos(la) * np.sin(lo), np.sin(la)], -1)


def text(s): return s.encode()


# ---- time zones, from the nearest large city in the same state or country
ne = [f["properties"] for f in json.load(open("ne_10m_populated_places.geojson"))["features"] if f["properties"].get("TIMEZONE")]
groups = defaultdict(list)
for p in ne:
    groups[p["ISO_A2"]].append(p)
    if p["ISO_A2"] == "US": groups["US-" + US.get(p["ADM1NAME"], "?")].append(p)
    groups["*"].append(p)
trees = {k: (cKDTree(xyz([p["LATITUDE"] for p in v], [p["LONGITUDE"] for p in v])), v) for k, v in groups.items()}


def zone(lat, lon, country, state=None):
    for key in (f"US-{state}" if country == "US" else country, country, "*"):
        if key in trees:
            tree, places = trees[key]
            return places[tree.query(xyz(lat, lon))[1]]["TIMEZONE"]


# ---- cities
cities = []
for c in json.load(open("c500.json")):
    pop = int(c["pop"])
    if pop < 1000 and c["country"] != "US": continue
    region = US.get(c["admin1"], "") if c["country"] == "US" else c["admin1"]
    cities.append((float(c["lat"]), float(c["lon"]), pop, c["name"], region, c["country"]))
# Sorted by square of one degree, so a lookup reads a few squares and not the whole world.
cities.sort(key=lambda c: (math.floor(c[0]), math.floor(c[1]), c[0]))
regions, zones = {}, {}
for lat, lon, pop, name, region, country in cities:
    regions.setdefault((country, region), len(regions))
    zones.setdefault(zone(lat, lon, country, region), len(zones))
rows = []
names = bytearray()
for lat, lon, pop, name, region, country in cities:
    n = text(name)[:255]
    rows.append(struct.pack("<iiIIHHBxxx", round(lat * 1e5), round(lon * 1e5), pop, len(names), regions[(country, region)],
                            zones[zone(lat, lon, country, region)], len(n)))
    names += n
head = json.dumps({"regions": [list(k) for k in regions], "zones": list(zones)}, ensure_ascii=False, separators=(",", ":")).encode()
head += b" " * (-len(head) % 4)
with open(f"{out}/cities.bin", "wb") as f:
    f.write(struct.pack("<4sIII", b"MBCT", len(head), len(rows), len(names)) + head + b"".join(rows) + names)
print("cities", len(rows), "regions", len(regions), "zones", len(zones), "bytes", 16 + len(head) + 24 * len(rows) + len(names))


# ---- outlines of countries, US states and US national parks
def rings(g):
    polys = [g] if g.geom_type == "Polygon" else [p for p in getattr(g, "geoms", []) if p.geom_type == "Polygon"]
    return [list(r.coords) for p in polys for r in [p.exterior, *p.interiors]]


def pack_shapes(items, file):
    body = bytearray(struct.pack("<4sI", b"MBSH", len(items)))
    points = 0
    for code, name, g in items:
        rs = [r for r in rings(g) if len(r) > 3]
        c, n = text(code), text(name)
        x0, y0, x1, y1 = g.bounds
        body += struct.pack("<BBH4i", len(c), len(n), len(rs), *(round(v * 1e5) for v in (y0, x0, y1, x1))) + c + n
        for r in rs:
            body += struct.pack("<H", len(r))
            for x, y in r: body += struct.pack("<ii", round(y * 1e5), round(x * 1e5))
            points += len(r)
    open(file, "wb").write(body)
    print(file.split("/")[-1], len(items), "shapes", points, "points", len(body), "bytes")


def simple(g, tolerance): return shapely.make_valid(shapely.simplify(g, tolerance, preserve_topology=True))


countries = defaultdict(list)
for f in json.load(open("ne_10m_admin_0_countries.geojson"))["features"]:
    p = f["properties"]
    code = p["ISO_A2_EH"] if p["ISO_A2_EH"] != "-99" else p["ISO_A2"]
    if code == "-99": code = {"Kosovo": "XK", "N. Cyprus": "CY", "Somaliland": "SO"}.get(p["NAME"], "")
    if code: countries[code].append((p["NAME"], shape(f["geometry"])))
pack_shapes([(c, v[0][0], simple(shapely.union_all([g for _, g in v]), 0.012)) for c, v in sorted(countries.items())], f"{out}/countries.bin")
states = [(f["properties"]["postal"], f["properties"]["name"], shape(f["geometry"]))
          for f in json.load(open("ne_10m_admin_1_states_provinces.geojson"))["features"] if f["properties"]["iso_a2"] == "US"]
pack_shapes([(c, n, simple(g, 0.004)) for c, n, g in sorted(states, key=lambda s: s[0])], f"{out}/states.bin")

PARKS = """Acadia|Arches|Badlands|Big Bend|Biscayne|Black Canyon of the Gunnison|Bryce Canyon|Canyonlands|Capitol Reef|Carlsbad Caverns|Channel Islands|Congaree|Crater Lake|Cuyahoga Valley|Death Valley|Denali|Dry Tortugas|Everglades|Gates of the Arctic|Gateway Arch|Glacier|Glacier Bay|Grand Canyon|Grand Teton|Great Basin|Great Sand Dunes|Great Smoky Mountains|Guadalupe Mountains|Haleakalā|Hawaiʻi Volcanoes|Hot Springs|Indiana Dunes|Isle Royale|Joshua Tree|Katmai|Kenai Fjords|Kings Canyon|Kobuk Valley|Lake Clark|Lassen Volcanic|Mammoth Cave|Mesa Verde|Mount Rainier|New River Gorge|North Cascades|Olympic|Petrified Forest|Pinnacles|Redwood|Rocky Mountain|Saguaro|Sequoia|Shenandoah|Theodore Roosevelt|Virgin Islands|Voyageurs|White Sands|Wind Cave|Wrangell-Saint Elias|Yellowstone|Yosemite|Zion""".split("|")
found = defaultdict(list)
for name, wkt, _ in json.load(open("ov_land_use.json")):
    if not name: continue
    for p in PARKS:
        if name.startswith(p + " National Park"): found[p].append(shapely.make_valid(shapely.from_wkt(wkt)))
found["American Samoa"].append(shapely.union_all([shapely.box(-170.72, -14.29, -170.63, -14.24), shapely.box(-169.52, -14.27, -169.43, -14.21)]))
missing = [p for p in PARKS if not found[p]]
print("parks missing", missing)
pack_shapes([(p, p, simple(shapely.union_all([g for g in found[p] if g.geom_type in ("Polygon", "MultiPolygon", "GeometryCollection")]), 0.0015))
             for p in sorted(found) if found[p]], f"{out}/parks.bin")

# ---- airports with scheduled flights
lines = []
for a in csv.DictReader(open("airports.csv")):
    if not a["iata_code"] or a["scheduled_service"] != "yes" or len(a["iata_code"]) != 3: continue
    lat, lon, c = float(a["latitude_deg"]), float(a["longitude_deg"]), a["iso_country"]
    st = a["iso_region"].split("-")[1] if c == "US" else ""
    size = {"large_airport": "3", "medium_airport": "2"}.get(a["type"], "1")
    lines.append("\t".join([a["iata_code"], a["name"].replace("\t", " "), (a["municipality"] or a["name"]).split(" (")[0].replace("\t", " "), st, c,
                            f"{lat:.4f}", f"{lon:.4f}", zone(lat, lon, c, st), size]))
open(f"{out}/airports.tsv", "w").write("\n".join(sorted(lines)))
print("airports", len(lines))


# ---- mountains: only those that are the highest point for some way around
def latin(s): return all("LATIN" in unicodedata.name(ch, "") or not ch.isalpha() for ch in s)


pk = [p for p in json.load(open("ov_land.json")) if 200 < p[2] < 8850 and latin(p[3]) and len(p[3]) < 32 and not p[3].replace(".", "").strip().isdigit()]
pk.sort(key=lambda p: -p[2])
v = xyz([p[0] for p in pk], [p[1] for p in pk])
tree = cKDTree(v)
keep = []
near = tree.query_ball_point(v, 7.0 / 6371, workers=4)
for i, n in enumerate(near):
    if min(n) == i: keep.append(pk[i])
keep.sort(key=lambda p: (math.floor(p[0]), math.floor(p[1])))
names, rows = bytearray(), []
for lat, lon, m, name, _ in keep:
    n = text(name)
    rows.append(struct.pack("<iiIHBx", round(lat * 1e5), round(lon * 1e5), len(names), min(round(m), 65535), len(n)))
    names += n
open(f"{out}/peaks.bin", "wb").write(struct.pack("<4sII", b"MBPK", len(rows), len(names)) + b"".join(rows) + names)
print("peaks", len(rows), 12 + 16 * len(rows) + len(names), [p for p in keep if "Holy Cross" in p[3] or p[3] == "Mount Elbert"])


# ---- the United States as a drawing: Albers equal area, Alaska and Hawaii in the corner
def albers(lon, lat, lon0, lat0, p1, p2):
    lon, lat, lon0, lat0, p1, p2 = map(math.radians, (lon, lat, lon0, lat0, p1, p2))
    n = (math.sin(p1) + math.sin(p2)) / 2
    c = math.cos(p1) ** 2 + 2 * n * math.sin(p1)
    r, r0 = math.sqrt(c - 2 * n * math.sin(lat)) / n, math.sqrt(c - 2 * n * math.sin(lat0)) / n
    d = lon - lon0
    while d > math.pi: d -= 2 * math.pi
    while d < -math.pi: d += 2 * math.pi
    return r * math.sin(n * d), -(r0 - r * math.cos(n * d))


def project(code, x, y):
    if code == "AK":
        a, b = albers(x, y, -154, 50, 55, 65)
        return a * 0.35 - 0.307, b * 0.35 + 0.201
    if code == "HI":
        a, b = albers(x, y, -157, 13, 8, 18)
        return a - 0.206, b + 0.254
    return albers(x, y, -96, 37.5, 29.5, 45.5)


drawing = {}
for code, name, g in states:
    if code == "DC": continue
    g = simple(g, 0.03 if code != "AK" else 0.12)
    keep_rings = sorted(rings(g), key=lambda r: -shapely.Polygon(r).area)
    big = shapely.Polygon(keep_rings[0]).area
    keep_rings = [r for r in keep_rings if shapely.Polygon(r).area > max(big * 0.002, 0.004)]
    if code == "AK": keep_rings = [r for r in keep_rings if all(-172 < x < 0 for x, _ in r)]
    drawing[code] = [[round(v * 1e4) for x, y in r for v in project(code, x, y)] for r in keep_rings]
json.dump(drawing, open(f"{out}/usmap.json", "w"), separators=(",", ":"))
xs = [v for d in drawing.values() for r in d for v in r[::2]]; ys = [v for d in drawing.values() for r in d for v in r[1::2]]
print("us map", min(xs), max(xs), min(ys), max(ys), sum(len(r) for d in drawing.values() for r in d) // 2)
