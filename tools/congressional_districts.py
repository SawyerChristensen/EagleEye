#!/usr/bin/env python3
"""Builds the U.S. House district outlines the Map tab draws.

Writes two files into EagleEye/Resources:

  CongressionalDistricts.json         the newest Congress's map, every district
  CongressionalDistricts<OLDER>.json  the older Congress's map, but only for the
                                      states whose lines differ from the newest

Both keep the shape `BoundaryLoader` reads -- {"features": [{id, state, district,
rings}]}, rings as open [lng, lat] lists at four decimals, holes as rings of their
own -- plus a top-level "congress" and "source". Outlines are thinned to half the
tolerance the app simplifies to when it loads them (see TOLERANCE).

The app draws the map of the Congress its House roster is for
(`CongressionalDistrictMap`), so until a new Congress is sworn in, and for the
days Congress.gov still lists the old one, the older file patches the states that
redrew back to the lines those members were elected on. Once the newest Congress
has sat for a while the older file can go (drop it from `olderCongresses`).

Sources (all U.S. Census Bureau, public domain):
  * the older Congress's cartographic boundary file (clipped to the shoreline),
    e.g. https://www2.census.gov/geo/tiger/GENZ2025/shp/cb_2025_us_cd119_5m.zip
  * TIGERweb's "<N>th Congressional Districts" layer for both Congresses, used to
    tell which states redrew and, until the Bureau publishes a cartographic file for
    the newest Congress, for the new lines themselves. The TIGER lines run out into
    open water, so they are clipped to the state's land as the cartographic file
    draws it.
  * once a cartographic file for the newest Congress exists, pass it as
    --newest-cartographic and it is used as is.

Usage (shapely and pyshp are the only dependencies):

  python3 -m venv /tmp/cd-venv && /tmp/cd-venv/bin/pip install shapely pyshp
  /tmp/cd-venv/bin/python tools/congressional_districts.py --work /tmp/cd-work

Then update `CongressionalDistrictMap` (newestCongress, olderCongresses and
`redrawnStates`, which this script prints) and the tests that pin them
(`CongressionalDistrictBoundaryLoaderTests`, `CongressionalDistrictMapTests`).
The app also looks people's districts up in these files (`BundledDistrictLookup`), so
compare the new lines with TIGERweb's and update its `margin` and `unreliableStates`.
The 2026-12-21 run took about three minutes, most of it TIGERweb.
"""

import argparse
import io
import json
import os
import sys
import time
import urllib.parse
import urllib.request
import zipfile

import shapefile  # pyshp
from shapely.geometry import MultiPolygon, Polygon, shape
from shapely.ops import unary_union

# The 50 states, DC and Puerto Rico: the 437 seats the app draws. The other
# territories' delegates have no district in the cartographic files' sense.
FIPS_TO_POSTAL = {
    "01": "AL", "02": "AK", "04": "AZ", "05": "AR", "06": "CA", "08": "CO", "09": "CT",
    "10": "DE", "11": "DC", "12": "FL", "13": "GA", "15": "HI", "16": "ID", "17": "IL",
    "18": "IN", "19": "IA", "20": "KS", "21": "KY", "22": "LA", "23": "ME", "24": "MD",
    "25": "MA", "26": "MI", "27": "MN", "28": "MS", "29": "MO", "30": "MT", "31": "NE",
    "32": "NV", "33": "NH", "34": "NJ", "35": "NM", "36": "NY", "37": "NC", "38": "ND",
    "39": "OH", "40": "OK", "41": "OR", "42": "PA", "44": "RI", "45": "SC", "46": "SD",
    "47": "TN", "48": "TX", "49": "UT", "50": "VT", "51": "VA", "53": "WA", "54": "WV",
    "55": "WI", "56": "WY", "72": "PR",
}

TIGERWEB = "https://tigerweb.geo.census.gov/arcgis/rest/services/TIGERweb"

# A district whose old and new outlines overlap by at least this much (area of
# intersection over area of union) wasn't redrawn: what's left is the Bureau
# tidying a line, e.g. 0.03% of Arizona's 5th between the 119th and 120th.
UNCHANGED_OVERLAP = 0.999

# Every outline is thinned to this tolerance (degrees, about 55 m): half the
# 0.001 the app's `BoundaryLoader` simplifies to anyway when it loads them, so
# nothing it draws changes, but the files ship and parse at about half the size.
TOLERANCE = 0.0005

# Fragments this small (square degrees, about 0.1 km^2) left where TIGER's inland
# lines meet the cartographic shoreline are slivers, not land.
SLIVER_AREA = 1e-5


