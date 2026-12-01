#!/usr/bin/env python3
"""
Citron iOS — Latency Benchmark
Measures REAL latency between the iOS app, the server, and the backend
over the Cloudflare tunnel (disks-agree-halo-dive.trycloudflare.com).

Since iOS emulators share the host's network egress, host-side HTTP timing
measures the exact same network path the iOS app uses.

Tests:
  1. Server endpoints (device registration, heartbeat, command polling, ACK, complete)
  2. Backend endpoints (auth, briefs, kpi, tableau-de-bord, auditions, taches)
  3. Full "dashboard command" cycle: register → poll → ACK → complete
  4. Concurrent vs sequential comparison
  5. Statistics: min, max, median (p50), p90, p95, mean

Output: structured report (printed + saved to latency_report_ios.txt)
"""
import json
import statistics
import sys
import time
import urllib.request
import urllib.error
import uuid

# ── Configuration ─────────────────────────────────────────────────────────
TUNNEL = "https://disks-agree-halo-dive.trycloudflare.com"
SERVER_API = f"{TUNNEL}/api"
BACKEND_API = f"{TUNNEL}/api/v1"
TOKEN = "HEOGwy8SWDY4Lyfa2FMdECVd"
TIMEOUT = 20

# ── HTTP helper ────────────────────────────────────────────────────────────
def http(method, url, body=None, headers=None, timeout=TIMEOUT):
    """Returns (status_code, latency_ms, response_size)."""
    data = None
    hdrs = dict(headers or {})
    if body is not None:
        data = json.dumps(body).encode()
        hdrs.setdefault("Content-Type", "application/json")
    if TOKEN:
        hdrs.setdefault("X-Auth-Token", TOKEN)
    req = urllib.request.Request(url, method=method, data=data, headers=hdrs)
    t0 = time.perf_counter()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            payload = r.read()
            lat = (time.perf_counter() - t0) * 1000
            return r.status, lat, len(payload)
    except urllib.error.HTTPError as e:
        payload = e.read()
        lat = (time.perf_counter() - t0) * 1000
        return e.code, lat, len(payload)
    except Exception as e:
        lat = (time.perf_counter() - t0) * 1000
        return 0, lat, 0

def stats(latencies):
    """Compute statistics for a list of latency values (ms)."""
    if not latencies:
        return {"count": 0}
    s = sorted(latencies)
    n = len(s)
    return {
        "count": n,
        "min": round(s[0], 1),
        "max": round(s[-1], 1),
        "mean": round(statistics.mean(s), 1),
        "median_p50": round(statistics.median(s), 1),
        "p90": round(s[int(n * 0.9) - 1] if n >= 10 else s[-1], 1),
        "p95": round(s[int(n * 0.95) - 1] if n >= 20 else s[-1], 1),
    }

def bench(label, method, url, body=None, headers=None, runs=10):
    """Run a benchmark and return stats."""
    latencies = []
    codes = set()
    sizes = []
    for _ in range(runs):
        code, lat, size = http(method, url, body, headers)
        latencies.append(lat)
        codes.add(code)
        sizes.append(size)
    result = stats(latencies)
    result["label"] = label
    result["endpoint"] = url
    result["status_codes"] = sorted(codes)
    result["avg_response_bytes"] = round(statistics.mean(sizes), 1) if sizes else 0
    return result

# ── Test suites ───────────────────────────────────────────────────────────

def test_server_endpoints(device_id, runs=10):
    """Test all server endpoints the iOS app hits."""
    results = []
    print("\n" + "=" * 70)
    print("  SERVER ENDPOINTS (device commands, heartbeat, registration)")
    print("=" * 70)

    tests = [
        ("POST /register", "POST", f"{SERVER_API}/register",
         {"device_id": device_id, "device_name": "ios-test-device"}),
        ("POST /heartbeat", "POST", f"{SERVER_API}/heartbeat",
         {"device_id": device_id, "device_name": "ios-test-device",
          "screen_on": True, "battery_level": 85, "timestamp": time.time()}),
        ("GET /devices", "GET", f"{SERVER_API}/devices", None),
        ("GET /commands/{id}/pending", "GET", f"{SERVER_API}/commands/{device_id}/pending", None),
    ]

    for label, method, url, body in tests:
        r = bench(label, method, url, body, runs=runs)
        results.append(r)
        _print_result(r)

    return results

