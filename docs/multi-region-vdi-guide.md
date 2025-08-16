# Multi-Region Disaster Recovery & VDI Environment Implementation Guide

## Project Overview
Build a robust cloud-based Virtual Desktop Infrastructure (VDI) with multi-region disaster recovery capabilities on AWS, demonstrating enterprise-level infrastructure skills.

## Architecture Components
- **Primary Region:** US-East-1 (N. Virginia)
- **Secondary Region:** US-West-2 (Oregon)
- **VDI Solution:** Amazon WorkSpaces
- **Backup:** S3 + Glacier with AWS Backup
- **DNS Failover:** Route 53
- **Monitoring:** Zabbix + CloudWatch
- **Connectivity:** AWS Client VPN

---

## Phase 1: Network Foundation

### Step 1.1: Create VPCs in Both Regions

**Primary Region (us-east-1):**
```bash
# Create VPC
aws ec2 create-vpc --cidr-block 10.0.0.0/16 --region us-east-1 --tag-specifications 'ResourceType=vpc,Tags=[{Key=Name,Value=Primary-VDI-VPC}]'

# Create Public Subnet
aws ec2 create-subnet --vpc-id <PRIMARY_VPC_ID> --cidr-block 10.0.1.0/24 --availability-zone us-east-1a --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=Primary-Public-Subnet}]'

# Create Private Subnet
aws ec2 create-subnet --vpc-id <PRIMARY_VPC_ID> --cidr-block 10.0.2.0/24 --availability-zone us-east-1a --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=Primary-Private-Subnet}]'
```

**Secondary Region (us-west-2):**
```bash
# Create VPC
aws ec2 create-vpc --cidr-block 10.1.0.0/16 --region us-west-2 --tag-specifications 'ResourceType=vpc,Tags=[{Key=Name,Value=Secondary-VDI-VPC}]'

# Create Public Subnet
aws ec2 create-subnet --vpc-id <SECONDARY_VPC_ID> --cidr-block 10.1.1.0/24 --availability-zone us-west-2a --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=Secondary-Public-Subnet}]'

# Create Private Subnet
aws ec2 create-subnet --vpc-id <SECONDARY_VPC_ID> --cidr-block 10.1.2.0/24 --availability-zone us-west-2a --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=Secondary-Private-Subnet}]'
```

### Step 1.2: Configure Internet Gateways and Route Tables

```bash
# Create and attach Internet Gateway (repeat for both regions)
aws ec2 create-internet-gateway --region us-east-1
aws ec2 attach-internet-gateway --vpc-id <VPC_ID> --internet-gateway-id <IGW_ID> --region us-east-1

# Create NAT Gateway for private subnets
aws ec2 allocate-address --domain vpc --region us-east-1
aws ec2 create-nat-gateway --subnet-id <PUBLIC_SUBNET_ID> --allocation-id <EIP_ALLOCATION_ID> --region us-east-1
```

---

## Phase 2: Directory Services Setup

### Step 2.1: Create Simple AD Directory

```bash
# Create Simple AD for WorkSpaces authentication
aws ds create-directory --name corp.example.com --short-name CORP --password <STRONG_PASSWORD> --description "VDI Directory Service" --size Small --vpc-settings VpcId=<VPC_ID>,SubnetIds=<SUBNET_1>,<SUBNET_2> --region us-east-1
```

### Step 2.2: Register Directory with WorkSpaces

```bash
# Register directory for WorkSpaces
aws workspaces register-workspace-directory --directory-id <DIRECTORY_ID> --enable-work-docs --region us-east-1
```

---

## Phase 3: Deploy VDI Environment

### Step 3.1: Create WorkSpaces in Primary Region

```bash
# Create WorkSpace
aws workspaces create-workspaces --workspaces DirectoryId=<DIRECTORY_ID>,UserName=testuser,BundleId=wsb-bh8rsxt14 --region us-east-1
```

### Step 3.2: Deploy DR Server (EC2 Instance)

```bash
# Launch DR Server EC2 instance
aws ec2 run-instances --image-id ami-0c55b159cbfafe1d0 --count 1 --instance-type t3.medium --key-name MyKeyPair --security-group-ids <SG_ID> --subnet-id <PRIVATE_SUBNET_ID> --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=DR-Server}]' --region us-east-1
```

---

## Phase 4: Backup & Storage Configuration

### Step 4.1: Create S3 Buckets for Backup