def first_year(congress):
    return 1787 + 2 * congress


def ordinal(n):
    suffix = "th" if 10 <= n % 100 <= 20 else {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
    return f"{n}{suffix}"


def fetch(url, attempts=4):
    for attempt in range(attempts):
        try:
            with urllib.request.urlopen(url, timeout=180) as response:
                return response.read()
        except Exception as error:  # noqa: BLE001 - retried, then re-raised
            if attempt == attempts - 1:
                raise
            print(f"  retrying after {error}", file=sys.stderr)
            time.sleep(3 * (attempt + 1))


def cached(work, name, url):
    path = os.path.join(work, name)
    if not os.path.exists(path):
        print(f"downloading {url}")
        data = fetch(url)
        with open(path, "wb") as out:
            out.write(data)
    with open(path, "rb") as source:
        return source.read()


def tigerweb_layer(congress):
    """The (service, layer id) holding `congress`'s districts, found by name the
    way `CensusGeocoder` finds it: layer numbers differ between editions."""
    year = first_year(congress)
    wanted = f"{ordinal(congress)} Congressional Districts"
    for service in ["tigerWMS_Current"] + [f"tigerWMS_ACS{y}" for y in (year, year - 1, year + 1)]:
        try:
            index = json.loads(fetch(f"{TIGERWEB}/{service}/MapServer?f=json", attempts=2))
        except Exception:  # noqa: BLE001 - an edition that doesn't exist yet
            continue
        for layer in index.get("layers", []):
            if layer["name"] == wanted:
                return service, layer["id"]
    sys.exit(f"No TIGERweb service has a layer named {wanted!r}")


def tigerweb_districts(work, congress):
    """{GEOID: polygon} for `congress` from TIGERweb, one query per state."""
    service, layer = tigerweb_layer(congress)
    print(f"{ordinal(congress)} Congress: TIGERweb {service} layer {layer}")
    districts = {}
    for fips in FIPS_TO_POSTAL:
        query = urllib.parse.urlencode({
            "where": f"STATE='{fips}'", "outFields": "GEOID,STATE", "returnGeometry": "true",
            "outSR": "4326", "maxAllowableOffset": "0.0001", "geometryPrecision": "5", "f": "geojson",
        })
        url = f"{TIGERWEB}/{service}/MapServer/{layer}/query?{query}"
        payload = json.loads(cached(work, f"tigerweb_{congress}_{fips}.geojson", url))
        for feature in payload["features"]:
            geoid = feature["properties"]["GEOID"]
            if geoid[2:].isdigit():  # "ZZ" marks water no district claims
                districts[geoid] = shape(feature["geometry"]).buffer(0)
    return districts


def cartographic_districts(work, url):
    """{GEOID: polygon} from a cartographic boundary shapefile zip."""
    archive = zipfile.ZipFile(io.BytesIO(cached(work, os.path.basename(url), url)))
    stem = next(n[:-4] for n in archive.namelist() if n.endswith(".shp"))
    reader = shapefile.Reader(
        shp=io.BytesIO(archive.read(stem + ".shp")),
        shx=io.BytesIO(archive.read(stem + ".shx")),
        dbf=io.BytesIO(archive.read(stem + ".dbf")),
    )
    fields = [field[0] for field in reader.fields[1:]]
    districts = {}
    for record in reader.iterShapeRecords():
        geoid = dict(zip(fields, record.record))["GEOID"]
        if geoid[:2] in FIPS_TO_POSTAL and geoid[2:].isdigit():
            districts[geoid] = shape(record.shape.__geo_interface__).buffer(0)
    return districts


def overlap(a, b):
    union = a.union(b).area
    return a.intersection(b).area / union if union else 1.0


def redrawn_states(older, newer):
    """State FIPS codes whose districts moved between the two TIGER maps, with
    the least overlap seen in each, for the summary."""
    redrawn = {}
    for fips in FIPS_TO_POSTAL:
        old = {g: p for g, p in older.items() if g[:2] == fips}
        new = {g: p for g, p in newer.items() if g[:2] == fips}
        if set(old) != set(new):
            redrawn[fips] = 0.0
            continue
        worst = min((overlap(old[g], new[g]) for g in old), default=1.0)
        if worst < UNCHANGED_OVERLAP:
            redrawn[fips] = worst
    return redrawn


def clip_to_land(district, land):
    clipped = district.intersection(land)
    parts = clipped.geoms if hasattr(clipped, "geoms") else [clipped]
    polygons = [p for p in parts if isinstance(p, Polygon) and p.area >= SLIVER_AREA]
    return MultiPolygon(polygons) if polygons else clipped


def rings(geometry):
    """Every exterior and hole as an open ring of [lng, lat] at four decimals."""
    polygons = [geometry] if isinstance(geometry, Polygon) else [
        g for g in getattr(geometry, "geoms", []) if isinstance(g, Polygon)
    ]
    result = []
    for polygon in polygons:
        for ring in [polygon.exterior, *polygon.interiors]:
            points = []
            for x, y in ring.coords:
                point = [round(x, 4), round(y, 4)]
                if not points or points[-1] != point:
                    points.append(point)
            if len(points) > 1 and points[0] == points[-1]:
                points.pop()
            if len(points) >= 3:
                result.append(points)
    return result


def feature(geoid, geometry, tolerance):
    number = int(geoid[2:])
    if tolerance:
        geometry = geometry.simplify(tolerance, preserve_topology=True)
    return {
        "id": geoid,
        "state": FIPS_TO_POSTAL[geoid[:2]],
        # At-large seats are "00"; DC's and Puerto Rico's delegates are "98".
        "district": 0 if number in (0, 98) else number,
        "rings": rings(geometry),
    }


def write(path, congress, source, features):
    payload = {"congress": congress, "source": source, "features": features}
    with open(path, "w") as out:
        json.dump(payload, out, separators=(",", ":"))
    vertices = sum(len(r) for f in features for r in f["rings"])
    print(f"wrote {path}: {len(features)} districts, {vertices} vertices, {os.path.getsize(path):,} bytes")


def main():
    repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--newest", type=int, default=120, help="the Congress drawn in full")
    parser.add_argument("--older", type=int, default=119, help="the Congress drawn for redrawn states only")
    parser.add_argument("--older-cartographic",
                        default="https://www2.census.gov/geo/tiger/GENZ2025/shp/cb_2025_us_cd119_5m.zip")
    parser.add_argument("--newest-cartographic", default=None,
                        help="the newest Congress's cartographic file, once the Bureau publishes one")
    parser.add_argument("--tolerance", type=float, default=TOLERANCE, help="simplification, in degrees")
    parser.add_argument("--work", required=True, help="folder for downloads (kept between runs)")
    parser.add_argument("--out", default=os.path.join(repo, "EagleEye", "Resources"))
    args = parser.parse_args()
    os.makedirs(args.work, exist_ok=True)

    older_carto = cartographic_districts(args.work, args.older_cartographic)
    older_tiger = tigerweb_districts(args.work, args.older)
    newer_tiger = tigerweb_districts(args.work, args.newest)
    redrawn = redrawn_states(older_tiger, newer_tiger)

    if args.newest_cartographic:
        newest = cartographic_districts(args.work, args.newest_cartographic)
        newest_source = os.path.basename(args.newest_cartographic)
    else:
        newest = {}
        land = {}
        for geoid, polygon in older_carto.items():
            land.setdefault(geoid[:2], []).append(polygon)
        land = {fips: unary_union(parts) for fips, parts in land.items()}
        for geoid, polygon in newer_tiger.items():
            if geoid[:2] in redrawn:
                newest[geoid] = clip_to_land(polygon, land[geoid[:2]])
            else:
                newest[geoid] = older_carto[geoid]
        service, layer = tigerweb_layer(args.newest)
        newest_source = (f"{os.path.basename(args.older_cartographic)}; redrawn states from TIGERweb "
                         f"{service} layer {layer}, clipped to that file's shoreline")

    expected = {g for g in older_carto}
    if set(newest) != expected:
        sys.exit(f"The {ordinal(args.newest)} map has different seats: {sorted(set(newest) ^ expected)}")

    write(os.path.join(args.out, "CongressionalDistricts.json"), args.newest, newest_source,
          [feature(g, newest[g], args.tolerance) for g in sorted(newest)])
    write(os.path.join(args.out, f"CongressionalDistricts{args.older}.json"), args.older,
          os.path.basename(args.older_cartographic),
          [feature(g, older_carto[g], args.tolerance) for g in sorted(older_carto) if g[:2] in redrawn])

    print(f"\nStates that redrew between the {ordinal(args.older)} and {ordinal(args.newest)} "
          "(CongressionalDistrictMap.redrawnStates):")
    for fips in sorted(redrawn, key=lambda f: FIPS_TO_POSTAL[f]):
        print(f"  {FIPS_TO_POSTAL[fips]}  least overlap {redrawn[fips]:.3f}")
    print("  " + ", ".join(f'"{FIPS_TO_POSTAL[f]}"' for f in sorted(redrawn, key=lambda f: FIPS_TO_POSTAL[f])))


if __name__ == "__main__":
    main()
