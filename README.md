# Cloud Monitoring, Automation and Security Operations

An AWS operations lab covering cloud monitoring, automation (health-check scripting, CloudWatch agent, Run Command) and security operations (IAM and security group review, incident response, runbook). The environment is a small AWS-hosted web application (nginx on EC2 behind an Application Load Balancer) monitored with CloudWatch, SNS, the CloudWatch agent and Systems Manager Session Manager.

- **Region:** ap-southeast-2 (Sydney)
- **Instance:** `i-0fdfbda01a4986e8b` (t3.micro, Amazon Linux 2023)
- **Author:** <Your name> | **Instructor:** <Instructor name>

## Architecture

```
Internet -> ALB-01 (alb-sg: 80 from 0.0.0.0/0) -> tg-01 (HTTP:80, /health.html)
         -> EC2 nginx (web-sg: 80 only from alb-sg)
EC2 -> CloudWatch Logs / Metrics (agent) -> Alarm -> SNS email
Operator -> Systems Manager Session Manager (no inbound ports, no SSH)
```

![Application](screenshots/25-application-via-alb.png)

## Repository layout

| Path | Content |
|---|---|
| `inventory.md` | Resource inventory, purpose, Region, cost drivers |
| `scripts/healthcheck.sh` | Service + HTTP + disk health check (usage below) |
| `config/cwagent-config.json` | CloudWatch agent config (metrics, logs, 7-day retention) |
| `docs/monitoring.md` | Dashboard, CPU alarm, logs, Session Manager |
| `docs/incident-report.md` | INC-001 report (controlled fault) |
| `docs/security-review.md` | IAM and security group review, remaining risks |
| `docs/runbook.md` | Checks, incident response, escalation, cleanup |
| `docs/AWS_Ops_Lab_Report.docx` | Full formatted report |
| `screenshots/` | Evidence (numbered) |

## Quick start: health check script

```bash
sudo cp scripts/healthcheck.sh /usr/local/bin/ && sudo chmod +x /usr/local/bin/healthcheck.sh
sudo touch /var/log/healthcheck.log
healthcheck.sh               # defaults: nginx, http://localhost/health.html, disk limit 80%
healthcheck.sh -u http://localhost/nope
healthcheck.sh -d 5          # force disk warning
healthcheck.sh -r            # restart service if down
```
Exit codes: `0` OK, `1` WARNING, `2` CRITICAL.

### Test output
```
$ healthcheck.sh -u http://localhost:8099/ -s cron -d 5
2026-12-16T00:28:14Z [ERROR] service cron is NOT active
2026-12-16T00:28:14Z [ERROR] HTTP check failed: got 000 from http://localhost:8099/
2026-12-16T00:28:14Z [WARN] disk usage 39% >= 5%
exit=2
```
> TODO: add output from the EC2 instance (healthy run exit=0, `-u .../nope` exit=2, nginx stopped with and without `-r`).

## Deliverables status

| Deliverable | Status |
|---|---|
| Dashboard / metric screenshots, alarm configuration | Done |
| Alarm tested (OK -> ALARM -> OK), emails | Done (ALARM emails; OK email optional) |
| Log groups with 7-day retention | CLI evidence done; add console screenshot |
| Script with usage and test output | Script done; instance test output to add |
| Incident report (fault, evidence, fix) | Template ready; complete after fault test |
| Security review and runbook | Done |
| Cleanup of billable resources | Pending (see runbook) |
