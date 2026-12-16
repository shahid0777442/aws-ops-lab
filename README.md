# Cloud Monitoring, Automation and Security Operations

An AWS operations lab covering **cloud monitoring**, **automation** (health-check scripting, CloudWatch agent, systemd timer) and **security operations** (IAM and security group review, incident response, runbook). The environment is a small web application (nginx on EC2 behind an Application Load Balancer).

| | |
|---|---|
| Region | ap-southeast-2 (Sydney) |
| Instance | `i-0fdfbda01a4986e8b` (t3.micro, Amazon Linux 2023) |
| Author | <Your name> |
| Instructor | <Instructor name> |

**Contents:** [1 Architecture](#1-architecture-and-application) | [2 Inventory](#2-resource-inventory) | [3 Metrics and dashboard](#3-cloudwatch-metrics-and-dashboard) | [4 CPU alarm](#4-cpu-alarm-and-notification) | [5 Logs](#5-log-collection-and-retention) | [6 Session Manager](#6-systems-manager-session-manager) | [7 Script](#7-automation-healthchecksh) | [8 Incident](#8-incident-simulation-inc-001) | [9 Security](#9-security-review) | [10 Runbook](#10-operations-runbook) | [11 Cleanup](#11-resource-cleanup) | [12 Issues](#12-issues-encountered-and-lessons-learned) | [13 Status](#13-deliverables-status)

---

## 1. Architecture and application

```
Internet -> ALB-01 (alb-sg: 80 from 0.0.0.0/0) -> tg-01 (HTTP:80, /health.html)
         -> EC2 nginx (web-sg: 80 only from alb-sg)
EC2 -> CloudWatch Logs + Metrics (agent) -> Alarm -> SNS email
Operator -> Systems Manager Session Manager (no inbound ports, no SSH)
```

The application ("Kharcha Tracker") is reachable through the ALB DNS name over HTTP, confirming internet -> ALB -> target group -> nginx.

![Application via ALB](screenshots/25-application-via-alb.png)

## 2. Resource inventory

| Resource | Identifier | Purpose | Main cost driver |
|---|---|---|---|
| EC2 | i-0fdfbda01a4986e8b (t3.micro, 2a) | nginx web server | Instance-hours, public IPv4 |
| EBS | vol-095e5c86d029ccd3e (15 GiB gp3, unencrypted) | Root disk | GB-month |
| ALB | ALB-01 (internet-facing, 2 AZs) | HTTP entry point | Hourly + LCU + public IPv4 (largest) |
| Target group | tg-01 (HTTP:80, /health.html) | Health checks | None |
| VPC | my-vpc 10.0.0.0/16, my-subnet-01/02, my-route-table-01, Internet gateway-01 | Network | Data transfer |
| Security groups | alb-sg (sg-096d25a5fc97227ff), web-sg (sg-091c3eee739799c9e) | Firewall | None |
| IAM role | ops-lab-ec2-role | SSM + CloudWatch agent | None |
| SNS | ops-lab-alerts (email) | Notifications | Negligible |
| CloudWatch | alarm ops-lab-high-cpu, dashboard lab-dashboard, log groups /lab/app/*, OpsLab metrics | Monitoring | Alarm, dashboard, log ingestion/storage, custom metrics |

![EC2 instance](screenshots/04-ec2-instance.png)
![ALB](screenshots/05-alb.png)
![Target group](screenshots/03-target-group-health-checks.png)
![VPC](screenshots/11-vpc.png)
![Subnets](screenshots/12-subnets.png)
![Route table](screenshots/13-route-table.png)
![Internet gateway](screenshots/14-internet-gateway.png)

## 3. CloudWatch metrics and dashboard

Default EC2 metrics (CPUUtilization, NetworkIn/Out, StatusCheckFailed, _Instance, _System) were added to `lab-dashboard`. Memory and disk are not default EC2 metrics; they come from the CloudWatch agent (namespace `OpsLab`). CPU rose to about 100% between roughly 23:30 and 23:48 UTC on 2026-12-15 (controlled test); status checks stayed at 0.

![Dashboard](screenshots/16-dashboard.png)

## 4. CPU alarm and notification

| Setting | Value |
|---|---|
| Alarm | `ops-lab-high-cpu` |
| Metric | AWS/EC2 CPUUtilization (i-0fdfbda01a4986e8b) |
| Statistic / period | Average / 5 minutes |
| Condition | >= 70% for 3 of 3 datapoints (15 minutes sustained) |
| Missing data | Not breaching |
| Action | SNS `ops-lab-alerts` (ALARM and OK), email subscription confirmed |

A 15-minute window ignores short spikes (installs, deployments) and alerts only on sustained load, which also drains t3 CPU credits.

```bash
aws cloudwatch put-metric-alarm --region ap-southeast-2 \
  --alarm-name ops-lab-high-cpu --namespace AWS/EC2 --metric-name CPUUtilization \
  --dimensions Name=InstanceId,Value=i-0fdfbda01a4986e8b \
  --statistic Average --period 300 --evaluation-periods 3 --datapoints-to-alarm 3 \
  --threshold 70 --comparison-operator GreaterThanOrEqualToThreshold \
  --treat-missing-data notBreaching --alarm-actions $TOPIC_ARN --ok-actions $TOPIC_ARN
```

![SNS topic](screenshots/01-sns-topic.png)
![SNS subscription](screenshots/02-sns-subscription-confirmed.png)
![Alarm configuration](screenshots/10-alarm-configuration.png)

### Controlled test
1. `aws cloudwatch set-alarm-state --region ap-southeast-2 ...` moved OK -> ALARM at **23:34:04 UTC** (reason "Controlled test").
2. A timed busy loop (max 15 min) produced datapoints 99.99 / 99.92 / 100.0 at 23:31 / 23:36 / 23:41, moving the alarm to ALARM at **23:46:05 UTC**.
3. After the load ended the alarm returned to OK (last state update 23:51:05 UTC).

![Alarm graph](screenshots/09-alarm-graph-states.png)
![CloudWatch overview](screenshots/15-cloudwatch-alarm-overview.png)
![Email: manual test](screenshots/17-alarm-email-manual-test.png)
![Email: threshold crossed](screenshots/18-alarm-email-threshold-crossed.png)

## 5. Log collection and retention

The CloudWatch agent was installed manually and configured with [`config/cwagent-config.json`](config/cwagent-config.json): nginx access/error logs, `healthcheck.log`, and memory/disk metrics. Retention is 7 days (set in the agent config) to limit cost.

```bash
sudo dnf install -y amazon-cloudwatch-agent
sudo cp config/cwagent-config.json /opt/aws/amazon-cloudwatch-agent/etc/config.json
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config -m ec2 -s -c file:/opt/aws/amazon-cloudwatch-agent/etc/config.json
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a status   # "configured", "running"
```

Retention evidence:
```
$ aws logs describe-log-groups --log-group-name-prefix /lab/app \
    --query 'logGroups[].[logGroupName,retentionInDays]' --output table
|  /lab/app/healthcheck   |  7 |
|  /lab/app/nginx-access  |  7 |
|  /lab/app/nginx-error   |  7 |
```
> TODO: add console screenshot of the log groups (Retention: 1 week) as `screenshots/26-log-groups-retention.png`.

## 6. Systems Manager Session Manager

| Requirement | Detail |
|---|---|
| Instance role | `AmazonSSMManagedInstanceCore` |
| Agent | SSM Agent (pre-installed on AL2023) running |
| Network | Outbound 443 to ssm, ssmmessages, ec2messages (IGW/NAT or VPC endpoints); no inbound ports |
| Operator permissions | `ssm:StartSession`, `ssm:TerminateSession`, `ssm:DescribeSessions`, `ssm:DescribeInstanceInformation` (on the user/admin role, not the instance role) |

Calling StartSession from the instance role was denied, which is expected least-privilege behaviour.
> TODO: add screenshot of EC2 -> Connect -> Session Manager as `screenshots/27-session-manager.png`.

## 7. Automation: healthcheck.sh

[`scripts/healthcheck.sh`](scripts/healthcheck.sh) checks a systemd service, an HTTP URL and root disk usage. It logs to stdout and `/var/log/healthcheck.log` (shipped by the agent). Exit codes: `0` OK, `1` WARNING, `2` CRITICAL. Error handling: missing curl, invalid threshold, failed restart, unreadable disk value, HTTP timeout/non-200.

```bash
sudo cp scripts/healthcheck.sh /usr/local/bin/ && sudo chmod +x /usr/local/bin/healthcheck.sh
sudo touch /var/log/healthcheck.log
healthcheck.sh                        # defaults: nginx, http://localhost/health.html, disk 80%
healthcheck.sh -u http://localhost/nope
healthcheck.sh -d 5                   # force disk warning
healthcheck.sh -r                     # restart service if down
```

Scheduling (every 5 minutes, restart on failure) and automatic nginx restart:
```bash
sudo tee /etc/systemd/system/healthcheck.service >/dev/null <<'EOF'
[Unit]
Description=Lab health check
[Service]
Type=oneshot
ExecStart=/usr/local/bin/healthcheck.sh -r
EOF
sudo tee /etc/systemd/system/healthcheck.timer >/dev/null <<'EOF'
[Unit]
Description=Run health check every 5 minutes
[Timer]
OnBootSec=2min
OnUnitActiveSec=5min
[Install]
WantedBy=timers.target
EOF
sudo mkdir -p /etc/systemd/system/nginx.service.d
printf '[Service]\nRestart=on-failure\nRestartSec=5\n' | sudo tee /etc/systemd/system/nginx.service.d/restart.conf
sudo systemctl daemon-reload && sudo systemctl enable --now healthcheck.timer && sudo systemctl restart nginx
```

Test output (error handling):
```
$ healthcheck.sh -u http://localhost:8099/ -s cron -d 5
2026-12-16T00:28:14Z [ERROR] service cron is NOT active
2026-12-16T00:28:14Z [ERROR] HTTP check failed: got 000 from http://localhost:8099/
2026-12-16T00:28:14Z [WARN] disk usage 39% >= 5%
exit=2
```
> TODO: add output from the EC2 instance (healthy run exit=0; `-u .../nope` exit=2; nginx stopped, with and without `-r`).

<details><summary>Full script</summary>

```bash
#!/usr/bin/env bash
# healthcheck.sh - service, HTTP and disk health check
# Usage: ./healthcheck.sh [-u URL] [-s SERVICE] [-d DISK_PCT] [-r] [-h]
#   -u  health URL         (default http://localhost/health.html)
#   -s  systemd service    (default nginx)
#   -d  disk threshold %   (default 80)
#   -r  restart the service if it is down
# Exit codes: 0 = OK, 1 = WARNING, 2 = CRITICAL
set -uo pipefail

URL="http://localhost/health.html"; SERVICE="nginx"; DISK_MAX=80; RESTART=false
LOG="/var/log/healthcheck.log"

while getopts "u:s:d:rh" opt; do
  case $opt in
    u) URL=$OPTARG ;;
    s) SERVICE=$OPTARG ;;
    d) DISK_MAX=$OPTARG ;;
    r) RESTART=true ;;
    h|*) sed -n '2,10p' "$0"; exit 0 ;;
  esac
done

log() {
  local line; line="$(date -u +%FT%TZ) [$1] $2"
  echo "$line"
  echo "$line" >> "$LOG" 2>/dev/null || true
}
status=0
bump() { (( status < $1 )) && status=$1; }

command -v curl >/dev/null || { log ERROR "curl not installed"; exit 2; }
[[ "$DISK_MAX" =~ ^[0-9]+$ ]] || { log ERROR "invalid disk threshold: $DISK_MAX"; exit 2; }

# 1. Service check
if systemctl is-active --quiet "$SERVICE"; then
  log INFO "service $SERVICE is active"
else
  log ERROR "service $SERVICE is NOT active"
  bump 2
  if $RESTART; then
    log INFO "attempting restart of $SERVICE"
    if systemctl restart "$SERVICE" && sleep 2 && systemctl is-active --quiet "$SERVICE"; then
      log INFO "restart successful"; status=1
    else
      log ERROR "restart FAILED - check: journalctl -u $SERVICE -n 50"
    fi
  fi
fi

# 2. HTTP check
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$URL") || code="000"
if [[ "$code" == "200" ]]; then
  log INFO "HTTP $code from $URL"
else
  log ERROR "HTTP check failed: got $code from $URL"
  bump 2
fi

# 3. Disk check
used=$(df --output=pcent / | tail -1 | tr -dc '0-9')
if [[ -z "$used" ]]; then
  log ERROR "could not read disk usage"; bump 2
elif (( used >= DISK_MAX )); then
  log WARN "disk usage ${used}% >= ${DISK_MAX}%"; bump 1
else
  log INFO "disk usage ${used}% (limit ${DISK_MAX}%)"
fi

exit $status
```
</details>

## 8. Incident simulation (INC-001)

**Status: template. Complete after the approved fault test.** Full file: [docs/incident-report.md](docs/incident-report.md).

Plan: (1) get instructor approval and note the start time; (2) `sudo systemctl stop nginx`; (3) check target health (`aws elbv2 describe-target-health --region ap-southeast-2 --target-group-arn <TG_ARN>`) and ALB metrics; (4) rule out infrastructure with StatusCheckFailed, CPU and network; (5) confirm in `/lab/app/healthcheck` and `systemctl status nginx`; (6) restore with `sudo systemctl start nginx` or `healthcheck.sh -r`, then verify.

```
fields @timestamp, @message
| filter @message like /ERROR/
| sort @timestamp desc | limit 20
```

| Time (UTC) | Event |
|---|---|
| __:__ | nginx stopped (approved) |
| __:__ | Target unhealthy |
| __:__ | Alarm / notification |
| __:__ | Investigation: status checks OK, CPU normal, logs show service inactive |
| __:__ | Root cause confirmed |
| __:__ | nginx started |
| __:__ | Target healthy, alarm OK |

Expected root cause: nginx service stopped (controlled fault); instance, network and ALB healthy. Prevention: `Restart=on-failure`, `healthcheck.timer`, alarm on `UnHealthyHostCount` (create it with real `targetgroup/tg-01/dc1aabae7e524fe5` and `app/ALB-01/<id>` dimensions).

## 9. Security review

**IAM `ops-lab-ec2-role`:** managed `AmazonSSMManagedInstanceCore`, `CloudWatchAgentServerPolicy`; temporary inline policies `ops-lab-test-describetargethealth` and `ops-lab-test-setalarmstate` (to be removed). API calls from the instance for EC2, ELB, IAM, SSM and CloudWatch were initially denied, showing the role was not over-privileged.

![IAM role](screenshots/06-iam-role-policies.png)

**Security groups:** alb-sg allows HTTP 80 from 0.0.0.0/0 (expected for a public ALB); web-sg allows HTTP 80 only from alb-sg; no port 22; both allow all outbound.

![alb-sg](screenshots/07-sg-alb-details.png)
![web-sg](screenshots/08-sg-web-details.png)
![alb-sg inbound](screenshots/19-sg-alb-inbound.png)
![web-sg inbound](screenshots/20-sg-web-inbound.png)
![alb-sg outbound](screenshots/23-sg-alb-outbound.png)
![web-sg outbound](screenshots/21-sg-web-outbound.png)

| Finding | Risk | Action |
|---|---|---|
| Temporary inline IAM policies on instance role | Medium | Delete; keep the two managed policies |
| Root EBS volume not encrypted | Medium | Enable encryption by default; recreate from encrypted snapshot copy |
| ALB listener HTTP only | Medium | Add HTTPS listener with ACM certificate; redirect 80 -> 443 |
| All outbound traffic allowed | Low-Medium | web-sg egress 443 only; alb-sg egress to web-sg:80 |
| Instance has a public IPv4 | Low-Medium | Remove; use NAT/VPC endpoints |
| Single instance, no HA | Medium | Second instance/AZ or Auto Scaling |
| IMDSv2 not verified | Medium | `aws ec2 modify-instance-metadata-options --http-tokens required` |
| No WAF; logs may hold sensitive data | Low | WAF if public; avoid logging PII; 7-day retention |
| web-sg limited to alb-sg; no SSH | Good | Keep |

Remaining risks: HTTP-only until TLS is added, no high availability, broad `AmazonSSMManagedInstanceCore`, single notification channel.

## 10. Operations runbook

**Routine checks:** alarms in ALARM/INSUFFICIENT_DATA; tg-01 targets healthy; dashboard CPU/network/status checks and OpsLab memory/disk; `/lab/app/*` logs for ERROR; cost (ALB, public IPv4, logs).

**Incident response:** (1) acknowledge and note time; (2) scope the alarm/target/service; (3) separate infrastructure from application using StatusCheckFailed, CPU, network vs. target health and logs; (4) Session Manager -> `healthcheck.sh`, `systemctl status`, `journalctl`; (5) fix (restart service, free disk, stop load) and verify HTTP 200, target healthy, alarm OK; (6) write the incident report.

| Condition | Escalate to |
|---|---|
| Not recovered in 15 min | Team lead / instructor |
| StatusCheckFailed_System or AZ issue | Cloud admin / AWS Support |
| Suspected unauthorised access | Security team immediately |
| Cost anomaly | Account owner / instructor |

## 11. Resource cleanup

Delete the most expensive resource first.
```bash
R=ap-southeast-2
aws elbv2 delete-load-balancer --region $R --load-balancer-arn <ALB_ARN>
aws elbv2 delete-target-group  --region $R --target-group-arn <TG_ARN>
aws ec2 terminate-instances    --region $R --instance-ids i-0fdfbda01a4986e8b
aws cloudwatch delete-alarms   --region $R --alarm-names ops-lab-high-cpu ops-lab-unhealthy-targets
aws cloudwatch delete-dashboards --region $R --dashboard-names lab-dashboard
for g in nginx-access nginx-error healthcheck; do aws logs delete-log-group --region $R --log-group-name /lab/app/$g; done
aws sns delete-topic --region $R --topic-arn <SNS_TOPIC_ARN>
# then: security groups, IGW/route table/subnets/VPC (if lab-only), IAM role + instance profile
```

## 12. Issues encountered and lessons learned

| Issue | Resolution / lesson |
|---|---|
| nginx and CloudWatch agent not installed (user data did not complete) | Installed with dnf; check `/var/log/cloud-init-output.log` |
| CLI calls from the instance role returned AccessDenied | Expected least privilege; temporary inline policies added for tests must be removed |
| `set-alarm-state` first failed, worked with `--region ap-southeast-2` | Always pass the correct Region |
| `stress-ng` aborted (temp-path not writable) | Used a timed busy loop from a writable directory |
| Agent config path missing before install; retries on first log push | Install the agent first; retries cleared after log groups were created |
| Script file held only a placeholder; alarm command used `<TG>`/`<ALB>` placeholders | Replace placeholders before running; test scripts for non-zero exit codes |

## 13. Deliverables status

| Deliverable | Status |
|---|---|
| Dashboard / metric screenshots, alarm configuration | Done |
| Alarm tested OK -> ALARM -> OK, emails | Done (ALARM emails; OK email optional) |
| Log groups with 7-day retention | CLI evidence done; console screenshot to add |
| Script with usage and test output | Script done; instance test output to add |
| Incident report | Template ready; complete after fault test |
| Security review and runbook | Done |
| Cleanup | Pending |

Extra documents: [docs/AWS_Ops_Lab_Report.docx](docs/AWS_Ops_Lab_Report.docx) (formatted report), [docs/monitoring.md](docs/monitoring.md), [docs/incident-report.md](docs/incident-report.md), [docs/security-review.md](docs/security-review.md), [docs/runbook.md](docs/runbook.md), [inventory.md](inventory.md).
