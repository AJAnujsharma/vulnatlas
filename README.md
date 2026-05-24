# VulnAtlas

> A **local, deterministic, queryable knowledge base** of vulnerability
> intelligence — CWE, CAPEC, NVD CVE, CISA KEV, FIRST EPSS, and OSV per
> ecosystem — designed to back security scanners and exploitability
> classifiers **without calling an LLM at query time**.

[![python](https://img.shields.io/badge/python-3.11%2B-blue)](#)
[![license](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![status](https://img.shields.io/badge/status-beta-orange)](#)

VulnAtlas pulls authoritative public feeds into a single SQLite database and
a set of rich per-ecosystem JSON dumps that any downstream tool can consume.
It runs the same way on a laptop or in Azure as a scheduled container job.

---

## Why

Most vulnerability scanners use LLMs to *guess* whether a flaw is exploitable.
That's slow, expensive, and non-deterministic. VulnAtlas gives you the
**ground-truth atlas** of weakness taxonomies, attack patterns, exploitation
evidence, and per-ecosystem package mappings — so your scanner can answer
"is this exploitable?" with a SQL query instead.

| Source | Coverage |
|---|---|
| MITRE CWE | ~970 weaknesses with rich descriptions, consequences, mitigations |
| MITRE CAPEC | ~615 attack patterns mapped to CWEs |
| NVD CVE 2.0 | Authoritative CVE record + CVSS v3/v4 (REST API, delta-watermarked) |
| CISA KEV | ~1,600 known-exploited CVEs (live JSON) |
| FIRST EPSS | ~334k exploit-prediction scores (CSV or REST API) |
| OSV.dev | npm, PyPI, Maven, NuGet, Go, crates.io, RubyGems, Packagist, Pub, Hex |

Smoke test on a laptop: **265,085 vulns across 10 ecosystems in ~3 minutes**.

---

## Install

```powershell
git clone <repo>
cd vulnatlas
pip install -e ".[azure,dev]"     # azure = blob uploader, dev = tests + lint
```

Or just the runtime:

```powershell
pip install -e .
```

## Quick start (local)

```powershell
# All ecosystems, bulk-file mode — no API keys needed
vulnatlas --all

# Add fresh NVD CVE data (free key recommended, set $env:NVD_API_KEY first)
vulnatlas --all --nvd-api --nvd-window-days 7

# Live EPSS scores only for the CVEs in your DB
vulnatlas --all --epss-source api-filter
```

Outputs land in `out/`:

| File | Purpose |
|---|---|
| `out/vulnkb.db` | SQLite database, fully joined-ready |
| `out/<ecosystem>.json` | Per-language rich dump |
| `out/all.json` | Combined dump |
| `out/summary.txt` | Counts and top-N stats |

### One-shot refresh script

`scripts/refresh_all.ps1` (PowerShell) and `scripts/refresh_all.sh` (bash)
wrap the full pipeline with deps + envvars set:

```powershell
.\scripts\refresh_all.ps1                # incremental
.\scripts\refresh_all.ps1 -Refresh       # re-download cached sources
.\scripts\refresh_all.ps1 -Clean         # full rebuild
.\scripts\refresh_all.ps1 -WindowDays 30 # widen NVD window
```

Set `NVD_API_KEY` in your shell, or copy `.env.example` → `.env` and fill it
in (the CLI auto-loads `.env` via `python-dotenv`).

### Notebook

`notebooks/run_all.ipynb` exposes the same flows as cells.

---

## Deploy to Azure

VulnAtlas ships with Bicep IaC + scripts to provision a production setup:
Log Analytics, ACR, Storage, Key Vault, Managed Identity, RBAC, and a
scheduled **Container App Job**. Local mode keeps working unchanged.

```powershell
$env:NVD_API_KEY = "<your-key>"
.\scripts\deploy_azure.ps1 -ResourceGroup rg-vulnatlas -Location eastus -RunNow
```

The job runs nightly at 03:00 UTC (configurable cron), refreshes the KB, and
uploads `vulnkb.db` + JSON dumps to `https://<storage>.blob.core.windows.net/vulnatlas/latest/`.

Full guide: **[docs/azure-deployment.md](docs/azure-deployment.md)** —
architecture, RBAC layout, cost estimate, troubleshooting.

---

## Architecture

See **[docs/architecture.md](docs/architecture.md)** for a full diagram and
the output-record contract.

```
src/vulnatlas/
├── cli.py                # CLI orchestrator
├── config.py             # ecosystems + source URLs
├── download.py           # HTTP cache w/ retry+backoff
├── http_utils.py         # shared requests.Session
├── logging_utils.py      # structured logging
├── db.py                 # SQLite schema, watermarks, run log
├── enrich.py             # JOIN + build rich per-vuln dict
├── ingesters/            # one parser per source
│   ├── cwe.py, capec.py, kev.py, epss.py, epss_api.py, nvd_api.py, osv.py
└── storage/
    ├── local.py          # JSON + summary writers
    └── azure_blob.py     # optional Blob uploader

infra/                    # Bicep IaC
├── main.bicep + modules/{acr,identity,keyvault,storage,containerenv,containerjob,rbac,loganalytics}
└── main.parameters.example.json

scripts/
├── refresh_all.{ps1,sh}     # one-shot local refresh
├── deploy_azure.{ps1,sh}    # provision + build/push + update job
└── build_and_push.{ps1,sh}  # Docker build → ACR push

tests/                    # pytest suite (schema, http session, CLI)
docs/                     # architecture + Azure deployment
```

---

## CLI reference

```
vulnatlas [--all | --ecosystems npm,PyPI,...]
          [--refresh] [--skip-download] [--skip-dump]
          [--nvd-api --nvd-window-days N --nvd-api-key KEY]
          [--epss-source {csv|api|api-filter}]
          [--upload-blob]
          [--log-level {DEBUG|INFO|WARNING|ERROR}]
          [--list-ecosystems] [--version]
```

`--upload-blob` requires `pip install vulnatlas[azure]` and the `AZURE_STORAGE_ACCOUNT` env var. Auth uses `DefaultAzureCredential` (managed identity in Azure; `az login` locally).

---

## Tests

```powershell
pytest                    # unit tests (offline; no network)
ruff check src tests      # lint
```

---

## Security notes

- Never commit `.env`. It's in `.gitignore`. Use `.env.example` as a template.
- In Azure the NVD key lives in Key Vault — pulled at runtime via Managed Identity, never written to logs.
- All HTTP calls go through a single retry/backoff session that respects `Retry-After`.

## License

MIT — see [LICENSE](LICENSE).
