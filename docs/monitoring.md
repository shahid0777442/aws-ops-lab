<!-- Project: Cloud Monitoring, Automation and Security Operations -->
# Monitoring: Metrics, Alarm, Logs, Session Manager

## Dashboard (lab-dashboard)
CPUUtilization, NetworkIn/Out and StatusCheckFailed metrics (3 h view). CPU rose to about 100% from roughly 23:30 to 23:48 UTC on 2026-12-15 (controlled test). Status checks stayed at 0. Memory and disk are not default EC2 metrics; they come from the CloudWatch agent (namespace `OpsLab`).

![Dashboard](../screenshots/16-dashboard.png)

## CPU alarm: ops-lab-high-cpu
| Setting | Value |
|---|---|
| Metric | AWS/EC2 CPUUtilization (i-0fdfbda01a4986e8b) |
| Statistic / period | Average / 5 min |
| Condition | >= 70% for 3 of 3 datapoints (15 min sustained) |
| Missing data | Not breaching |
| Action | SNS `ops-lab-alerts` (ALARM and OK), email confirmed |

Reason: a 15-minute window ignores short spikes (installs, deployments) and flags sustained load, which also drains t3 CPU credits.

![SNS topic](../screenshots/01-sns-topic.png)
![Subscription](../screenshots/02-sns-subscription-confirmed.png)
![Alarm config](../screenshots/10-alarm-configuration.png)

### Controlled test
1. Manual `set-alarm-state` -> OK -> ALARM at 23:34:04 UTC (reason "Controlled test").
2. Timed busy loop (max 15 min) -> datapoints 99.99 / 99.92 / 100.0 at 23:31 / 23:36 / 23:41 -> ALARM at 23:46:05 UTC.
3. Load ended -> alarm OK (last update 23:51:05 UTC).

![Alarm graph](../screenshots/09-alarm-graph-states.png)
![Overview](../screenshots/15-cloudwatch-alarm-overview.png)
![Email: manual test](../screenshots/17-alarm-email-manual-test.png)
![Email: threshold crossed](../screenshots/18-alarm-email-threshold-crossed.png)

## Logs and retention
The CloudWatch agent was installed manually (`dnf install amazon-cloudwatch-agent`) and configured with `config/cwagent-config.json`.

```
$ aws logs describe-log-groups --log-group-name-prefix /lab/app \
    --query 'logGroups[].[logGroupName,retentionInDays]' --output table
|  /lab/app/healthcheck   |  7 |
|  /lab/app/nginx-access  |  7 |
|  /lab/app/nginx-error   |  7 |
```
> TODO: add console screenshot of the log groups (Retention: 1 week).

## Session Manager
| Requirement | Detail |
|---|---|
| Instance role | `AmazonSSMManagedInstanceCore` |
| Agent | SSM Agent (pre-installed on AL2023) running |
| Network | Outbound 443 to ssm, ssmmessages, ec2messages (IGW/NAT or VPC endpoints); no inbound ports |
| Operator permissions | `ssm:StartSession`, `ssm:TerminateSession`, `ssm:DescribeSessions`, `ssm:DescribeInstanceInformation` (on the user/admin role, not the instance role) |

Calling StartSession from the instance role was denied, which is expected least-privilege behaviour.
> TODO: add screenshot of EC2 -> Connect -> Session Manager.
