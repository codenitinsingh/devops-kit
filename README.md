# devops-kit

Lightweight DevOps & Automation toolkit connecting this Windows PC, GitHub (`codenitinsingh`), and Google Drive.

## Architecture
- **Clean Repos (`.gitignore`)**: Blocks `node_modules/`, `venv/`, `__pycache__/`, `.env`, caches, and heavy media from entering GitHub.
- **PC-as-Server + GitHub Pages Bridge**: Local Python/Node server exposed via `cloudflared` Quick Tunnel, with `docs/tunnel.json` auto-updated and pushed so `https://codenitinsingh.github.io/<repo>/` always points to your live PC backend.
- **Google Drive Heavy Media**: `scripts/gdrive-media.py` converts Drive share links into stream/embed URLs stored in `media.manifest.json` and loaded via `assets/media-loader.js`.
- **Daily Auto-Sync**:
  - Antigravity `devops-sync` plugin `Stop` hook catches any uncommitted/unpushed work at the end of a task.
  - `scripts/sync-repos.ps1` + Windows Scheduled Task `Antigravity-Daily-Git-Sync` keeps repos synced and checks daily GitHub contributions.

## Quick Commands
- Create & publish a new lightweight project:
  ```powershell
  .\scripts\new-project.ps1 -Name my-app -Description "My live PC-hosted app"
  ```
- Serve locally + open live Cloudflare Tunnel + update GitHub Pages bridge:
  ```powershell
  .\scripts\start-tunnel.ps1 -ProjectPath "C:\Users\nick\.gemini\antigravity\scratch\my-app" -Port 8080
  ```
- Link a Google Drive video/audio file:
  ```powershell
  python .\scripts\gdrive-media.py add "https://drive.google.com/file/d/<ID>/view?usp=sharing" --name hero-video --type video --project "..\my-app"
  ```
- Sync all tracked repos now & check today's contribution count:
  ```powershell
  .\scripts\sync-repos.ps1 -CheckContributions
  ```
