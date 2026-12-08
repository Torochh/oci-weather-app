# OCI Weather App (`pogoda`)

Lightweight weather forecasting system built end-to-end across **Oracle Cloud Infrastructure (OCI)** and **Flutter**:
- **Backend (`backend/`):** Python **FastAPI + Uvicorn + httpx** caching proxy in front of the Open-Meteo API, with per-coordinate in-memory TTL caching (`CACHE_TTL_SECONDS`, default 30 min), stale-cache fallback on upstream errors, and a `/health` endpoint.
- **Infrastructure (`infra/`):** Production-ready deployment templates for **Docker Compose + Nginx** reverse proxy as well as **systemd** on Ubuntu/Debian OCI VMs.
- **Mobile Client (`mobile/`):** **Flutter** app (`fl_chart`, `geolocator`, `intl`) displaying current conditions, 3-day summaries, and 5 interactive 72-hour meteograms (temperature/apparent temp, precipitation, cloud cover, wind/gusts, surface pressure).

---

## Architecture

```text
+-----------------------+       HTTP/HTTPS       +-------------------------------+
|   Flutter Mobile App  | ---------------------> |  OCI Compute VM (Ubuntu/Linux)|
| (Android / Linux GUI) |                        |                               |
|  - geolocator (GPS)   |                        |  Nginx Reverse Proxy (:80)    |
|  - fl_chart (72h)     |                        |           |                   |
+-----------------------+                        |           v                   |
                                                 |  FastAPI + Uvicorn (:8000)    |
                                                 |  - TTL RAM cache (lat, lon)   |
                                                 |  - /weather & /health         |
                                                 +---------------+---------------+
                                                                 |
                                                                 v
                                                       Open-Meteo Forecast API
```

---

## Repository Structure

```text
oci-weather-app/
├── backend/
│   ├── app.py                 # Unified FastAPI service (TTL cache, /weather, /health)
│   ├── Dockerfile             # Non-root Python 3.11-slim container with HEALTHCHECK
│   ├── requirements.txt       # fastapi, uvicorn[standard], httpx
│   ├── .env.example           # Environment configuration template
│   └── legacy/
│       ├── main_proxy.py      # Initial stateless Open-Meteo proxy
│       └── main_cached.py     # Initial 30-min background-loop variant
├── infra/
│   ├── docker-compose.yml     # FastAPI backend + Nginx reverse proxy
│   ├── nginx/
│   │   └── weather.conf       # Reverse proxy rules for /weather and /health
│   └── systemd/
│       └── pogoda-api.service # Systemd unit for bare-metal / VM venv deployments
└── mobile/
    ├── lib/main.dart          # Flutter UI & meteogram charts
    ├── pubspec.yaml           # Dependencies & optional asset manifest
    ├── assets/README.md       # Optional background artwork instructions
    └── README.md              # Android/Linux build & --dart-define usage
```

---

## Backend Setup & Deployment

### Option A — Docker Compose + Nginx (Recommended)

```bash
cd infra
docker compose up -d --build
curl -s http://127.0.0.1/health
```

### Option B — Local Python / OCI VM (`systemd`)

```bash
cd backend
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
cp .env.example .env
.venv/bin/uvicorn app:app --host 127.0.0.1 --port 8000
```

For production on an OCI Ubuntu/Debian VM, install the unit file from `infra/systemd/pogoda-api.service` into `/etc/systemd/system/pogoda-api.service` and enable it:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now pogoda-api
sudo systemctl status pogoda-api
```

### OCI Networking Checklist
1. **OCI VCN Security List:** Allow ingress TCP traffic on port `80` (Nginx) or `443` (if TLS/Certbot is configured), keeping Uvicorn bound to `127.0.0.1:8000`.
2. **Host Firewall (`iptables` / `ufw`):** Open the same port at OS level and persist rules (`netfilter-persistent save` or `ufw allow`).

---

## API Endpoints

| Method | Path | Description |
| :--- | :--- | :--- |
| `GET` | `/health` | Healthcheck returning service status, cache entry count, and TTL. |
| `GET` | `/weather?lat=52.23&lon=21.01` | Returns 72h hourly Open-Meteo forecast JSON (cached per rounded coordinate pair). |

---

## Mobile Client

See [`mobile/README.md`](mobile/README.md) for Flutter setup instructions. Pass the backend URL at build/run time so no server IPs are hardcoded in source control:

```bash
flutter run --dart-define=WEATHER_API_URL=http://<YOUR_OCI_HOST>/weather
```
