<!-- Project: Cloud Monitoring, Automation and Security Operations -->
# Security Review

## IAM: ops-lab-ec2-role
Managed: `AmazonSSMManagedInstanceCore`, `CloudWatchAgentServerPolicy`. Temporary inline policies (remove after testing): `ops-lab-test-describetargethealth`, `ops-lab-test-setalarmstate`. Initial EC2/ELB/IAM/SSM/CloudWatch API calls from the instance were denied, showing the role was not over-privileged.

![IAM role](../screenshots/06-iam-role-policies.png)

## Security groups
- **alb-sg:** inbound HTTP 80 from 0.0.0.0/0 (expected for a public ALB).
- **web-sg:** inbound HTTP 80 only from alb-sg. No port 22 anywhere.
- Outbound on both: all traffic 0.0.0.0/0.

![alb-sg](../screenshots/07-sg-alb-details.png)
![web-sg](../screenshots/08-sg-web-details.png)
![alb-sg inbound](../screenshots/19-sg-alb-inbound.png)
![web-sg inbound](../screenshots/20-sg-web-inbound.png)
![alb-sg outbound](../screenshots/23-sg-alb-outbound.png)
![web-sg outbound](../screenshots/21-sg-web-outbound.png)

## Findings
| Finding | Risk | Action |
|---|---|---|
| Temporary inline IAM policies on instance role | Medium | Delete; keep the two managed policies |
| Root EBS volume not encrypted | Medium | Enable encryption by default; recreate from encrypted snapshot copy |
| ALB listener HTTP only ("Not secure") | Medium | Add HTTPS listener with ACM certificate; redirect 80 -> 443 |
| All outbound traffic allowed | Low-Medium | web-sg egress to 443 only; alb-sg egress to web-sg:80 |
| Instance has a public IPv4 | Low-Medium | Remove, use NAT/VPC endpoints |
| Single instance, no HA | Medium | Second instance/AZ or Auto Scaling |
| IMDSv2 not verified | Medium | `aws ec2 modify-instance-metadata-options --http-tokens required` |
| No WAF; logs may hold sensitive data | Low | Add WAF if public; avoid logging PII; 7-day retention |
| web-sg limited to alb-sg; no SSH | Good | Keep |

## Remaining risks
HTTP-only traffic until TLS is added, no high availability, broad `AmazonSSMManagedInstanceCore`, single notification channel.
