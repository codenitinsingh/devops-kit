# Unified Tool Bridge: Figma + Cursor + Lovable + Antigravity + GitHub + Vercel + Tunnel

## Account Mapping (`bronitinrajput@gmail.com` / `codenitinsingh`)
- **Antigravity:** Connected to `bronitinrajput@gmail.com` (Google Drive & Vercel plugins active; `Figma` plugin available via Antigravity Marketplace).
- **GitHub:** Authenticated globally via `gh` + `git` as `codenitinsingh` (`bronitinrajput@gmail.com`).
- **Vercel:** Connected as `codenitinsingh` (`bronitinrajput@gmail.com`, team `Desi Data Dukaan`), auto-deploying from GitHub.
- **Figma Desktop:** Installed locally (`%LOCALAPPDATA%\Figma\Figma.exe`) + Antigravity `Figma` plugin for reading designs & Code Connect inside Antigravity.
- **Cursor IDE:** Installed locally (`%LOCALAPPDATA%\Programs\cursor\Cursor.exe`), sharing `C:\Antigravity_Projects` and global Git credentials (`codenitinsingh`).
- **Lovable (`lovable.dev`):** Web-based builder—connect to your GitHub (`codenitinsingh`) via **Lovable → GitHub 2-Way Sync**, then pull into `C:\Antigravity_Projects` with `scripts\import-github-project.ps1 -Repo <repo-name>`.

## End-to-End Tunnel + GitHub + Vercel Flow
1. **Design in Figma** (`bronitinrajput@gmail.com`) → pull frames/tokens into Antigravity via the Figma plugin or Cursor.
2. **Build/Edit in Antigravity, Cursor, or Lovable** inside `C:\Antigravity_Projects\NN_YYYY-MM-DD_Project-Name`.
3. **Push to GitHub (`codenitinsingh`)** → triggers **Vercel** auto-deployment for public frontend/serverless hosting.
4. **Local PC Backend Tunnel (for Lovable/Vercel apps calling local AI/Python APIs):**
   ```powershell
   powershell -ExecutionPolicy Bypass -File "C:\Users\nick\.gemini\antigravity\scratch\devops-kit\scripts\start-tunnel.ps1" -ProjectPath "C:\Antigravity_Projects\01_2026-12-09_PDF-to-DOCX-Converter" -Port 8000
   ```
   Exposes `http://127.0.0.1:8000` at a live `https://*.trycloudflare.com` URL that Lovable or Vercel frontends can call directly.
