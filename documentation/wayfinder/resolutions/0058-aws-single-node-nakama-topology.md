# Resolution: [Research] Low-cost AWS single-node topology for Nakama 3.26 (Go + Rust WASM) and PostgreSQL (#58)

- **Parent Map:** [Map: Ansible Deployment & Infrastructure (snackpack.games + Cloudflare + AWS)](https://github.com/snackpackgames/ansible/issues/55) (`#55`)
- **Ticket:** [[Research] Low-cost AWS single-node topology for Nakama 3.26 (Go + Rust WASM) and PostgreSQL: EC2 (Graviton/x86) vs. Lightsail, container registry, and backup costs](https://github.com/snackpackgames/ansible/issues/58) (`#58`)
- **Resolved:** 2026-12-01
- **Target Budget Evaluated:** `$10–$25/mo` (`us-east-1`, 730 hrs/month)

---

## Executive Summary

For **Ansible**'s single-node authoritative backend (**Nakama 3.26.0** + Go plugin + **`wazero`** AOT **`Sim Core`** + **PostgreSQL 15/16** + `cloudflared`), **EC2 Graviton (`t4g`) in an IPv6-only VPC subnet** paired with **AWS ECR**, **AWS SSM (`SendCommand`)**, **S3 nightly `pg_dump`**, and **Cloudflare Tunnel (`--edge-ip-version 6`)** is the strongest overall topology: it eliminates the `$3.65/mo` AWS public IPv4 charge, requires **zero open inbound ports and zero static AWS/SSH keys**, starts at **`$14.88/mo`** On-Demand on `t4g.small` (2 GiB) for alpha/playtest, and scales in-place to **`~$20.29/mo`** on `t4g.medium` (4 GiB) under a 1-Year No Upfront Compute Savings Plan.

> **Critical Networking Interlock Discovered:** **`ghcr.io` does not publish IPv6 (`AAAA`) DNS records.** Choosing an IPv6-only host (EC2 without public IPv4, or Lightsail IPv6-only) to save `$2.00–$3.65/mo` **breaks direct pulls from GHCR** (and AWS NAT64/NAT Gateway costs `~$32.85/mo`, defeating the savings). By contrast, **AWS ECR dual-stack** (`<acct>.dkr-ecr.us-east-1.on.aws`), **AWS SSM dual-stack**, **AWS S3 dual-stack**, **Docker Hub** (`registry-1.docker.io`), and **Cloudflare Tunnel** (`--edge-ip-version 6`) all work natively over IPv6—making **ECR (`~$0.10–$0.25/mo`)** strictly cheaper and cleaner than paying `$3.65/mo` for a public IPv4 solely to reach GHCR.

### Monthly Cost Comparison (`us-east-1`, 730 hrs/mo)

Assumes: single-node Docker Compose (`nakama` + `postgres` + `cloudflared`), `<5 GB` compressed nightly `pg_dump` backups in S3 Standard (`~$0.12/mo`), `<100 GB/mo` backend JSON/WebSocket egress (`$0.00` under AWS's permanent 100 GB Free Tier; Godot WebGL2 static assets hosted on Cloudflare, not AWS), and 30 GB EBS `gp3` (`$2.40/mo`) for EC2 options.

| Topology Option | Arch / Specs | Compute / mo | Disk / mo | Public IPv4 / mo | Registry + S3 Backups / mo | **Total / mo** | Zero-SSH Deploy & IAM Profile | Budget Fit (`$10–$25`) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- | :--- |
| **EC2 `t4g.small` (IPv6-only, On-Demand)** | ARM64 · 2 vCPU · 2 GiB | `$12.26` | `$2.40` (30 GB gp3) | `$0.00` (EIGW + Tunnel) | `$0.22` (ECR + S3) | **`$14.88`** | Native SSM (`$0`) + IAM Profile | **Yes (Alpha/Beta; tight RAM)** |
| **EC2 `t4g.small` (IPv6-only, 1-yr Compute SP)** | ARM64 · 2 vCPU · 2 GiB | `~$8.83` | `$2.40` (30 GB gp3) | `$0.00` (EIGW + Tunnel) | `$0.22` (ECR + S3) | **`~$11.45`** | Native SSM (`$0`) + IAM Profile | **Yes (Lowest-cost EC2)** |
| **EC2 `t4g.small` (Dual-stack IPv4, On-Demand)** | ARM64 · 2 vCPU · 2 GiB | `$12.26` | `$2.40` (30 GB gp3) | `$3.65` | `$0.12` (GHCR pub + S3) | **`$18.43`** | Native SSM (`$0`) + IAM Profile | **Yes** |
| **EC2 `t4g.medium` (IPv6-only, 1-yr Compute SP)** | ARM64 · 2 vCPU · 4 GiB | `~$17.67` | `$2.40` (30 GB gp3) | `$0.00` (EIGW + Tunnel) | `$0.22` (ECR + S3) | **`~$20.29`** | Native SSM (`$0`) + IAM Profile | **Yes (Recommended Launch)** |
| **EC2 `t4g.medium` (IPv6-only, On-Demand)** | ARM64 · 2 vCPU · 4 GiB | `$24.53` | `$2.40` (30 GB gp3) | `$0.00` (EIGW + Tunnel) | `$0.22` (ECR + S3) | **`$27.15`** | Native SSM (`$0`) + IAM Profile | Slightly over until SP |
| **EC2 `t3.small` (IPv6-only, On-Demand)** | x86_64 · 2 vCPU · 2 GiB | `$15.18` | `$2.40` (30 GB gp3) | `$0.00` (EIGW + Tunnel) | `$0.22` (ECR + S3) | **`$17.80`** | Native SSM (`$0`) + IAM Profile | **Yes (x86 fallback)** |
| **Lightsail 2 GB (Dual-stack)** | x86_64 · 2 vCPU · 2 GiB | `$12.00` | Included (60 GB SSD) | `$0.00` (Bundled) | `$0.12`–`$1.00` (S3 or LS bucket) | **`$12.12–$13.00`** | No native IAM/SSM (SSH or paid hybrid SSM) | **Yes (Simplest flat-rate)** |
| **Lightsail 4 GB (Dual-stack)** | x86_64 · 2 vCPU · 4 GiB | `$24.00` | Included (80 GB SSD) | `$0.00` (Bundled) | `$0.12`–`$1.00` (S3 or LS bucket) | **`$24.12–$25.00`** | No native IAM/SSM (SSH or paid hybrid SSM) | **Borderline (at cap)** |
| **Lightsail 4 GB (IPv6-only)** | x86_64 · 2 vCPU · 4 GiB | `$20.00` | Included (80 GB SSD) | `$0.00` (No IPv4) | `$0.22`–`$1.10` (ECR + S3/LS) | **`$20.22–$21.10`** | No native IAM/SSM; breaks `ghcr.io` | **Yes (but no IPv4/GHCR)** |
| **ECS Fargate + RDS (`db.t4g.micro`)** | ARM64 · 0.5 vCPU/1 GB + 1 GB DB | `$14.42` + `$11.68` | `$2.30` (20 GB RDS gp3) | `$0.00`–`$3.65` (no ALB) | `$0.10` (ECR) | **`$28.50–$46.47+`** | Managed control plane | **No (Exceeds budget)** |

---

## 1. Compute Comparison, Exact Monthly Pricing (`us-east-1`) & Safe RAM Sizing

### 1.1 AWS Lightsail Linux Bundles (`us-east-1`)
Lightsail runs exclusively on **x86_64** hardware and splits Linux pricing into **Dual-stack** and **IPv6-only**:
- **2 GB / 2 vCPU / 60 GB SSD / 3 TB transfer:** `$12.00/mo` Dual-stack | `$10.00/mo` IPv6-only
- **4 GB / 2 vCPU / 80 GB SSD / 4 TB transfer:** `$24.00/mo` Dual-stack | `$20.00/mo` IPv6-only
- Static IPv4 is free while attached (Dual-stack); snapshots `$0.05/GB-mo` incremental; IN + OUT traffic both count toward bundled TB transfer.

### 1.2 AWS EC2 (`us-east-1`, Linux)
- **`t4g.small` (ARM64, 2 vCPU, 2 GiB):** `$0.0168/hr` = **`$12.26/mo`** On-Demand (`~$8.83/mo` 1-yr No Upfront Compute SP).
- **`t4g.medium` (ARM64, 2 vCPU, 4 GiB):** `$0.0336/hr` = **`$24.53/mo`** On-Demand (`~$17.67/mo` 1-yr No Upfront Compute SP).
- **`t3.small` (x86_64, 2 vCPU, 2 GiB):** `$0.0208/hr` = **`$15.18/mo`** On-Demand (`~$10.95/mo` 1-yr Compute SP).
- **EBS `gp3`:** `$0.08/GB-mo` with 3,000 IOPS / 125 MB/s baseline free (`30 GB = $2.40/mo`).
- **Public IPv4 charge (`$0.005/hr` = `$3.65/mo`):** Eliminated on EC2 by using an **IPv6-only subnet + Egress-Only Internet Gateway (`$0/mo`) + Cloudflare Tunnel (`--edge-ip-version 6`)**. Never add a NAT Gateway (`~$32.85/mo`).
- **Internet Egress:** First **100 GB/mo free** permanently across AWS, `$0.09/GB` thereafter.

### 1.3 Why ECS Fargate + RDS Exceeds `$10–$25/mo`
- Minimum ARM64 Fargate (`0.5 vCPU / 1 GB` = `$14.42/mo`) + `db.t4g.micro` RDS (`$11.68` + `$2.30` gp3 = `$13.98/mo`) starts at **`$28.40/mo`** with no ALB/public IPv4, reaching `$44.60–$46.47+/mo` with an ALB or 2 GB task.

### 1.4 Safe RAM Sizing (2 GB vs. 4 GB)
- **2 GB (`t4g.small` / Lightsail `$12`) is viable for Alpha/Playtest (`<~100 CCU`)** only with explicit guardrails: Docker Compose `mem_limit`, `GOMEMLIMIT=640MiB`, tuned PostgreSQL (`shared_buffers=256MB`, `work_mem=4MB`, `max_connections=50`), 1–2 GB swapfile (`vm.swappiness=10`), and `#2`/`#49`'s `wazero` `WithMemoryLimitPages(256)` + bounded `api.Module` pool.
- **4 GB (`t4g.medium` at `~$20.29/mo` w/ 1-yr SP)** is the comfortable zero-OOM-pressure production floor.

---

## 2. Multi-Arch `linux/arm64` Support: Nakama `3.26.0`, `wazero` & GitHub Actions

- **Nakama Docker images:** Official `heroiclabs/nakama:3.26.0` and `heroiclabs/nakama-pluginbuilder:3.26.0` both publish multi-arch `linux/amd64` and `linux/arm64` manifests; `rust:1.83-bookworm` also publishes `linux/arm64` and compiles arch-independent `wasm32-unknown-unknown`.
- **Two Concrete Verification Risks Caught:**
  1. **Go version mismatch in live `server/go.mod`:** Nakama `v3.26.0` was built with **Go `1.23.5`** (`nakama-common v1.36.0`), while live `server/go.mod:3` specifies **`go 1.24`**. Must align `server/go.mod` with the pinned Nakama pluginbuilder Go version and remove runtime `go mod tidy` (per `#49`).
  2. **CI `linux/arm64` `plugin.Open` smoke test required:** Heroic Labs fixed a historical `arm64` `GOARCH` Dockerfile issue in a later release; run a native `ubuntu-24.04-arm` build + `plugin.Open` smoke test in CI before provisioning Graviton.
- **`wazero` AOT Compiler:** Natively compiles WebAssembly to machine code on **both `linux/amd64` and `linux/arm64`** (zero interpreter fallback on Graviton).
- **GitHub Actions ARM64 runners (`ubuntu-24.04-arm`):** Free and unlimited on public repos (`snackpackgames/ansible` is public); cheaper than x64 on private repos (`$0.005/min` vs `$0.006/min`). Eliminates slow QEMU cross-builds.

---

## 3. Container Registry & Deploy Delivery: GHCR vs. AWS ECR

| Dimension | GHCR (`ghcr.io`) | AWS ECR (Private, `us-east-1`) |
| :--- | :--- | :--- |
| **Storage (~300–500 MB image)** | `$0.00` (public repo) | `$0.10/GB-mo` (`~$0.15–$0.25/mo` keeping last 3–5 images via Lifecycle Policy) |
| **Host Pull Transfer** | `$0.00` inbound to EC2 (counts vs Lightsail IN+OUT quota) | **`$0.00/GB`** same-region AWS transfer |
| **CI Push Auth** | Built-in `GITHUB_TOKEN` | **GitHub OIDC → AWS IAM Role** (zero static keys) |
| **Host Pull Auth** | Anonymous if public (exposes `.so`/`.wasm`), or PAT if private | **EC2 IAM Instance Profile** (short-lived tokens, keeps image private) |
| **IPv6-Only EC2 Support** | **FAILS (no `AAAA` record on `ghcr.io`)** | **WORKS NATIVELY** (`<acct>.dkr-ecr.us-east-1.on.aws`) |

**Takeaway:** Pairing **IPv6-only EC2 + ECR (`~$0.15/mo`)** saves **`~$3.50/mo` net** over paying `$3.65/mo` for an EC2 public IPv4 solely to reach GHCR, while keeping compiled backend images private and eliminating static pull tokens.

---

## 4. Remote Deploy, Nightly Backups & Outbound Egress Costs

- **Zero-SSH Deploy:** **EC2 + AWS SSM (`SendCommand` / Session Manager)** is **`$0.00`** on standard EC2 instances and works natively over IPv6 dual-stack endpoints (`ssm.us-east-1.api.aws`), triggered by GitHub Actions OIDC with zero SSH keys and zero port 22. Lightsail has no native SSM (requires SSH key or paid hybrid activation at `$0.05/session` + `$0.002/invocation`).
- **Nightly `pg_dump` to S3:** `<5 GB` in S3 Standard costs **`~$0.03–$0.12/mo`** (`$0.023/GB-mo`), with free 30-day Lifecycle expiration (skip Glacier/IA for tiny dumps). On EC2, an IAM Instance Profile grants write-only `s3:PutObject` to `pg-dumps/*` with zero static credentials on disk; Lightsail requires static IAM keys or a `$1/mo` Lightsail Object Storage bucket.
- **Outbound Egress behind Cloudflare:** AWS is not in Cloudflare's Bandwidth Alliance, so AWS egress applies — but EC2 includes **100 GB/mo free permanently**, easily covering early/alpha JSON RPC + WebSocket traffic since WebGL2 static assets live on Cloudflare.

---

## 5. Downstream Decision Implications for Grilling Ticket `#60`

1. Lock **EC2 Graviton (`t4g.small` IPv6-only `$14.88/mo` → resize to `t4g.medium` `~$20.29/mo` w/ 1-yr Compute SP)** vs. **Lightsail Dual-stack (`$12/mo` 2 GB / `$24/mo` 4 GB)**.
2. Respect the coupled **IPv6 + ECR** constraint (never pair IPv6-only EC2/Lightsail with `ghcr.io`).
3. Lock **2 GB OOM guardrails** (`mem_limit`, `GOMEMLIMIT`, Postgres tuning, 1–2 GB swapfile, `#49` `wazero` page cap) vs. starting straight at 4 GB.
4. Require fixing `server/go.mod` (`go 1.24` vs Nakama `3.26.0` Go `1.23.5`) + an `ubuntu-24.04-arm` `plugin.Open` CI smoke check if choosing Graviton.
5. Lock **IaC format** (OpenTofu/Terraform vs. CloudFormation vs. lightweight scripts) and **nightly `pg_dump` to S3** retention + restore drill policy.

---

## 6. Primary Sources Cited

- AWS Official Pricing & Docs — Lightsail, EC2 On-Demand / T4g / Compute Savings Plans, EBS `gp3`, VPC Public IPv4 (`$0.005/hr`) & EIGW, Free Tier 100 GB Egress, Fargate, RDS PostgreSQL, ECR Pricing & Dual-Stack IPv6, SSM Pricing & IPv6, S3 Pricing & Dual-Stack: https://aws.amazon.com/lightsail/pricing/ , https://aws.amazon.com/ec2/pricing/on-demand/ , https://aws.amazon.com/savingsplans/compute-pricing/ , https://aws.amazon.com/ebs/pricing/ , https://aws.amazon.com/vpc/pricing/ , https://aws.amazon.com/free/ , https://aws.amazon.com/fargate/pricing/ , https://aws.amazon.com/rds/postgresql/pricing/ , https://aws.amazon.com/ecr/pricing/ , https://docs.aws.amazon.com/AmazonECR/latest/userguide/ecr-requests.html , https://aws.amazon.com/systems-manager/pricing/ , https://docs.aws.amazon.com/systems-manager/latest/userguide/systems-manager-setting-up-ipv6.html , https://aws.amazon.com/s3/pricing/ , https://docs.aws.amazon.com/AmazonS3/latest/userguide/dual-stack-endpoints.html
- Heroic Labs Nakama Release Notes (`v3.26.0` Go 1.23.5), Docker Hub (`heroiclabs/nakama`, `heroiclabs/nakama-pluginbuilder`), `wazero` Compiler Architecture Support, Cloudflare Tunnel (`--edge-ip-version 6`) & Bandwidth Alliance, PostgreSQL Resource Config: https://heroiclabs.com/docs/nakama/getting-started/release-notes/ , https://github.com/heroiclabs/nakama , https://wazero.io/docs/how_do_compiler_functions_work/ , https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/configure-tunnels/tunnel-run-parameters/ , https://www.cloudflare.com/bandwidth-alliance/ , https://www.postgresql.org/docs/current/runtime-config-resource.html
- GitHub Packages (GHCR) Billing, GitHub-Hosted ARM64 Runners (`ubuntu-24.04-arm`), GitHub Actions OIDC in AWS: https://docs.github.com/en/billing/managing-billing-for-products/managing-billing-for-github-packages/about-billing-for-github-packages , https://docs.github.com/en/actions/using-github-hosted-runners/using-github-hosted-runners/about-github-hosted-runners , https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-amazon-web-services
