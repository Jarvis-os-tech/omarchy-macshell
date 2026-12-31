#!/usr/bin/env python3
"""Bounded HTTPS weather fetcher for macshell.wacos-widgets.

Only invoked when the user explicitly enables live weather fetching.
Uses fixed HTTPS endpoints, a 5s timeout, a 64 KiB read cap, and strict
numeric validation before atomically writing weather-cache.json.
"""

import json
import os
import sys
import time
import urllib.parse
import urllib.request

TIMEOUT_SEC = 5
MAX_BYTES = 65536


def fetch_json(url: str) -> dict:
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme != "https":
        raise ValueError("Only HTTPS endpoints are allowed")
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "macshell.wacos-widgets/2.0 (omarchy)"},
    )
    with urllib.request.urlopen(req, timeout=TIMEOUT_SEC) as resp:
        data = resp.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError("Response exceeded size limit")
    obj = json.loads(data.decode("utf-8"))
    if not isinstance(obj, dict):
        raise ValueError("Unexpected JSON payload")
    return obj


def clamp_int(value, lo, hi, default=0):
    try:
        n = int(round(float(value)))
    except (TypeError, ValueError):
        return default
    return max(lo, min(hi, n))


def sanitize_text(value, limit=64) -> str:
    if value is None:
        return ""
    s = " ".join(str(value).replace("\r", " ").replace("\n", " ").split())
    return s[:limit]


def fetch_open_meteo(place: str) -> dict:
    city = sanitize_text(place, 64)
    if not city:
        raise ValueError("No location configured")

    geo_url = (
        "https://geocoding-api.open-meteo.com/v1/search?"
        + urllib.parse.urlencode({"name": city, "count": 1, "format": "json"})
    )
    geo = fetch_json(geo_url)
    results = geo.get("results")
    if not isinstance(results, list) or not results:
        raise ValueError("Location not found")
    first = results[0]
    lat = float(first["latitude"])
    lon = float(first["longitude"])
    if not (-90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0):
        raise ValueError("Invalid coordinates")

    wx_url = (
        "https://api.open-meteo.com/v1/forecast?"
        + urllib.parse.urlencode(
            {
                "latitude": f"{lat:.4f}",
                "longitude": f"{lon:.4f}",
                "current": "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m",
                "daily": "temperature_2m_max,temperature_2m_min",
                "timezone": "auto",
                "forecast_days": 1,
            }
        )
    )
    wx = fetch_json(wx_url)
    cur = wx.get("current") or {}
    daily = wx.get("daily") or {}
    highs = daily.get("temperature_2m_max") or []
    lows = daily.get("temperature_2m_min") or []

    temp = clamp_int(cur.get("temperature_2m"), -90, 70, None)
    if temp is None:
        raise ValueError("Missing temperature")

    return {
        "city": sanitize_text(first.get("name") or city, 64),
        "tempC": temp,
        "feelsLikeC": clamp_int(cur.get("apparent_temperature"), -90, 70, temp),
        "highC": clamp_int(highs[0] if highs else temp, -90, 70, temp),
        "lowC": clamp_int(lows[0] if lows else temp, -90, 70, temp),
        "windKmh": clamp_int(cur.get("wind_speed_10m"), 0, 400, 0),
        "humidity": clamp_int(cur.get("relative_humidity_2m"), 0, 100, 0),
        "code": clamp_int(cur.get("weather_code"), 0, 999, 1),
        "condition": "",
        "isNight": cur.get("is_day", 1) == 0,
        "updatedAt": int(time.time()),
    }


def fetch_wttr(place: str) -> dict:
    city = sanitize_text(place, 64)
    encoded = urllib.parse.quote(city, safe="")
    url = f"https://wttr.in/{encoded}?format=j1"
    data = fetch_json(url)
    cur_list = data.get("current_condition") or []
    if not isinstance(cur_list, list) or not cur_list:
        raise ValueError("Missing wttr current_condition")
    cur = cur_list[0]
    days = data.get("weather") or []
    day0 = days[0] if isinstance(days, list) and days else {}
    desc_list = cur.get("weatherDesc") or []
    desc = desc_list[0].get("value", "") if isinstance(desc_list, list) and desc_list and isinstance(desc_list[0], dict) else ""

    temp = clamp_int(cur.get("temp_C"), -90, 70, None)
    if temp is None:
        raise ValueError("Missing wttr temp_C")

    return {
        "city": city or "Local",
        "tempC": temp,
        "feelsLikeC": clamp_int(cur.get("FeelsLikeC"), -90, 70, temp),
        "highC": clamp_int(day0.get("maxtempC"), -90, 70, temp),
        "lowC": clamp_int(day0.get("mintempC"), -90, 70, temp),
        "windKmh": clamp_int(cur.get("windspeedKmph"), 0, 400, 0),
        "humidity": clamp_int(cur.get("humidity"), 0, 100, 0),
        "code": clamp_int(cur.get("weatherCode"), 0, 999, 116),
        "condition": sanitize_text(desc, 48),
        "isNight": False,
        "updatedAt": int(time.time()),
    }


def atomic_write_json(path: str, payload: dict) -> None:
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    tmp = f"{path}.tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(payload, fh, ensure_ascii=False)
    os.replace(tmp, path)


def main() -> int:
    if len(sys.argv) < 3:
        sys.stderr.write("usage: weather_fetch.py <cache_path> <place>\n")
        return 2

    cache_path = sys.argv[1]
    place = sanitize_text(sys.argv[2], 64)

    last_err = None
    payload = None
    for fetcher in (fetch_open_meteo, fetch_wttr):
        try:
            payload = fetcher(place)
            break
        except Exception as exc:
            last_err = exc

    if payload is None:
        sys.stderr.write(f"weather fetch failed: {last_err}\n")
        return 1

    atomic_write_json(cache_path, payload)
    sys.stdout.write(json.dumps(payload, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
