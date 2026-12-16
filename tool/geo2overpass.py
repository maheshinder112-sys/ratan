"""Turn osmium geojsonseq roads into Overpass-style JSON (dev check for City War)."""
import gzip, json, sys
ids = {}
els = []
src = sys.argv[1]
op = gzip.open if src.endswith('.gz') else open
for line in op(src, 'rt'):
    line = line.strip().lstrip('\x1e')
    if not line:
        continue
    f = json.loads(line)
    if f['geometry']['type'] != 'LineString':
        continue
    pts = f['geometry']['coordinates']
    nodes = [ids.setdefault((round(c[1], 7), round(c[0], 7)), len(ids) + 1) for c in pts]
    els.append({'type': 'way', 'nodes': nodes, 'geometry': [{'lat': c[1], 'lon': c[0]} for c in pts]})
json.dump({'elements': els}, open(sys.argv[2], 'w'))
print(len(els), 'ways')
