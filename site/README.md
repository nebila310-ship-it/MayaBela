# smartschool.majobridge.com

Public marketing and demo-request site for **Majo Bridge OS**. It does **not** replace the Flutter school app. This page does not link to the live product.

- Marketing host: `https://smartschool.majobridge.com`
- Demo and pricing CTAs open WhatsApp `+251 912 798 279` (also listed: `+251 939 288 539`)
- About us: company facts plus the three co-founders (Nabil Ahmed, Desaalegn Hailu, Yared H/Micheal)

## Local preview

```bash
python3 -m http.server 4173 --bind 127.0.0.1 --directory site
```

Open http://127.0.0.1:4173 then click **About us**.

## If terminal deploy fails

`wrangler login` often fails in Cursor/remote terminals (no browser callback). Do **not** paste an API token into chat.

**Working path — Cloudflare dashboard (no terminal):**

1. Download `smartschool_pages_direct_upload.zip` (or zip the `site` folder yourself so `index.html` is at the **root** of the zip, not inside a `site/` folder).
2. Open https://dash.cloudflare.com → **Workers & Pages**.
3. Open project **majobridge-smartschool** (this is **not** `mayabela`).
4. **Create deployment** / **Direct Upload** → upload that zip → **Deploy**.
5. Open https://smartschool.majobridge.com/#about and press **Ctrl+Shift+R**.

After this branch is on `master`, GitHub Action **Deploy SmartSchool Pages** publishes the same folder using the repo’s Cloudflare secrets.

### Once on your PC

1. Install Node.js LTS from https://nodejs.org (needed for Wrangler).
2. Open the MayaBela folder in a terminal (the folder that contains `site\index.html`).
3. Get the About us / founders files on this machine:

```bash
git fetch origin
git checkout cursor/smartschool-founders-about-ff2b
```

4. Sign in to Cloudflare (a browser window opens the first time):

```bash
npx --yes wrangler@4 login
```

Approve Wrangler, then confirm:

```bash
npx --yes wrangler@4 whoami
```

5. First time only: in Cloudflare → **Workers & Pages** → **Create** → **Pages** → **Direct Upload**. Project name: `majobridge-smartschool`.

6. Deploy the `site` folder:

**Windows (double-click or cmd):**

```bat
deploy-smartschool-pages.cmd
```

**Windows / Mac / Linux (same command):**

```bash
npx --yes wrangler@4 pages deploy site --project-name=majobridge-smartschool --commit-dirty=true
```

7. Open https://smartschool.majobridge.com/#about and press **Ctrl+Shift+R** (hard refresh). You should see **About us** in the top pill and the three co-founders.

### If login fails

- Use the Cloudflare account that already owns `smartschool.majobridge.com`.
- Do not paste an API token into chat. If you use a token, set `CLOUDFLARE_API_TOKEN` on your own PC only.

### DNS (already done if the name works today)

Registrar for `majobridge.com`:

- `smartschool` CNAME → the Pages hostname for `majobridge-smartschool`
- Reserve `www`, `smartschool`, `app`, `api`, `mail`, `admin`, `platform` so they are never used as a school slug

### School app (different site)

The Flutter product stays on https://mayabela.pages.dev via `deploy-cloudflare-pages.cmd`. That script must not be used for this marketing folder.
