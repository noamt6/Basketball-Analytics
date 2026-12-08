# PlusMinus IL · פלוס מינוס

Advanced stats for the Israeli Basketball Super League.

**Live site: https://plusminus.cloud**

[![Home page](screenshots/home.png)](https://plusminus.cloud)

The official league site (basket.co.il) publishes box scores and season totals, but not much beyond
that. PlusMinus IL takes 10 seasons of that data (2016-17 to 2025-26, regular season and playoffs)
and turns it into a Hebrew/English dashboard with deeper stats:

- standings, team pages, rosters, box scores and game logs
- shooting efficiency (TS%, eFG%), per-36 numbers, PIR, Four Factors
- a player card with a percentile skill radar, a head-to-head compare and a shot map by zone

[![Player card: skill radar](screenshots/player.png)](https://plusminus.cloud)

## How it works

```
basket.co.il  ->  Python scrapers  ->  one Excel workbook per season  ->  PostgreSQL
                                                                            |
                                          metrics.py (TS%, eFG%, per-36...) v
                                                                         data.json  ->  dashboard.html
```

- **Data:** Python scripts scrape the league site, load each season into PostgreSQL and export a
  single `data.json`. Per-game box scores are scraped separately into `games/`.
- **Dashboard:** one static page, `dashboard.html`, in plain JavaScript with hand-drawn SVG charts.
  No framework and no backend. It loads `data.json` when it opens, and box scores only when needed.
- **Hosting:** Cloudflare, free plan. A push to `main` rebuilds and publishes the site.

## From AWS to Cloudflare

From August to December 2026 the project ran on AWS, set up with Terraform: S3 and CloudFront for
the site, RDS PostgreSQL, ECS Fargate for the data jobs, and a daily Lambda that used Amazon Bedrock
to write a short Hebrew summary of the league.

The database was the biggest cost even though only the data jobs used it, so I shut it down first
and moved the data work to a local PostgreSQL. When the AWS free plan ended, the site only needed
static files, so I moved it to Cloudflare at $0 a month and closed the AWS account. The Terraform
code (`infra/`) and the Lambda (`lambda/`) are still here. [DEPLOY.md](DEPLOY.md) has the full
story, with the cost at each step.

## Things that were harder than expected

- **Players who change teams.** The league site gives a player a new ID when he moves mid-season,
  so the same person shows up twice. The box scores are matched back to one player by name.
- **A bad column in the source data.** In the original 2023-24 sheet, field goals for Maccabi Tel
  Aviv counted only 2-pointers, so TS% and eFG% were wrong for those players. A data check caught it
  (some rows had more 3-pointers than field goals, which is impossible), the fix was verified against
  the league site, and the same checks now run on every row.
- **Only box-score data.** There is no shot location or play-by-play data, so the shot map works
  by zone, and the skill radar compares each player with others at the same position.

## Checks

```bash
python scripts/check_data_quality.py   # the source data: impossible rows, totals that don't add up
node scripts/qa_audit_agent.js         # data.json math + layout tests (Playwright, phone to desktop, he/en)
```

## Run it locally

```bash
python -m venv .venv && .venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env                    # PostgreSQL connection
python ingest.py                          # load a season workbook into PostgreSQL
python export_dashboard_data.py           # write data.json
bash scripts/build_site.sh && python -m http.server -d site_dist 8000
```

Then open http://localhost:8000.

## How it was made

I built this project working with [Claude Code](https://claude.com/claude-code) as an AI coding
agent: I planned the features, broke the work into tasks, reviewed the results against the
league's own numbers and set up the data checks and tests that keep it correct.

## More

- [DEV_NOTES.md](DEV_NOTES.md): detailed notes on the data, the fixes and every part of the dashboard
- [DEPLOY.md](DEPLOY.md): how the site is published, and the AWS history
- Data: [basket.co.il](https://basket.co.il), the official site of the Israeli Basketball Super League
