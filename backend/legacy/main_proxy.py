"""Original stateless FastAPI Open-Meteo proxy deployed during initial OCI setup."""

import httpx
from fastapi import FastAPI

app = FastAPI()


@app.get("/weather")
async def get_weather(lat: float = 52.2297, lon: float = 21.0122):
    url = (
        f"https://api.open-meteo.com/v1/forecast?latitude={lat}&longitude={lon}"
        "&hourly=temperature_2m,apparent_temperature,precipitation,cloud_cover,"
        "wind_speed_10m,wind_gusts_10m,surface_pressure,weather_code&forecast_days=3"
    )

    async with httpx.AsyncClient() as client:
        response = await client.get(url)
        return response.json()