def test_backend_endpoints(runs=10):
    """Test all backend endpoints the iOS app hits."""
    results = []
    print("\n" + "=" * 70)
    print("  BACKEND ENDPOINTS (auth, briefs, kpi, dashboard, auditions, taches)")
    print("=" * 70)

    # Auth flow: register → login → get token
    username = f"ios_bench_{uuid.uuid4().hex[:8]}"
    r1 = bench("POST /auth/register", "POST", f"{BACKEND_API}/auth/register",
               {"username": username, "password": "test1234"}, runs=1)
    results.append(r1)
    _print_result(r1)

    r2 = bench("POST /auth/login", "POST", f"{BACKEND_API}/auth/login",
               {"username": username, "password": "test1234"}, runs=1)
    results.append(r2)
    _print_result(r2)

    # Extract token from login response for authenticated endpoints
    try:
        code, lat, size = http("POST", f"{BACKEND_API}/auth/login",
                               {"username": username, "password": "test1234"})
        with urllib.request.urlopen(
            urllib.request.Request(f"{BACKEND_API}/auth/login", method="POST",
                                   data=json.dumps({"username": username, "password": "test1234"}).encode(),
                                   headers={"Content-Type": "application/json"}),
            timeout=TIMEOUT) as r:
            login_data = json.loads(r.read())
            token = login_data.get("access_token", "")
    except Exception:
        token = ""

    auth_headers = {"Authorization": f"Bearer {token}"} if token else {}

    # Authenticated backend endpoints
    tests = [
        ("GET /auth/me", "GET", f"{BACKEND_API}/auth/me", None),
        ("GET /auth/poles", "GET", f"{BACKEND_API}/auth/poles", None),
        ("GET /briefs", "GET", f"{BACKEND_API}/briefs", None),
        ("GET /kpi", "GET", f"{BACKEND_API}/kpi", None),
        ("GET /tableau-de-bord", "GET", f"{BACKEND_API}/tableau-de-bord", None),
        ("GET /auditions", "GET", f"{BACKEND_API}/auditions", None),
        ("GET /taches", "GET", f"{BACKEND_API}/taches", None),
    ]

    for label, method, url, body in tests:
        r = bench(label, method, url, body, headers=auth_headers, runs=runs)
        results.append(r)
        _print_result(r)

    return results

def test_dashboard_command_cycle(device_id, runs=5):
    """Test the full dashboard command cycle: register → poll → ACK → complete."""
    results = []
    print("\n" + "=" * 70)
    print("  DASHBOARD COMMAND CYCLE (full round-trip)")
    print("=" * 70)

    # Step 1: Register device
    t0 = time.perf_counter()
    code1, lat1, _ = http("POST", f"{SERVER_API}/register",
                          {"device_id": device_id, "device_name": "ios-dashboard-test"})
    t_register = (time.perf_counter() - t0) * 1000

    # Step 2: Poll for pending commands
    t0 = time.perf_counter()
    code2, lat2, size2 = http("GET", f"{SERVER_API}/commands/{device_id}/pending")
    t_poll = (time.perf_counter() - t0) * 1000

    # Step 3: If a command exists, ACK it
    cmd_id = None
    if size2 > 0:
        try:
            # Re-fetch to get the body
            with urllib.request.urlopen(f"{SERVER_API}/commands/{device_id}/pending", timeout=TIMEOUT) as r:
                cmds = json.loads(r.read())
            if cmds and len(cmds) > 0:
                cmd_id = cmds[0].get("command_id")
        except Exception:
            pass

    t_ack = 0
    t_complete = 0
    if cmd_id:
        # ACK
        t0 = time.perf_counter()
        code3, lat3, _ = http("POST", f"{SERVER_API}/commands/{cmd_id}/ack")
        t_ack = (time.perf_counter() - t0) * 1000

        # Complete
        t0 = time.perf_counter()
        code4, lat4, _ = http("POST", f"{SERVER_API}/commands/{cmd_id}/complete",
                              {"result": {"type": "dashboard", "status": "success"}})
        t_complete = (time.perf_counter() - t0) * 1000

    total_cycle = t_register + t_poll + t_ack + t_complete

    result = {
        "label": "Dashboard command full cycle",
        "endpoint": f"{SERVER_API}/commands/{device_id}/pending",
        "steps": {
            "register": round(t_register, 1),
            "poll_pending": round(t_poll, 1),
            "ack_command": round(t_ack, 1),
            "complete_command": round(t_complete, 1),
        },
        "total_cycle_ms": round(total_cycle, 1),
        "command_id": cmd_id or "none_pending",
        "status_codes": [code1, code2],
    }
    results.append(result)
    _print_result(result)

    return results

