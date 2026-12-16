<!-- Project: Cloud Monitoring, Automation and Security Operations -->
# Incident Report: INC-001

- **Severity:** Sev-3 (lab, controlled fault)  |  **Status:** TEMPLATE, complete after the approved fault test
- **Author:** <Your name>  |  **Approved by:** <Instructor>

## Test plan
1. Get instructor approval; note start time (`date -u`).
2. `sudo systemctl stop nginx`.
3. Observe target health: `aws elbv2 describe-target-health --region ap-southeast-2 --target-group-arn <TG_ARN>`, ALB HealthyHostCount/5xx.
4. Rule out infrastructure: StatusCheckFailed = 0, CPU and network normal.
5. Confirm in logs: `/lab/app/healthcheck` ("service nginx is NOT active", "HTTP check failed: got 000"); `systemctl status nginx` -> inactive (dead).
6. Restore: `sudo systemctl start nginx` or `healthcheck.sh -r`; verify exit 0 and target healthy.

Logs Insights query:
```
fields @timestamp, @message
| filter @message like /ERROR/
| sort @timestamp desc | limit 20
```

## Timeline (UTC), fill in
| Time | Event |
|---|---|
| __:__ | nginx stopped (approved) |
| __:__ | Target unhealthy |
| __:__ | Alarm / notification |
| __:__ | Investigation: status checks OK, CPU normal, logs show service inactive |
| __:__ | Root cause confirmed |
| __:__ | nginx started |
| __:__ | Target healthy, alarm OK |

## Symptoms / Evidence / Root cause / Fix
- **Symptoms:** health checks fail, 502/503 or timeouts from ALB.
- **Evidence:** (add screenshots: target unhealthy, logs, systemctl output)
- **Root cause:** nginx service stopped (controlled fault); instance, network and ALB healthy.
- **Corrective action:** nginx started; HTTP 200 on `/health.html`; target healthy.
- **Prevention:** `Restart=on-failure` drop-in, 5-minute `healthcheck.timer`, alarm on `UnHealthyHostCount`.

> Note: create the `ops-lab-unhealthy-targets` alarm with real dimensions (`targetgroup/tg-01/dc1aabae7e524fe5`, `app/ALB-01/<id>`) and `TOPIC_ARN` set before the test.