```bash
# Primary backup bucket
aws s3 mb s3://vdi-primary-backup-<UNIQUE_ID> --region us-east-1

# Secondary backup bucket
aws s3 mb s3://vdi-secondary-backup-<UNIQUE_ID> --region us-west-2

# Enable versioning
aws s3api put-bucket-versioning --bucket vdi-primary-backup-<UNIQUE_ID> --versioning-configuration Status=Enabled
```

### Step 4.2: Configure S3 Lifecycle Policy for Glacier

```json
{
    "Rules": [
        {
            "ID": "VDIBackupLifecycle",
            "Status": "Enabled",
            "Transitions": [
                {
                    "Days": 30,
                    "StorageClass": "GLACIER"
                },
                {
                    "Days": 90,
                    "StorageClass": "DEEP_ARCHIVE"
                }
            ]
        }
    ]
}
```

### Step 4.3: Set Up AWS Backup

```bash
# Create backup vault
aws backup create-backup-vault --backup-vault-name VDIBackupVault --region us-east-1

# Create backup plan
aws backup create-backup-plan --backup-plan '{
    "BackupPlanName": "VDIBackupPlan",
    "Rules": [
        {
            "RuleName": "DailyBackup",
            "TargetBackupVaultName": "VDIBackupVault",
            "ScheduleExpression": "cron(0 2 ? * * *)",
            "Lifecycle": {
                "MoveToColdStorageAfterDays": 30,
                "DeleteAfterDays": 365
            }
        }
    ]
}'
```

---

## Phase 5: Route 53 DNS Failover

### Step 5.1: Create Health Checks

```bash
# Create health check for primary endpoint
aws route53 create-health-check --caller-reference $(date +%s) --health-check-config Type=HTTP,ResourcePath=/health,FullyQualifiedDomainName=primary-vdi.example.com,Port=80,RequestInterval=30,FailureThreshold=3 --region us-east-1

# Create health check for secondary endpoint
aws route53 create-health-check --caller-reference $(date +%s) --health-check-config Type=HTTP,ResourcePath=/health,FullyQualifiedDomainName=secondary-vdi.example.com,Port=80,RequestInterval=30,FailureThreshold=3 --region us-west-2
```

### Step 5.2: Configure DNS Records with Failover

```json
{
    "Changes": [
        {
            "Action": "CREATE",
            "ResourceRecordSet": {
                "Name": "vdi.example.com",
                "Type": "A",
                "SetIdentifier": "Primary",
                "Failover": "PRIMARY",
                "TTL": 60,
                "ResourceRecords": [
                    {
                        "Value": "<PRIMARY_IP>"
                    }
                ],
                "HealthCheckId": "<PRIMARY_HEALTH_CHECK_ID>"
            }
        },
        {
            "Action": "CREATE",
            "ResourceRecordSet": {
                "Name": "vdi.example.com",
                "Type": "A",
                "SetIdentifier": "Secondary",
                "Failover": "SECONDARY",
                "TTL": 60,
                "ResourceRecords": [
                    {
                        "Value": "<SECONDARY_IP>"
                    }
                ],
                "HealthCheckId": "<SECONDARY_HEALTH_CHECK_ID>"
            }
        }
    ]
}
```

---

## Phase 6: Client VPN Setup

### Step 6.1: Generate Certificates

```bash
# Clone certificate generation tool
git clone https://github.com/OpenVPN/easy-rsa.git
cd easy-rsa/easyrsa3

# Initialize PKI
./easyrsa init-pki

# Build CA
./easyrsa build-ca nopass

# Generate server certificate
./easyrsa build-server-full server nopass

# Generate client certificate
./easyrsa build-client-full client1.domain.tld nopass
```

### Step 6.2: Upload Certificates to ACM

```bash
# Upload server certificate
aws acm import-certificate --certificate fileb://server.crt --private-key fileb://server.key --certificate-chain fileb://ca.crt --region us-east-1

# Upload client certificate
aws acm import-certificate --certificate fileb://client1.domain.tld.crt --private-key fileb://client1.domain.tld.key --certificate-chain fileb://ca.crt --region us-east-1
```

### Step 6.3: Create Client VPN Endpoint

```bash
# Create Client VPN endpoint
aws ec2 create-client-vpn-endpoint --client-cidr-block 172.16.0.0/22 --server-certificate-arn <SERVER_CERT_ARN> --authentication-options Type=certificate-authentication,MutualAuthentication='{ClientCertificateArn=<CLIENT_CERT_ARN>}' --connection-log-options Enabled=false --region us-east-1
```

