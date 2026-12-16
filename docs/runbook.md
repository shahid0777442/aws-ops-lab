<!-- Project: Cloud Monitoring, Automation and Security Operations -->
# Operations Runbook

## Routine checks
- CloudWatch Alarms: anything in ALARM / INSUFFICIENT_DATA?
- Target group `tg-01`: all targets healthy?
- Dashboard: CPU, network, status checks; OpsLab memory and disk.
- Logs `/lab/app/nginx-error`, `/lab/app/healthcheck`: search for ERROR.
- Cost: ALB, public IPv4, log ingestion.

## Incident response
1. Acknowledge the alert and note the time.
2. Scope: which alarm/target/service?
3. Separate infrastructure from application: StatusCheckFailed, CPU, network vs. target health and logs.
4. Connect with Session Manager; run `healthcheck.sh`, `systemctl status`, `journalctl`.
5. Fix: `healthcheck.sh -r` / restart service, free disk, stop load; verify HTTP 200, target healthy, alarm OK.
6. Write the incident report.

```bash
sudo systemctl status nginx; sudo journalctl -u nginx -n 50
sudo systemctl start nginx
sudo /usr/local/bin/healthcheck.sh -r
df -h /; sudo du -xh /var/log | sort -h | tail
aws elbv2 describe-target-health --region ap-southeast-2 --target-group-arn <TG_ARN>
```

## Escalation
| Condition | Escalate to |
|---|---|
| Not recovered in 15 min | Team lead / instructor |
| StatusCheckFailed_System or AZ issue | Cloud admin / AWS Support |
| Suspected unauthorised access | Security team immediately |
| Cost anomaly | Account owner / instructor |

## Cleanup (most expensive first)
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
Release any Elastic IPs and check Billing/Cost Explorer after 24 hours.