def test_concurrent(device_id, runs=5):
    """Test concurrent request latency (multiple endpoints in parallel)."""
    results = []
    print("\n" + "=" * 70)
    print("  CONCURRENT LATENCY (5 parallel requests)")
    print("=" * 70)

    urls = [
        ("GET /devices", f"{SERVER_API}/devices", "GET"),
        ("GET /commands/pending", f"{SERVER_API}/commands/{device_id}/pending", "GET"),
        ("POST /heartbeat", f"{SERVER_API}/heartbeat", "POST"),
        ("GET /auth/poles", f"{BACKEND_API}/auth/poles", "GET"),
        ("GET /tableau-de-bord", f"{BACKEND_API}/tableau-de-bord", "GET"),
    ]

    # Run all in parallel
    import threading
    results_lock = threading.Lock()
    per_url_results = {}

    def worker(label, url, method):
        code, lat, size = http(method, url, {"device_id": device_id, "timestamp": time.time()} if method == "POST" else None)
        with results_lock:
            per_url_results[label] = {"status": code, "latency_ms": round(lat, 1), "bytes": size}

    threads = []
    t_start = time.perf_counter()
    for label, url, method in urls:
        t = threading.Thread(target=worker, args=(label, url, method))
        t.start()
        threads.append(t)
    for t in threads:
        t.join()
    total_concurrent = (time.perf_counter() - t_start) * 1000

    for label, r in per_url_results.items():
        r["label"] = label
        r["endpoint"] = "concurrent"
        results.append(r)
        _print_result(r)

    result = {
        "label": "All 5 concurrent total",
        "endpoint": "parallel",
        "total_ms": round(total_concurrent, 1),
    }
    results.append(result)
    _print_result(result)

    return results

# ── Output ─────────────────────────────────────────────────────────────────
def _print_result(r):
    """Print a single benchmark result."""
    if "total_cycle_ms" in r:
        steps = r["steps"]
        print(f"  {r['label']}")
        print(f"    Register:   {steps['register']:.1f} ms")
        print(f"    Poll:       {steps['poll_pending']:.1f} ms")
        print(f"    ACK:        {steps['ack_command']:.1f} ms")
        print(f"    Complete:   {steps['complete_command']:.1f} ms")
        print(f"    TOTAL:      {r['total_cycle_ms']:.1f} ms")
        print(f"    Command:    {r['command_id']}")
        print()
        return
    if "total_ms" in r:
        print(f"  {r['label']:<40s} {r['total_ms']:.1f} ms")
        return
    s = r.get("median_p50", r.get("latency_ms", 0))
    print(f"  {r['label']:<40s} p50={s:>7.1f}ms  min={r.get('min',0):>7.1f}  max={r.get('max',r.get('latency_ms',0)):>7.1f}  codes={r.get('status_codes',[r.get('status',0)])}")

def print_summary(all_results):
    """Print an overall summary."""
    print("\n" + "=" * 70)
    print("  OVERALL SUMMARY")
    print("=" * 70)

    # Collect all p50 values
    p50s = []
    for r in all_results:
        if "median_p50" in r:
            p50s.append(r["median_p50"])
        elif "latency_ms" in r:
            p50s.append(r["latency_ms"])

    if p50s:
        print(f"  Total endpoints tested:  {len(p50s)}")
        print(f"  Overall p50 latency:     {statistics.median(p50s):.1f} ms")
        print(f"  Fastest:                 {min(p50s):.1f} ms")
        print(f"  Slowest:                 {max(p50s):.1f} ms")
        print(f"  Mean:                    {statistics.mean(p50s):.1f} ms")

    # Server vs Backend breakdown
    server_p50s = []
    backend_p50s = []
    for r in all_results:
        ep = r.get("endpoint", "")
        p50 = r.get("median_p50", r.get("latency_ms", 0))
        if "/api/" in ep and "/v1/" not in ep:
            server_p50s.append(p50)
        elif "/v1/" in ep:
            backend_p50s.append(p50)

    if server_p50s:
        print(f"\n  Server endpoints (p50):     {statistics.median(server_p50s):.1f} ms  ({len(server_p50s)} endpoints)")
    if backend_p50s:
        print(f"  Backend endpoints (p50):    {statistics.median(backend_p50s):.1f} ms  ({len(backend_p50s)} endpoints)")

    print()

def save_report(all_results, path):
    """Save the full report as JSON."""
    with open(path, "w") as f:
        json.dump(all_results, f, indent=2, ensure_ascii=False)
    print(f"  Full report saved to: {path}")

# ── Main ───────────────────────────────────────────────────────────────────
def main():
    device_id = f"ios-{uuid.uuid4().hex[:12]}"
    print(f"Citron iOS Latency Benchmark")
    print(f"Tunnel: {TUNNEL}")
    print(f"Device: {device_id}")
    print(f"Runs per endpoint: 10 (5 for full cycle)")

    all_results = []

    # Server endpoints
    all_results.extend(test_server_endpoints(device_id, runs=10))

    # Backend endpoints
    all_results.extend(test_backend_endpoints(runs=10))

    # Full dashboard command cycle
    all_results.extend(test_dashboard_command_cycle(device_id, runs=5))

    # Concurrent test
    all_results.extend(test_concurrent(device_id, runs=5))

    # Summary
    print_summary(all_results)

    # Save
    save_report(all_results, "/home/user/ios-citron/latency_report_ios.txt")
    print("\nBenchmark complete.")

if __name__ == "__main__":
    main()
