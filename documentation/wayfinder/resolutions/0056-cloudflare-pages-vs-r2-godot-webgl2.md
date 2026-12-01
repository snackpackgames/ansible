# Resolution: [Research] Cloudflare Pages vs. R2 static hosting for Godot 4 WebGL2 exports, 25 MiB file limits, Brotli compression, and GitHub Actions PR previews (#56)

- **Parent Map:** [Map: Ansible Deployment & Infrastructure (snackpack.games + Cloudflare + AWS)](https://github.com/snackpackgames/ansible/issues/55) (`#55`)
- **Ticket:** [[Research] Cloudflare Pages vs. R2 static hosting for Godot 4 WebGL2 exports, 25 MiB file limits, Brotli compression, and GitHub Actions PR previews](https://github.com/snackpackgames/ansible/issues/56) (`#56`)
- **Resolved:** 2026-12-01
- **Depends On / Aligned With:** [0003 Resolution — Godot 4 Compatibility WebGL2 Export](0003-godot4-webgl2-nakama-websocket-auth.md), `.github/workflows/ci.yml` (`GODOT_VERSION: 4.5.1-stable`, default branch `master`), `client/export_presets.cfg` (`variant/thread_support=false`, `export_path="export/web/index.html"`)

---

## Executive Summary

> **Primary Finding (Architectural Blocker for Pure Pages / Workers Static Assets):**
> The official pre-compiled **Godot 4.5.1-stable** single-threaded (`nothreads`) Web export template produces an **uncompressed `index.wasm` of ~36.3–38 MiB (~38–39.5 MB)** (~8.5 MiB Gzip / ~7.5 MiB Brotli). Both **Cloudflare Pages** and **Cloudflare Workers Static Assets** enforce a hard **25 MiB (26,214,400 bytes) per-file limit on uncompressed file size at upload time** across all plans (Free through Enterprise). Because Ansible is a **3D** game (`gl_compatibility` WebGL2 — so `disable_3d=yes` cannot be used) and `index.pck` will also grow with 3D meshes, textures, and pre-baked WebAudio assets, **pure Cloudflare Pages and pure Workers Static Assets cannot host standard Godot 4.5.1 Web exports**. **Cloudflare R2 is required** for at least `index.wasm` and `index.pck` (either via a **Hybrid Pages/Workers + R2** setup or **R2 + Custom Domain / Worker**).

| Evaluation Dimension | Cloudflare Pages (Free) | Cloudflare Workers Static Assets (Free) | Cloudflare R2 + Custom Domain / Worker (Free) | Verdict for Ansible (`ansible.snackpack.games`) |
| :--- | :--- | :--- | :--- | :--- |
| **Max Single File Size** | **25 MiB uncompressed** (hard limit, all plans) | **25 MiB uncompressed** (hard limit, all plans) | **5 TiB** multipart / ~5 GiB single PUT (edge cache max: **512 MB** on Free/Pro/Business) | **R2 required** for `index.wasm` (~36–38 MiB) & growing `index.pck`. |
| **Free Tier Quotas** | Unlimited static reqs & bandwidth; 20,000 files; 500 CF builds/mo (bypassed by Direct Upload); 100k/day Functions | Unlimited static reqs; 20,000 files/version; 100k/day Worker invocations (10 ms CPU, 128 MB heap) | **10 GB-mo storage**, **1M Class A ops/mo**, **10M Class B ops/mo**, **$0 egress** (Cache HITs incur **0** Class B ops) | R2 + CDN caching easily fits early/mid-scale traffic at **$0/mo**. |
| **Auto-Compression: `.wasm` (`application/wasm`)** | Yes (default allowlist) | Yes (default allowlist) | Yes on Custom Domain (default allowlist) or pre-compressed `Content-Encoding: br` | `application/wasm` is on Cloudflare's default compression allowlist. |
| **Auto-Compression: `.pck` (`application/octet-stream`)** | **NO** by default (`application/octet-stream` excluded); `_headers` cannot reliably spoof `Content-Encoding` | **NO** by default | **NO** by default — solved cleanly via **Free-plan Compression Rule** (10/zone) OR **pre-compressed `br` upload to R2** | **Must explicitly compress `.pck`** via R2 pre-compression (`Content-Encoding: br`) and/or a zone Compression Rule. |
| **MIME Type Delivery** | Auto-maps `.wasm` → `application/wasm`; `.pck` → `application/octet-stream` | Auto-maps standard web MIME types | **Manual on upload** (R2 returns stored `Content-Type` metadata verbatim) | CI upload to R2 **must** explicitly set `Content-Type: application/wasm` on `index.wasm`. |
| **Root `/` → `index.html` Resolution** | Built-in | Built-in | **Not built-in** (raw R2 Custom Domain returns `404` on `/`) | Requires a **URL Rewrite Transform Rule** (Free: 10/zone) or a lightweight **Worker**. |
| **Default CDN Caching & Version Skew Risk** | Auto-invalidated on deploy; auto `ETag` + `304`; safe with fixed filenames | Auto-invalidated on deploy; auto `ETag` | `.wasm`/`.pck` are **NOT** in Cloudflare's default cached extensions; overwrites do **NOT** auto-purge | Requires a **Cache Rule** (`Eligible for cache`) + either **immutable `releases/<sha>/` prefixes** (zero skew) or explicit **Purge by URL**. |
| **GitHub Actions Direct Deploy & PR Previews** | Native via `cloudflare/wrangler-action@v4` (`<branch>.<project>.pages.dev`); manual cleanup on PR close | Native Version URLs & Previews via `wrangler-action@v4` | DIY via immutable prefixes (`previews/pr-<n>/`) + Worker/Pages router + R2 Lifecycle Rule (auto-expire) | **Hybrid (Pages/Workers shell + R2 immutable binaries)** or **Worker + R2** gives PR previews without the 25 MiB wall. |

---

## 1. Per-File & Total Size Limits: Pages vs. Workers Static Assets vs. R2 vs. Godot 4.5.1

### 1.1 Godot 4.5.1-stable Single-Threaded WebGL2 Export Footprint
- Per `client/export_presets.cfg`, Ansible uses `variant/thread_support=false` and `variant/extensions_support=false` (verified in Resolution #0003).
- In Godot 4.4 / 4.5.x, the official pre-compiled single-threaded Web release template (`web_nothreads_release`, pinned to `GODOT_VERSION: 4.5.1-stable` in `.github/workflows/ci.yml`) produces an **uncompressed `index.wasm` of ~36.3–38 MiB (~38.0–39.5 MB)**.
- Transfer size compresses strongly (~22–25% of raw size): **~8.5–8.9 MB Gzip** and **~7.4–7.8 MB Brotli**.
- **Why custom stripped templates do not eliminate the risk for Ansible:** While 2D-only Godot projects can compile custom SCons templates with `disable_3d=yes` to shrink `.wasm` to ~16 MiB, **Ansible is a 3D game** (`gl_compatibility` WebGL2 battle arenas, 3D lights, low-poly 3D Drifters), so 3D cannot be stripped. Even if an aggressive custom 3D build briefly squeezed `index.wasm` under 25 MiB, maintaining custom Emscripten/SCons template builds in CI breaks alignment with official `4.5.1-stable` binaries — and **`index.pck` will independently cross 25 MiB** as 3D meshes, palettes/textures, and pre-baked WebAudio Ogg/WAV assets (required by 0003 resolution because single-threaded Web `Sample` mode lacks live `AudioEffect` buses) grow.

### 1.2 Cloudflare Pages Limits
Per [Cloudflare Pages — Limits](https://developers.cloudflare.com/pages/platform/limits/):
- **Max individual file size:** **25 MiB (26,214,400 bytes)** — enforced on the **uncompressed file size on upload** (not compressed transfer size). Applies identically across **Free, Pro, Business, and Enterprise** plans. Wrangler fails pre-upload with `Pages only supports files up to 25 MiB in size`. Cloudflare's own limits doc explicitly directs developers to move files > 25 MiB to **Cloudflare R2**.
- **Max file count per site:** **20,000 files** on Free (100,000 on Paid plans with `PAGES_WRANGLER_MAJOR_VERSION=4`).
- **Monthly builds (Free):** **500 builds/month** (1 concurrent build, 20-minute timeout) — **applies only to Cloudflare's hosted Git build system**. Direct Upload via GitHub Actions (`wrangler pages deploy`) uploads prebuilt artifacts and **bypasses Cloudflare's build runner quota**.
- **Bandwidth & static requests:** **Unlimited** on Free.
- **Custom domains & projects (Free):** Up to **100 custom domains** per project; hard cap of **100 Pages projects** per account.
- **Deployment retention:** Deployments are retained for **30 days**, always preserving the **100 most recent deployments** (production + preview combined) and the **active production deployment**.
- **`_headers` limits:** Max **100 header rules**, max **2,000 characters** per line.

### 1.3 Cloudflare Workers Static Assets (Strategic Successor to Pages)
Per [Migrate from Pages to Workers](https://developers.cloudflare.com/workers/static-assets/migration-guides/migrate-from-pages/) and [Workers Static Assets — Limits](https://developers.cloudflare.com/workers/static-assets/limits/):
- Cloudflare officially recommends **Cloudflare Workers (with Static Assets)** over Pages for new projects.
- **Same 25 MiB blocker:** Workers Static Assets enforces the **exact same 25 MiB uncompressed per-file limit** and **20,000 files/version** limit on Free (100,000 on Paid with Wrangler >= 4.34.0).
- **Pricing/quota distinction:** Pure static asset requests are **free and unlimited**; dynamic Worker script invocations count toward the Workers Free quota (**100,000 requests/day**, **10 ms CPU time/request**, **128 MB isolate heap**).
- **Where Workers shines:** A Worker with an **R2 bucket binding** (`env.ASSETS_BUCKET.get(key)`) can stream arbitrarily large `index.wasm` / `index.pck` files straight from R2 via `ReadableStream` without buffering into the 128 MB heap and consuming ~0–2 ms CPU (streaming I/O wait does not count against the 10 ms CPU limit).

### 1.4 Cloudflare R2 Limits & Free Tier
Per [Cloudflare R2 — Pricing](https://developers.cloudflare.com/r2/pricing/), [R2 — Limits](https://developers.cloudflare.com/r2/platform/limits/), and [R2 — Public Buckets](https://developers.cloudflare.com/r2/buckets/public-buckets/):
- **Permanent Free Tier (Standard storage only; Infrequent Access excluded):**
  - **Storage:** **10 GB-month / month** (overage: `$0.015 / GB-month`)
  - **Class A operations** (writes/lists: `PutObject`, `ListObjects`, `CopyObject`): **1 million / month** (overage: `$4.50 / million`)
  - **Class B operations** (reads: `GetObject`, `HeadObject`): **10 million / month** (overage: `$0.36 / million`)
  - **Egress bandwidth:** **$0** (zero egress fees on all tiers)
- **Hard object & upload limits:** **5 TiB** max object size (4.995 TiB multipart; ~5 GiB single-part PUT); 1,024-byte max key length; 8,192-byte max metadata; up to **100,000 buckets** included; up to **100 custom domains** per bucket.
- **`r2.dev` vs. Custom Domain:** `r2.dev` is strictly for dev/testing, has no Cloudflare CDN caching/rules, and enforces variable rate limits (`429`). Production **must** attach a **Custom Domain** (e.g., `ansible.snackpack.games` or `cdn.ansible.snackpack.games`) or front the bucket with a Worker.
- **Edge cache limit & Class B interaction:** On a Custom Domain, Cloudflare's CDN caches files up to **512 MB** (Free/Pro/Business; 5 GB Enterprise). **`cf-cache-status: HIT` responses are served from Cloudflare's edge cache and incur ZERO R2 Class B operations**; `MISS`/`DYNAMIC` requests execute a billable `GetObject` (Class B).

---

## 2. Compression & MIME Delivery (`.wasm` and `.pck`)

### 2.1 Cloudflare Automatic Edge Compression Allowlist
Per [Cloudflare Content Compression](https://developers.cloudflare.com/speed/optimization/content/brotli/content-compression/) and [Compression Rules](https://developers.cloudflare.com/rules/compression-rules/):
- **Minimum size:** 48 bytes for Gzip; 50 bytes for Brotli/Zstandard. No separate small max-size cap exists for compression beyond the 512 MB cacheable file limit on Free/Pro/Business.
- **`application/wasm` (`.wasm`) — AUTO-COMPRESSED:** Explicitly **included** in Cloudflare's default compressible content-type allowlist.
- **`application/octet-stream` (`.pck`) — NOT AUTO-COMPRESSED:** Explicitly **excluded** from Cloudflare's default allowlist because generic binary streams often hold already-compressed media. Serving `index.pck` as `application/octet-stream` without an override sends the raw uncompressed `.pck` over the wire!

### 2.2 Compressing `.pck` (and Maximizing `.wasm` Ratios) on Cloudflare Free Plan
Two primary-source mechanisms solve `.pck` compression cleanly:

1. **Cloudflare Compression Rules (Zone-level — Available on Free Plan):**
   - **Plan availability:** Available on **all plans** — **Free: 10 rules**, Pro: 25, Business: 50, Enterprise: 300.
   - **Rule configuration:** Create a Compression Rule on the `snackpack.games` zone matching:
     ```text
     (http.request.uri.path.extension eq "pck") or (http.response.content_type.media_type eq "application/octet-stream")
     ```
     with **Custom** algorithm order: `brotli`, `gzip`.
   - **Critical caveat:** Zone Compression Rules **only execute on a Custom Domain in your zone** (e.g., `ansible.snackpack.games`). They do **not** run on `*.pages.dev` preview URLs!

2. **Pre-Compression (`brotli -q 11`) + R2 `Content-Encoding: br` Metadata (Recommended for R2):**
   - Pre-compress `index.wasm` and `index.pck` in GitHub Actions at max quality (`brotli -q 11`), keeping the **exact original filenames** (`index.wasm`, `index.pck`) and uploading to R2 with explicit HTTP metadata:
     - `index.wasm` → `Content-Type: application/wasm`, `Content-Encoding: br`
     - `index.pck` → `Content-Type: application/octet-stream`, `Content-Encoding: br`
   - **End-to-end compression behavior:** Per Cloudflare's compression docs, when an origin/R2 returns `Content-Encoding: br`, Cloudflare passes the pre-compressed bytes straight through to browsers sending `Accept-Encoding: br` (every modern WebGL2-capable browser over HTTPS) and transparently decompresses/re-encodes if a client only accepts `gzip` or identity.
   - **Advantages over dynamic edge compression:** Higher Brotli compression ratio (`-q 11` offline vs. lower real-time edge compression level), lower storage usage in R2, zero edge re-compression latency on cache miss, and works identically on both production and preview URLs.
   - **Worker passthrough caveat:** If a Cloudflare Worker proxies R2 objects, do **not** read/buffer the body (`.arrayBuffer()` / `.text()`), preserve `object.writeHttpMetadata(headers)` (including `Content-Encoding`), and ensure streaming passthrough (`encodeBody: "manual"` when constructing responses with pre-encoded streams) so the Worker does not accidentally decompress or double-compress.
   - **Pages `_headers` caveat:** Cloudflare Pages automatically injects `Content-Encoding` only for its own edge-compressed allowlisted assets; attempting to spoof `Content-Encoding: br` via `_headers` on pre-compressed static files uploaded to Pages does **not** reliably integrate with Pages' asset pipeline and should not be relied upon.

### 2.3 MIME Type Verification (`.wasm` and `.pck`)
- **Required for Godot 4 Web:** Browsers require `Content-Type: application/wasm` on `.wasm` for `WebAssembly.instantiateStreaming()` startup optimizations ([Godot Docs — Exporting for the Web](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html)).
- **Cloudflare Pages:** Automatically serves `.wasm` as `application/wasm` and injects `X-Content-Type-Options: nosniff`, `Etag`, and `Access-Control-Allow-Origin: *`.
- **Cloudflare R2:** R2 returns whatever `Content-Type` metadata was stored at upload time. CI scripts uploading via `wrangler r2 object put` or AWS S3 CLI **must explicitly set `Content-Type`** per extension (`text/html; charset=utf-8`, `application/javascript`, `application/wasm`, `application/octet-stream`, `image/png`) rather than trusting default MIME detection.

---

## 3. Cache Invalidation with Fixed Godot Filenames

Per Resolution #0003 and [Godot Docs — Custom HTML page for Web export](https://docs.godotengine.org/en/stable/tutorials/platform/web/customizing_html5_shell.html), `$GODOT_CONFIG` embeds `executable`, `mainPack`, and exact uncompressed byte lengths in `fileSizes` matched to `index.html`, `index.js`, `index.wasm`, and `index.pck`. Renaming these files post-export breaks Godot's loader — which creates a **version-skew hazard** if a returning player loads a new `index.html`/`index.js` paired with a stale cached `index.wasm` or `index.pck`.

### 3.1 Cloudflare Pages Default Caching & `_headers`
Per [Serving Pages](https://developers.cloudflare.com/pages/configuration/serving-pages/) and [Pages — Headers](https://developers.cloudflare.com/pages/configuration/headers/):
- **Automatic deploy invalidation:** Assets remain cached on Cloudflare's edge until the next deployment atomically replaces them.
- **Automatic ETags & revalidation:** Pages automatically emits `Etag` on all `200 OK` responses, responds `304 Not Modified` to matching `If-None-Match` requests, and defaults to revalidating browser caches (`public, max-age=0, must-revalidate` behavior for standard assets).
- **Explicit `_headers` guard (if hosting shell on Pages):**
  ```text
  /index.html
    Cache-Control: public, max-age=0, must-revalidate
  /index.js
    Cache-Control: public, max-age=0, must-revalidate
  ```
- **Zone-rule pitfall:** Do **not** attach a zone-level "Cache Everything" rule on a custom domain pointing to Pages — it operates independently of Pages and can serve stale files across deploys. Also note `_headers` rules are **not** applied to Pages Functions / `_worker.js` responses (set headers in code).

### 3.2 Cloudflare R2 Custom Domain Caching — Three Critical Traps & The Atomic Fix
Per [Default Cache Behavior](https://developers.cloudflare.com/cache/concepts/default-cache-behavior/), [R2 Public Buckets](https://developers.cloudflare.com/r2/buckets/public-buckets/), and [Purge Cache](https://developers.cloudflare.com/cache/how-to/purge-cache/):

1. **Trap 1 — No default root index (`/` → `404`):** A raw R2 Custom Domain has no static website index document setting; visiting `https://ansible.snackpack.games/` returns `404 Not Found` unless you configure either a **Transform Rule (URL Rewrite)** (`http.request.uri.path eq "/"` → `/index.html`; Free plan: 10 rules/zone) or a **Worker**.
2. **Trap 2 — `.wasm` and `.pck` are NOT cached by default (`cf-cache-status: DYNAMIC`):** Cloudflare's default cache behavior matches by **file extension**, and neither `.wasm` nor `.pck` (nor `.html`) is in Cloudflare's default cached extension list. Without an explicit **Cache Rule** (Free plan: 10 rules/zone) setting **Cache eligibility: Eligible for cache** for `.wasm` and `.pck`, every player download bypasses the CDN edge cache and incurs an R2 Class B `GetObject`.
3. **Trap 3 — Overwriting fixed keys in R2 does NOT auto-purge edge cache:** Overwriting `/index.js`, `/index.wasm`, and `/index.pck` in place leaves stale copies in Cloudflare's CDN until TTL expiry or an explicit **Cache Purge API** call — creating a skew window where `index.js` and `index.pck`/`index.wasm` can mismatch across PoPs.

### 3.3 Recommended Zero-Skew Caching Strategy for R2
Store every build under an **immutable versioned prefix** in R2 while keeping Godot's exact filenames intact inside each prefix:
```text
releases/<git-sha>/index.html
releases/<git-sha>/index.js
releases/<git-sha>/index.wasm   (Content-Type: application/wasm, Content-Encoding: br)
releases/<git-sha>/index.pck    (Content-Type: application/octet-stream, Content-Encoding: br)
```
- Serve all assets under `releases/<git-sha>/*` with `Cache-Control: public, max-age=31536000, immutable` (plus a Cache Rule marking `Eligible for cache`) → near-100% CDN Cache HIT ratio and near-zero R2 Class B ops.
- **Two clean atomic cutover patterns (to compare in Grilling #59):**
  - **Pattern 1 — Atomic Pointer via Worker (Zero-Skew, Instant Rollback):** A tiny Worker on `ansible.snackpack.games` (or Pages Function on `index.html`) maps `/` and `/index.*` to the active `releases/<git-sha>/` prefix (or serves `index.html` with `Cache-Control: public, max-age=0, must-revalidate` and rewrites/streams from the build's pinned prefix). Updating the pointer flips all 4 files atomically with zero purge race and instant rollback. *(Cost note: Worker routes count against the 100k req/day Free Worker quota, unless only `index.html` hits the Worker and `.wasm`/`.pck`/`.js` load directly from a cached R2 Custom Domain at `/releases/<git-sha>/...`!)*
  - **Pattern 2 — Overwrite Fixed Paths + Purge by URL (Zero-Worker):** Upload `index.wasm` and `index.pck` first, then `index.js`, then `index.html` (all with `Cache-Control: public, max-age=0, must-revalidate` for browser revalidation + Edge TTL via Cache Rule), then call Cloudflare **Purge by URL** for the 4 fixed URLs immediately after upload. Simpler and uses 0 Worker invocations, but carries a brief multi-second skew window during edge purge propagation.

---

## 4. Direct GitHub Actions Deploys, PR Previews & Least-Privilege Permissions

### 4.1 `cloudflare/wrangler-action@v4` & Direct Upload Mechanics
Per [Use Direct Upload with Continuous Integration](https://developers.cloudflare.com/pages/how-to/use-direct-upload-with-continuous-integration/) and [`cloudflare/wrangler-action`](https://github.com/cloudflare/wrangler-action):
- **Current action version:** **`cloudflare/wrangler-action@v4`** (defaults to Wrangler v4; `@v3` is legacy). Supports `apiToken`, `accountId`, `command`, and `gitHubToken: ${{ secrets.GITHUB_TOKEN }}` (which creates GitHub Deployments, commit statuses, and PR preview links; requires workflow job `permissions: { contents: read, deployments: write }`).
- **Initializing the Production Branch for `ansible`:** Because this repo's default branch is **`master`** (`.github/workflows/ci.yml`), create the Direct Upload project with:
  ```bash
  npx wrangler pages project create ansible-web --production-branch=master
  ```
- **Production vs. PR Preview Routing:**
  - `push` to `master` → deploys to **Production** (bound to custom domain `ansible.snackpack.games`).
  - `pull_request` / non-production branch → `wrangler pages deploy <dir> --project-name=ansible-web --branch=<branch>` deploys to **`<branch>.<project>.pages.dev`** and **`<hash>.<project>.pages.dev`** (automatically tagged `X-Robots-Tag: noindex`).
- **Custom Domain Binding:** Attach `ansible.snackpack.games` under Pages → Custom Domains (up to 100 per project on Free). When `snackpack.games` is a Cloudflare zone in the same account, Cloudflare automatically creates and manages the CNAME record.
- **PR Preview Cleanup on PR Close:** Direct Upload does **not** automatically delete preview deployments when a GitHub PR closes (Cloudflare auto-prunes only after 30 days, excluding the 100 most recent deployments). Add a `pull_request: types: [closed]` job that lists deployments for the closed branch (`wrangler pages deployment list --project-name=ansible-web --json`) and removes them via:
  ```bash
  npx wrangler pages deployment delete <DEPLOYMENT_ID> --project-name=ansible-web --force
  ```
  (or `DELETE /accounts/{account_id}/pages/projects/{project_name}/deployments/{deployment_id}`). Note: the active production deployment cannot be deleted.

### 4.2 PR Previews When Binaries Live in R2
Because `index.wasm` (~36–38 MiB) cannot be uploaded to Pages directly:
- **Hybrid (Pages shell + R2 binaries):** Upload each PR's `index.wasm` and `index.pck` to R2 under `previews/pr-<number>/<sha>/` (with CORS allowing `*.<project>.pages.dev`, or streamed same-origin via a Pages Function / `_worker.js` bound to R2), while Pages deploys `index.html`, `index.js`, and icons via `wrangler-action@v4` to `<branch>.<project>.pages.dev`.
  - **Cleanup on PR close:** Delete the Pages preview deployment via `wrangler pages deployment delete --force` **and** delete the R2 prefix `previews/pr-<number>/` — backed up by an **R2 Object Lifecycle Rule** automatically expiring anything under `previews/` after 7–14 days so abandoned PRs never bloat the 10 GB Free tier.
- **Pure R2 + Worker (No Pages):** Upload all 4 files (`index.html`, `index.js`, `index.wasm`, `index.pck`) to `releases/<sha>/` (prod) or `previews/pr-<number>/` (PR), and route `pr-<number>.preview.ansible.snackpack.games` (or `preview.ansible.snackpack.games/pr-<number>/`) via a single Worker reading R2. Cleanup is simply deleting the R2 prefix + Lifecycle Rule backup.

### 4.3 Exact Least-Privilege Cloudflare API Token Permissions
Per [Cloudflare API Token Permissions](https://developers.cloudflare.com/fundamentals/api/reference/permissions/) and Wrangler docs:

| Workflow / Operation | Required Token Scope & Permission | Least-Privilege Scoping |
| :--- | :--- | :--- |
| **Pages Direct Upload + Preview Delete** | `Account` → **`Cloudflare Pages: Edit`** | Scope to the single Cloudflare Account. Add `Account` → **`Workers Scripts: Edit`** *only* if deploying Pages Functions / `_worker.js`. |
| **R2 Asset Upload & Preview Cleanup** | `Account` → **`Workers R2 Storage: Edit`** *(or a bucket-scoped R2 S3 API Token with **Object Read & Write**)* | Prefer a **bucket-scoped R2 API Token** limited solely to the `ansible-web` bucket for CI uploads/deletes. |
| **Worker Deploy (if using R2-fronting Worker or Workers Static Assets)** | `Account` → **`Workers Scripts: Edit`** + `Zone` → **`Workers Routes: Edit`** | Scope Zone permission strictly to `snackpack.games`. |
| **Zone Cache Purge (only if overwriting fixed R2 keys)** | `Zone` → **`Zone: Read`** + `Zone` → **`Cache Purge: Purge`** | Scope strictly to `snackpack.games` (both `Zone: Read` and `Cache Purge: Purge` are required for API purge calls). |

---

## 5. Downstream Decision Implications (For Grilling Ticket #59)

Ticket #56 eliminates **"Pure Cloudflare Pages"** and **"Pure Cloudflare Workers Static Assets"** as viable standalone options for standard `4.5.1-stable` 3D Web exports because of the **25 MiB uncompressed file limit** vs. Godot's **~36–38 MiB `index.wasm`**. Grilling ticket **#59** should lock in one of these three concrete architectures:

1. **Architecture A — Hybrid: Cloudflare Pages (Shell & PR Preview UX) + R2 Custom Domain (Immutable `releases/<sha>/` for `.wasm` & `.pck`)**
   - *Pros:* Zero Worker invocation quota consumption for heavy `.wasm`/`.pck` downloads (direct CDN-cached R2 Custom Domain); native `wrangler-action@v4` GitHub Deployments & `<branch>.<project>.pages.dev` preview links; zero skew via immutable SHA prefixes; `$0/mo` well into launch.
   - *Cons:* Requires either a custom HTML shell pointing `EngineConfig` (`executable` / `mainPack`) to the R2 Custom Domain with CORS enabled, **or** a Pages Function proxying `/index.wasm` & `/index.pck` same-origin from an R2 binding (which uses 2 Worker invocations per cold page load against the 100k/day Free cap).
2. **Architecture B — Pure Cloudflare R2 (All 4 Export Files in Immutable `releases/<sha>/` + `previews/pr-<n>/`) + Minimal Routing Worker**
   - *Pros:* Single storage system, zero 25 MiB limit for any file, native same-origin serving (no CORS config needed for Godot loader), atomic pointer cutover with zero version skew, clean PR previews under `preview.ansible.snackpack.games/pr-<n>/` or wildcard subdomain, R2 Lifecycle auto-cleanup, unmodified Godot `export_presets.cfg` output.
   - *Cons:* Every uncached request through a Worker counts against the **100,000 req/day** Free Workers quota (mitigated if Worker only serves `index.html` or if upgraded to Workers Paid `$5/mo` for 10M req/mo); requires custom GitHub Actions step to comment PR preview URLs.
3. **Architecture C — Pure Cloudflare R2 Custom Domain (Zero-Worker) + Zone Rules (URL Rewrite `/` → `/index.html`, Cache Rule for `.wasm`/`.pck`, Compression Rule for `.pck` or pre-compressed `br`) + Purge-by-URL in CI**
   - *Pros:* Simplest runtime (zero Worker code, zero 100k/day Worker cap), all traffic served directly from Cloudflare's CDN cache (`0` R2 Class B ops on cache HIT).
   - *Cons:* Brief multi-second version-skew window during Cache Purge on deploy; PR previews require either a second preview bucket/custom domain or subpath directory rewrite rules (limited on Free plan without regex Transform Rules).

---

## 6. Primary Sources Cited

- Cloudflare Docs — *Pages Platform Limits*: https://developers.cloudflare.com/pages/platform/limits/
- Cloudflare Docs — *Serving Pages (Caching, ETags, Default Headers)*: https://developers.cloudflare.com/pages/configuration/serving-pages/
- Cloudflare Docs — *Pages Custom Headers (`_headers`)*: https://developers.cloudflare.com/pages/configuration/headers/
- Cloudflare Docs — *Pages Custom Domains*: https://developers.cloudflare.com/pages/configuration/custom-domains/
- Cloudflare Docs — *Pages Preview Deployments*: https://developers.cloudflare.com/pages/configuration/preview-deployments/
- Cloudflare Docs — *Use Direct Upload with Continuous Integration*: https://developers.cloudflare.com/pages/how-to/use-direct-upload-with-continuous-integration/
- Cloudflare Docs — *Pages Direct Upload*: https://developers.cloudflare.com/pages/get-started/direct-upload/
- Cloudflare Docs — *Workers Static Assets Limits*: https://developers.cloudflare.com/workers/static-assets/limits/
- Cloudflare Docs — *Migrate from Pages to Workers*: https://developers.cloudflare.com/workers/static-assets/migration-guides/migrate-from-pages/
- Cloudflare Docs — *Workers Platform Limits*: https://developers.cloudflare.com/workers/platform/limits/
- Cloudflare Docs — *R2 Pricing & Free Tier*: https://developers.cloudflare.com/r2/pricing/
- Cloudflare Docs — *R2 Platform Limits*: https://developers.cloudflare.com/r2/platform/limits/
- Cloudflare Docs — *R2 Public Buckets & Custom Domains*: https://developers.cloudflare.com/r2/buckets/public-buckets/
- Cloudflare Docs — *Use R2 from Workers (Streaming)*: https://developers.cloudflare.com/r2/api/workers/workers-api-usage/
- Cloudflare Docs — *Content Compression (Brotli/Gzip Allowlist & End-to-End Compression)*: https://developers.cloudflare.com/speed/optimization/content/brotli/content-compression/
- Cloudflare Docs — *Compression Rules (Availability, Quotas & Custom Expressions)*: https://developers.cloudflare.com/rules/compression-rules/
- Cloudflare Docs — *Default Cache Behavior (Default Cached Extensions & 512 MB Limit)*: https://developers.cloudflare.com/cache/concepts/default-cache-behavior/
- Cloudflare Docs — *Purge Cache*: https://developers.cloudflare.com/cache/how-to/purge-cache/
- Cloudflare Docs — *Transform Rules — URL Rewrite*: https://developers.cloudflare.com/rules/transform/url-rewrite/
- Cloudflare Docs — *API Token Permissions*: https://developers.cloudflare.com/fundamentals/api/reference/permissions/
- Cloudflare Docs — *Wrangler Commands (`wrangler pages`)*: https://developers.cloudflare.com/workers/wrangler/commands/#pages
- `cloudflare/wrangler-action` Repository & Releases (`@v4`): https://github.com/cloudflare/wrangler-action
- Godot Engine Docs — *Exporting for the Web*: https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html
- Godot Engine Docs — *Custom HTML page for Web export*: https://docs.godotengine.org/en/stable/tutorials/platform/web/customizing_html5_shell.html
- Godot Engine Docs — *Optimizing a build for size*: https://docs.godotengine.org/en/stable/contributing/development/compiling/optimizing_for_size.html
