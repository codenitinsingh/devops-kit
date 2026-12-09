# devops-kit

Lightweight DevOps & Automation toolkit connecting this Windows PC, GitHub (`codenitinsingh`), and Google Drive.

## Permanent Root Workspace
- **Root Directory:** `C:\Antigravity_Projects`
- **Master Tracking:** `C:\Antigravity_Projects\PROJECT_INDEX.md` and `C:\Antigravity_Projects\projects_log.json`
- **Folder Naming:** `01_YYYY-MM-DD_Project-Name`, `02_YYYY-MM-DD_Project-Name`, ...
- **Standard Layout:** `src/`, `config/.env.example`, `README.md`, `.gitignore`, plus `docs/` (GitHub Pages Cloudflare Tunnel bridge).

## Quick Commands
- Create, initialize Git/GitHub, and log a new numbered project in `C:\Antigravity_Projects`:
  ```powershell
  .\scripts\new-project.ps1 -Name My-App -Description "My live PC-hosted app"
  ```
- Serve locally + open live Cloudflare Tunnel + update GitHub Pages bridge:
  ```powershell
  .\scripts\start-tunnel.ps1 -ProjectPath "C:\Antigravity_Projects\01_YYYY-MM-DD_My-App" -Port 8080
  ```
- Link a Google Drive video/audio file:
  ```powershell
  python .\scripts\gdrive-media.py add "https://drive.google.com/file/d/<ID>/view?usp=sharing" --name hero-video --type video --project "C:\Antigravity_Projects\01_YYYY-MM-DD_My-App"
  ```
- Sync all tracked repos now & check today's contribution count:
  ```powershell
  .\scripts\sync-repos.ps1 -CheckContributions
  ```
