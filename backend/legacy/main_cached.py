"""Original background-cached FastAPI variant (main1.py from OCI) with fixed logger print."""

import asyncio
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
import httpx

app = FastAPI()

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

weather_cache = {
    "data": None,
    "last_updated": None,
}

LAT = 52.2297
LON = 21.0122


async def fetch_weather_from_api():
    """Fetch 3-day hourly forecast from Open-Meteo."""
    url = (
        f"https://api.open-meteo.com/v1/forecast?"
        f"latitude={LAT}&longitude={LON}&"
        f"hourly=temperature_2m,relative_humidity_2m,apparent_temperature,"
        f"precipitation,rain,weather_code,surface_pressure,cloud_cover,wind_speed_10m,wind_gusts_10m&"
        f"forecast_days=3"
    )
    headers = {"User-Agent": "OciWeatherAPI/1.0"}

    async with httpx.AsyncClient() as client:
        try:
            response = await client.get(url, headers=headers, timeout=10.0)
            if response.status_code == 200:
                return response.json()
            print(f"Open-Meteo returned status code: {response.status_code}")
            return None
        except Exception as exc:
            print(f"Network error fetching weather: {exc}")
            return None


@app.on_event("startup")
async def startup_event():
    """Refresh weather cache every 30 minutes in the background."""
    async def update_cache_loop():
        while True:
            data = await fetch_weather_from_api()
            if data:
                weather_cache["data"] = data
            await asyncio.sleep(1800)

    asyncio.create_task(update_cache_loop())


@app.get("/weather")
async def get_weather(lat: float = 52.2297, lon: float = 21.0122):
    if weather_cache["data"] is None:
        weather_cache["data"] = await fetch_weather_from_api()
    return weather_cache["data"]
