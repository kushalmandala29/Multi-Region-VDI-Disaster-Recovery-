# Multi-Region VDI with Disaster Recovery on AWS

This repository contains everything you need to deploy a production-ready **Virtual Desktop Infrastructure (VDI)** in AWS with **multi-region disaster-recovery**.  
All resources are defined as code with CloudFormation, supported by helper scripts and detailed documentation.

---

## Architecture at a Glance

| Component | Primary (us-east-1) | Secondary (us-west-2) |
|-----------|--------------------|-----------------------|
| Network   | VPC 10.0.0.0/16    | VPC 10.1.0.0/16       |
| Compute   | Amazon WorkSpaces, DR EC2, Zabbix | Amazon WorkSpaces (cold stand-by), DR EC2 |
| Directory | AWS Simple AD      | AWS Simple AD         |
| Backup    | AWS Backup ➜ S3 (Standard → Glacier → Deep Archive) | Cross-region copy |
| Fail-over | Amazon Route 53 health checks + fail-over A-records |
| Access    | AWS Client VPN (certificate-based) |

---

## Repository Structure
multi-region-vdi-dr/
├── CloudFormation/ # Infrastructure-as-Code templates
│ ├── primary-region-stack.yaml
│ └── secondary-region-stack.yaml
├── scripts/ # Helper automation
│ ├── zabbix-install.sh
│ └── vpn-cert-generation.sh
├── configs/ # JSON configs for dashboards & DNS
│ ├── cloudwatch-dashboard.json
│ └── route53-failover.json
├── docs/
│ └── multi-region-vdi-guide.md
├── LICENSE # MIT
└── README.md 


---

## Quick Start

1. **Clone and enter the repo**
git clone https://github.com/kushalmandala29/Multi-Region-VDI-Disaster-Recovery-.git

cd multi-region-vdi-dr


2. **Deploy the primary stack**

aws cloudformation create-stack
--stack-name vdi-primary
--template-body file://CloudFormation/primary-region-stack.yaml
--capabilities CAPABILITY_NAMED_IAM
--region us-east-1



3. **Deploy the secondary stack**

aws cloudformation create-stack
--stack-name vdi-secondary
--template-body file://CloudFormation/secondary-region-stack.yaml
--capabilities CAPABILITY_NAMED_IAM
--region us-west-2



4. **Create WorkSpaces**

Follow the commands in `docs/multi-region-vdi-guide.md` (Phase 3).

5. **Configure Route 53 fail-over & dashboards**
aws route53 change-resource-record-sets
--hosted-zone-id <ZONE_ID>
--change-batch file://configs/route53-failover.json
aws cloudwatch put-dashboard
--dashboard-name VDI-Monitoring
--dashboard-body file://configs/cloudwatch-dashboard.json
--region us-east-1


6. **Validate**

Disaster-recovery, VPN connectivity, backups—see Phase 8 in the guide.

---

## Scripts

* `scripts/zabbix-install.sh` — fully unattended Zabbix + MariaDB install for Amazon Linux 2.  
* `scripts/vpn-cert-generation.sh` — one-liner wrapper around Easy-RSA for demo certificates.

---

## Clean-up


aws cloudformation delete-stack --stack-name vdi-primary --region us-east-1
aws cloudformation delete-stack --stack-name vdi-secondary --region us-west-2


## Documentation

For a **step-by-step walkthrough** (≈ 1200 lines) read  
`docs/multi-region-vdi-guide.md`.

---

## License

[MIT](LICENSE)

Copyright (c) 2025 kushal Mandala

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the “Software”), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions: