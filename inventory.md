# Resource Inventory (ap-southeast-2)

| Resource | Identifier | Purpose | Owner | Cost driver |
|---|---|---|---|---|
| EC2 | i-0fdfbda01a4986e8b (t3.micro, 2a) | nginx web server | <Your name> | Instance-hours, public IPv4 |
| EBS | vol-095e5c86d029ccd3e (15 GiB gp3, unencrypted) | Root disk | <Your name> | GB-month |
| ALB | ALB-01 (internet-facing, 2 AZs) | HTTP entry point | <Your name> | Hourly + LCU + public IPv4 (largest) |
| Target group | tg-01 (HTTP:80, /health.html) | Health checks | <Your name> | None |
| VPC | my-vpc 10.0.0.0/16, my-subnet-01/02, my-route-table-01, Internet gateway-01 | Network | <Your name> | Data transfer |
| Security groups | alb-sg (sg-096d25a5fc97227ff), web-sg (sg-091c3eee739799c9e) | Firewall | <Your name> | None |
| IAM role | ops-lab-ec2-role | SSM + CloudWatch agent | <Your name> | None |
| SNS | ops-lab-alerts (email) | Notifications | <Your name> | Negligible |
| CloudWatch | alarm ops-lab-high-cpu, dashboard lab-dashboard, log groups /lab/app/*, OpsLab metrics | Monitoring | <Your name> | Alarm, dashboard, log ingestion/storage, custom metrics |

![Instance](screenshots/04-ec2-instance.png)
![ALB](screenshots/05-alb.png)
![Target group](screenshots/03-target-group-health-checks.png)
![VPC](screenshots/11-vpc.png)
![Subnets](screenshots/12-subnets.png)
![Route table](screenshots/13-route-table.png)
![Internet gateway](screenshots/14-internet-gateway.png)