---

## Phase 7: Monitoring Setup

### Step 7.1: Deploy Zabbix Server

```bash
# Launch Zabbix server instance
aws ec2 run-instances --image-id ami-0c55b159cbfafe1d0 --count 1 --instance-type t3.medium --key-name MyKeyPair --security-group-ids <SG_ID> --subnet-id <PUBLIC_SUBNET_ID> --user-data file://zabbix-install.sh --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=Zabbix-Server}]' --region us-east-1
```

**Zabbix Installation Script (zabbix-install.sh):**
```bash
#!/bin/bash
# Update system
yum update -y

# Install Zabbix repository
rpm -Uvh https://repo.zabbix.com/zabbix/6.4/rhel/8/x86_64/zabbix-release-6.4-1.el8.noarch.rpm

# Install Zabbix server, frontend, agent
yum install zabbix-server-mysql zabbix-web-mysql zabbix-apache-conf zabbix-sql-scripts zabbix-selinux-policy zabbix-agent -y

# Install and configure MySQL
yum install mysql-server -y
systemctl start mysqld
systemctl enable mysqld

# Configure Zabbix database
mysql -e "CREATE DATABASE zabbix CHARACTER SET utf8mb4 COLLATE utf8mb4_bin;"
mysql -e "CREATE USER 'zabbix'@'localhost' IDENTIFIED BY 'StrongPassword123';"
mysql -e "GRANT ALL PRIVILEGES ON zabbix.* TO 'zabbix'@'localhost';"

# Import initial schema
zcat /usr/share/doc/zabbix-sql-scripts/mysql/server.sql.gz | mysql -u zabbix -p'StrongPassword123' zabbix

# Configure Zabbix server
sed -i 's/# DBPassword=/DBPassword=StrongPassword123/' /etc/zabbix/zabbix_server.conf

# Start and enable services
systemctl restart zabbix-server zabbix-agent httpd php-fpm
systemctl enable zabbix-server zabbix-agent httpd php-fpm
```

### Step 7.2: Configure CloudWatch Monitoring

```bash
# Create CloudWatch Dashboard
aws cloudwatch put-dashboard --dashboard-name VDI-Monitoring --dashboard-body file://dashboard.json --region us-east-1
```

---

## Phase 8: Testing & Validation

### Step 8.1: Test VPN Connectivity

1. Download Client VPN configuration file
2. Install OpenVPN client
3. Connect to VPN and test access to private resources

### Step 8.2: Test Failover

1. Simulate primary region failure
2. Verify Route 53 redirects traffic to secondary region
3. Confirm backup restoration works

### Step 8.3: Test Backup/Restore

```bash
# Test backup restoration
aws backup start-restore-job --recovery-point-arn <RECOVERY_POINT_ARN> --metadata '{"Encrypted":"true"}' --resource-type EC2 --region us-east-1
```

---

## Security Considerations

1. **Network Security:**
   - Configure Security Groups with least privilege
   - Use private subnets for sensitive resources
   - Enable VPC Flow Logs

2. **Data Encryption:**
   - Enable S3 encryption at rest
   - Use encrypted EBS volumes
   - Secure VPN tunnels with strong certificates

3. **Access Control:**
   - Implement IAM roles with minimal permissions
   - Use MFA for administrative access
   - Regular security audits

---

## Cost Optimization

1. **WorkSpaces:**
   - Use AutoStop bundles for cost savings
   - Monitor usage and adjust bundle sizes

2. **Storage:**
   - Implement lifecycle policies for S3
   - Use Glacier for long-term archival

3. **Monitoring:**
   - Set up billing alerts
   - Use AWS Cost Explorer for analysis

---

## Maintenance Tasks

1. **Daily:**
   - Monitor backup job status
   - Check health check results
   - Review security alerts

2. **Weekly:**
   - Test failover procedures
   - Update security patches
   - Review performance metrics

3. **Monthly:**
   - Conduct disaster recovery drills
   - Update documentation
   - Review and optimize costs

---

## Next Steps

1. Implement automated deployment using CloudFormation/Terraform
2. Add additional regions for global coverage
3. Integrate with existing identity management systems
4. Implement advanced monitoring and alerting
5. Consider compliance requirements (GDPR, HIPAA, etc.)

This implementation guide provides a solid foundation for building a production-ready multi-region VDI environment with disaster recovery capabilities on AWS