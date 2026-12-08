"""FastAPI weather caching proxy for Open-Meteo hosted on Oracle Cloud (OCI)."""

from __future__ import annotations

import logging
import os
import time
from typing import Any

import httpx
from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware

logging.basicConfig(
    level=os.getenv("LOG_LEVEL", "INFO").upper(),
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger("oci-weather-api")

OPEN_METEO_URL = "https://api.open-meteo.com/v1/forecast"
HOURLY_FIELDS = (
    "temperature_2m,relative_humidity_2m,apparent_temperature,"
    "precipitation,rain,weather_code,surface_pressure,cloud_cover,"
    "wind_speed_10m,wind_gusts_10m"
)

DEFAULT_LAT = float(os.getenv("DEFAULT_LAT", "52.2297"))
DEFAULT_LON = float(os.getenv("DEFAULT_LON", "21.0122"))
CACHE_TTL_SECONDS = int(os.getenv("CACHE_TTL_SECONDS", "1800"))
REQUEST_TIMEOUT_SECONDS = float(os.getenv("REQUEST_TIMEOUT_SECONDS", "10.0"))
USER_AGENT = os.getenv("USER_AGENT", "OciWeatherAPI/1.0")

# Cache keyed by rounded coordinates (lat, lon) -> {"timestamp": float, "data": dict}
weather_cache: dict[tuple[float, float], dict[str, Any]] = {}

app = FastAPI(
    title="OCI Weather API",
    description="Lightweight Open-Meteo proxy with in-memory TTL caching for mobile clients.",
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=os.getenv("CORS_ALLOW_ORIGINS", "*").split(","),
    allow_methods=["GET"],
    allow_headers=["*"],
)


async def fetch_open_meteo(lat: float, lon: float) -> dict[str, Any]:
    """Fetch 3-day hourly weather forecast from Open-Meteo."""
    params = {
        "latitude": lat,
        "longitude": lon,
        "hourly": HOURLY_FIELDS,
        "forecast_days": 3,
    }
    headers = {"User-Agent": USER_AGENT}

    try:
        async with httpx.AsyncClient(timeout=REQUEST_TIMEOUT_SECONDS) as client:
            response = await client.get(OPEN_METEO_URL, params=params, headers=headers)
            response.raise_for_status()
            return response.json()
    except httpx.HTTPStatusError as exc:
        logger.warning("Open-Meteo returned status %s", exc.response.status_code)
        raise HTTPException(
            status_code=502,
            detail=f"Upstream Open-Meteo error: {exc.response.status_code}",
        ) from exc
    except httpx.RequestError as exc:
        logger.error("Network error calling Open-Meteo: %s", exc)
        raise HTTPException(
            status_code=503,
            detail="Weather upstream service unavailable",
        ) from exc


@app.get("/health")
async def health_check() -> dict[str, Any]:
    """Liveness/readiness probe endpoint."""
    return {
        "status": "ok",
        "cache_entries": len(weather_cache),
        "cache_ttl_seconds": CACHE_TTL_SECONDS,
    }


@app.get("/weather")
async def get_weather(
    lat: float = Query(default=DEFAULT_LAT, ge=-90.0, le=90.0),
    lon: float = Query(default=DEFAULT_LON, ge=-180.0, le=180.0),
) -> dict[str, Any]:
    """Return 3-day hourly forecast for given coordinates using TTL cache."""
    cache_key = (round(lat, 2), round(lon, 2))
    now = time.monotonic()
    cached = weather_cache.get(cache_key)

    if cached and (now - cached["timestamp"]) < CACHE_TTL_SECONDS:
        logger.debug("Cache hit for %s", cache_key)
        return cached["data"]

    logger.info("Cache miss for %s — querying Open-Meteo", cache_key)
    try:
        data = await fetch_open_meteo(lat, lon)
    except HTTPException:
        # Serve stale cached data if upstream temporarily fails
        if cached:
            logger.warning("Serving stale cache for %s after upstream failure", cache_key)
            return cached["data"]
        raise

    weather_cache[cache_key] = {"timestamp": now, "data": data}
    return data
