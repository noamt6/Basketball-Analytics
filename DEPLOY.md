# Deployment

**Live:** https://plusminus.cloud on **Cloudflare** (Workers static assets, free plan). The dashboard is fully static:
`dashboard.html` + `data.json` + `games/` + `insights.json`, so there is no server and no database at
runtime. Every push to `main` redeploys it.

```
GitHub (main) ──push──► Workers Build: bash scripts/build_site.sh ──► site_dist/ ──► wrangler deploy ──► CDN ──► viewers
```

## How a deploy works

* A Cloudflare **Worker with static assets** (`basketball-analytics`, config in [`wrangler.jsonc`](wrangler.jsonc):
  no script, every request is served from `site_dist/`), connected through Workers Builds to
  `noamt6/Basketball-Analytics`, branch `main`. (Cloudflare's dashboard now creates Git-connected sites as
  Workers; it is the same free static hosting as Pages.)
  * Build command: `bash scripts/build_site.sh`
  * Deploy command: `npx wrangler deploy`
  * Build variable: `SKIP_DEPENDENCY_INSTALL=1` (the build only copies files; no pip install)
  * Custom domains (Worker → Settings → Domains & Routes): `plusminus.cloud`, `www.plusminus.cloud`
    (DNS on Cloudflare; registrar Porkbun).
* `scripts/build_site.sh` copies **only** the served files into `site_dist/` (so `data/`, `infra/`,
  `scripts/` are never published), adds `dashboard.html` again as `index.html` (so `/` works without a
  rewrite), checks every `games/` file arrived and the free-plan limits (20,000 files, 25 MiB each).
* [`cloudflare/_headers`](cloudflare/_headers) sets Cache-Control: 5 min for the entry points, 1 h for
  `games/<season>/index.json` + `player_logs.json`, 30 days for `games/<season>/g/<id>.json`. Pages joins a
  header set by two matching rules, so the rules must not overlap (same `_headers` syntax as Pages).
* Refreshing data is unchanged: rebuild `data.json` / `games/` locally (see CLAUDE.md), commit, push.

Check after a deploy:
```bash
curl -sI https://plusminus.cloud/ | grep -i cache-control                 # max-age=300
curl -sI https://plusminus.cloud/games/2025-2026/index.json | grep -i cache-control
node scripts/qa_responsive_rtl.js site_dist/dashboard.html                 # 226/226 before pushing
```

## Local dev (Docker)

```bash
docker compose up -d db
docker compose run --rm app migrate      # apply schema.sql
docker compose run --rm app ingest       # load data/Basketball_Analytics.xlsx
docker compose run --rm app test         # leaderboards — compare to data/VIEWS.xlsx
docker compose run --rm app export       # writes ./out/data.json
```

Or without Docker: `python -m venv .venv && .venv\Scripts\activate && pip install -r requirements.txt`,
`copy .env.example .env` (set `DB_SSLMODE=disable` for local Postgres), then
`python db_client.py`, `python ingest.py`, `python test_analytics.py`, `python export_dashboard_data.py`.

Preview the dashboard (it now `fetch()`es `data.json`, so it must be served, not opened as `file://`):

```bash
python -m http.server 8000        # from the project root; open http://localhost:8000/dashboard.html
bash scripts/build_site.sh && python -m http.server -d site_dist 8000   # exactly what gets published
```

## Cloud journey: AWS (Aug–Dec 2026) → Cloudflare Pages

The platform was first designed, provisioned and run on **AWS** (`eu-central-1`), all as code in
[`infra/`](infra/) (Terraform):

```
data/*.xlsx ──► ingest (ECS Fargate task, image in ECR) ──► RDS PostgreSQL ──► export ──► data.json
                                                                                     │
       S3 (private, OAC) ◄── dashboard.html + data.json + games/ ◄───────────────────┘
          │        ▲
          │        └── Lambda bball-genai-insights (EventBridge, daily) ── Amazon Bedrock (Nova Lite) ──► insights.json
          ▼
   CloudFront (HTTPS, ACM cert, Israel-only geo restriction) ◄── Route 53 (plusminus.cloud) ◄── viewers
```

* **Aug 2026:** RDS `db.t4g.micro` + Secrets Manager, ECR + ECS Fargate batch image, S3 + CloudFront (OAC),
  CodeBuild for the image. Cost ≈ **$8.9/month**, almost all RDS.
* **Sep 2026 (FinOps):** RDS and its secret were decommissioned (final snapshot kept). The data pipeline
  runs against a local PostgreSQL instead, and the site only needs static files. Custom domain + Route 53 added.
  Cost fell to ≈ **$0.9/month** (Route 53 zone, snapshot, ECR).
* **Oct 2026:** serverless GenAI: a daily Lambda (ARM64) that reads `data.json`, asks Amazon Bedrock for a
  Hebrew tactical summary and writes `insights.json` back to S3.
* **Dec 2026:** the free-plan period ended. Hosting moved to **Cloudflare** (Workers static assets, free, no card), DNS moved
  to Cloudflare, the site opened to all countries, and the AWS account was closed. The GenAI summary is
  frozen at its last run (2026-12-07). Cost: **$0/month**.

What stays in the repo as the record of the AWS build: `infra/` (Terraform, archived), `lambda/`
(GenAI function), `Dockerfile` + `docker-entrypoint.sh` (batch image), `infra/legacy/publish_site.sh`
(the S3 + CloudFront publish script). Restoring AWS = `terraform apply` + re-enabling those pieces.
