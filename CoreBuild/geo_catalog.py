#!/usr/bin/env python3
"""Read only protobuf entry codes; preserve pinned source assets unchanged."""
import json, pathlib, sys
def varint(data, p):
    n = 0
    for shift in range(0, 64, 7):
        b = data[p]; p += 1
        n |= (b & 127) << shift
        if b < 128: return n, p
    raise ValueError("invalid varint")
def codes(path):
    data = path.read_bytes()
    p = 0
    result = []
    while p < len(data):
        tag, p = varint(data, p)
        if tag != 10: raise ValueError("unexpected entry tag")
        length, p = varint(data, p)
        end = p + length
        if end > len(data): raise ValueError("truncated entry")
        tag, q = varint(data, p)
        if tag != 10: raise ValueError("missing code")
        count, q = varint(data, q)
        if q + count > end: raise ValueError("truncated code")
        result.append(data[q:q+count].decode("utf-8").upper())
        p = end
    return sorted(set(result))
root = pathlib.Path(sys.argv[1])
ip, site = codes(root/"geoip.dat"), codes(root/"geosite.dat")
assert "PRIVATE" in ip and "RU" in ip and "CATEGORY-ADS-ALL" in site
(root/"orbit-geo-catalog.json").write_text(json.dumps({"geoip": ip, "geosite": site, "geoipVersion": "202611080027", "geositeVersion": "20261129021924"}, ensure_ascii=False))
print(f"Verified catalog: {len(ip)} GeoIP codes, {len(site)} GeoSite codes")
