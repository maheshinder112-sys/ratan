"""Builds City War zones for a whole region from an OpenStreetMap extract.

Zones = areas closed off by main roads and railway lines; small areas are
joined into the neighbour they share the longest border with (same method as
lib/zones.dart). Output: one JSON file per 0.1° tile, so the app downloads
only what is around the player.

usage: build_zones.py roads.geojsonl out_dir
"""
import heapq, json, math, os, sys
from collections import defaultdict

KM_LAT = 111.32
MIN_KM2 = 2.0


def load(path):
    pos, adj = {}, defaultdict(set)
    ids = {}
    for line in open(path):
        line = line.strip().lstrip('\x1e')
        if not line:
            continue
        f = json.loads(line)
        if f['geometry']['type'] != 'LineString':
            continue
        prev = None
        for lo, la in f['geometry']['coordinates']:
            k = (round(la, 7), round(lo, 7))
            n = ids.setdefault(k, len(ids))
            pos[n] = (la, lo)
            if prev is not None and prev != n:
                adj[n].add(prev); adj[prev].add(n)
            prev = n
    return pos, adj


def main(src, out):
    pos, adj = load(src)
    print('nodes', len(pos), flush=True)
    lat0 = sum(p[0] for p in list(pos.values())[:1000]) / min(1000, len(pos))
    kx = KM_LAT * math.cos(math.radians(lat0))
    X = lambda n: pos[n][1] * KM_LAT * math.cos(math.radians(pos[n][0]))
    Y = lambda n: pos[n][0] * KM_LAT
    dist = lambda a, b: math.hypot(X(a) - X(b), Y(a) - Y(b))

    # join road ends that stop just short of another road (25 m)
    buckets = defaultdict(list)
    bk = lambda n: (int(Y(n) * 5), int(X(n) * 5))
    for n in adj:
        buckets[bk(n)].append(n)
    for n in [n for n in adj if len(adj[n]) == 1]:
        by, bx = bk(n)
        best, bd = None, 0.025
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                for m in buckets.get((by + dy, bx + dx), ()):
                    if m != n and m not in adj[n]:
                        d = dist(n, m)
                        if d < bd:
                            best, bd = m, d
        if best is not None:
            adj[n].add(best); adj[best].add(n)

    def prune():
        todo = [n for n, s in adj.items() if len(s) <= 1]
        while todo:
            n = todo.pop()
            if n not in adj or len(adj[n]) > 1:
                continue
            for m in adj.pop(n):
                adj[m].discard(n)
                if len(adj[m]) <= 1:
                    todo.append(m)

    prune()
    while True:  # remove bridges
        disc, low, br, t = {}, {}, [], 0
        for s in list(adj):
            if s in disc:
                continue
            disc[s] = low[s] = t; t += 1
            stack = [(s, None, iter(list(adj[s])))]
            while stack:
                v, p, it = stack[-1]
                pushed = False
                for w in it:
                    if w == p:
                        continue
                    if w in disc:
                        low[v] = min(low[v], disc[w])
                    else:
                        disc[w] = low[w] = t; t += 1
                        stack.append((w, v, iter(list(adj[w])))); pushed = True
                        break
                if not pushed:
                    stack.pop()
                    if p is not None:
                        low[p] = min(low[p], low[v])
                        if low[v] > disc[p]:
                            br.append((p, v))
        print('bridges', len(br), flush=True)
        if not br:
            break
        for a, b in br:
            adj[a].discard(b); adj[b].discard(a)
        prune()

    order, idx = {}, {}
    for v, ns in adj.items():
        o = sorted(ns, key=lambda w: math.atan2(Y(w) - Y(v), X(w) - X(v)))
        order[v] = o
        idx[v] = {w: i for i, w in enumerate(o)}
    fof, faces = {}, []
    for u in adj:
        for v in adj[u]:
            if (u, v) in fof:
                continue
            fid, f, a, b = len(faces), [], u, v
            while True:
                fof[(a, b)] = fid; f.append(a)
                o = order[b]; c = o[(idx[b][a] - 1) % len(o)]
                a, b = b, c
                if (a, b) == (u, v):
                    break
            faces.append(f)
    print('faces', len(faces), flush=True)
    area = []
    for f in faces:
        s = 0.0
        for i in range(len(f)):
            p, q = f[i], f[(i + 1) % len(f)]
            s += X(p) * Y(q) - X(q) * Y(p)
        area.append(s / 2)
    inner = {i for i, a in enumerate(area) if 0 < a < 400}

    nb = defaultdict(lambda: defaultdict(float))
    for (a, b), f in fof.items():
        g = fof.get((b, a))
        if g is not None and f != g and f in inner and g in inner:
            nb[f][g] += dist(a, b)
    parent = {i: i for i in inner}

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]; x = parent[x]
        return x

    members = {i: [i] for i in inner}
    garea = {i: area[i] for i in inner}
    heap = [(a, i) for i, a in garea.items()]
    heapq.heapify(heap)
    while heap:
        a, g = heapq.heappop(heap)
        if g not in garea or garea[g] != a or a >= MIN_KM2:
            continue
        acc = defaultdict(float)
        for f in members[g]:
            for f2, L in nb[f].items():
                r = find(f2)
                if r != g:
                    acc[r] += L
        if not acc:
            continue
        best = max(acc, key=acc.get)
        parent[g] = best
        members[best] += members.pop(g)
        garea[best] += garea.pop(g)
        heapq.heappush(heap, (garea[best], best))

    keep = {g for g, a in garea.items() if a >= 0.3}
    rnd = lambda n: [round(pos[n][0], 5), round(pos[n][1], 5)]
    flat = lambda f: [v for n in f for v in rnd(n)]
    tiles = defaultdict(lambda: {'zones': [], 'borders': []})
    tkey = lambda la, lo: f'{math.floor(la * 10)}_{math.floor(lo * 10)}'
    for g in keep:
        big = max(members[g], key=lambda m: area[m])
        f = faces[big]
        cx = cy = s = 0.0
        for i in range(len(f)):
            p, q = f[i], f[(i + 1) % len(f)]
            cr = X(p) * Y(q) - X(q) * Y(p)
            s += cr; cx += (X(p) + X(q)) * cr; cy += (Y(p) + Y(q)) * cr
        lat = cy / (3 * s) / KM_LAT
        lng = cx / (3 * s) / (KM_LAT * math.cos(math.radians(lat)))
        tiles[tkey(lat, lng)]['zones'].append({
            'id': f'z_{round(lat * 500)}_{round(lng * 500)}',
            'km2': round(garea[g], 2),
            'c': [round(lat, 5), round(lng, 5)],
            'parts': [flat(faces[m]) for m in members[g]],
        })

    def zone_of(f):
        if f not in inner:
            return -1
        r = find(f)
        return r if r in keep else -1

    badj = defaultdict(set)
    for (a, b), f in fof.items():
        if a > b:
            continue
        g = fof.get((b, a))
        if g is not None and zone_of(f) != zone_of(g):
            badj[a].add(b); badj[b].add(a)
    used = set()
    ek = lambda a, b: (a, b) if a < b else (b, a)

    def walk(a, b):
        line = [a]
        while True:
            used.add(ek(a, b)); line.append(b)
            if len(badj[b]) != 2:
                break
            ns = [n for n in badj[b] if ek(b, n) not in used]
            if not ns:
                break
            a, b = b, ns[0]
        mid = line[len(line) // 2]
        tiles[tkey(*pos[mid])]['borders'].append(flat(line))

    for a in list(badj):
        if len(badj[a]) != 2:
            for b in list(badj[a]):
                if ek(a, b) not in used:
                    walk(a, b)
    for a in list(badj):
        for b in list(badj[a]):
            if ek(a, b) not in used:
                walk(a, b)

    os.makedirs(out, exist_ok=True)
    for k, v in tiles.items():
        json.dump(v, open(os.path.join(out, k + '.json'), 'w'), separators=(',', ':'))
    print('zones', len(keep), 'tiles', len(tiles), flush=True)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
