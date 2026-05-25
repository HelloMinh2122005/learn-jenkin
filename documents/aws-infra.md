# AWS Infrastructure — learn-jenkins

> Infrastructure provisioned by Terraform in `jenkin/infra/terraform/`.  
> Region: **ap-southeast-1** (Singapore) | Account: `437773037594`

---

## Architecture Diagram

```
                        ┌─────────────────────────────────────────┐
                        │           AWS Account 437773037594       │
                        │           Region: ap-southeast-1         │
                        │                                          │
                        │  ┌───────────────────────────────────┐  │
                        │  │   VPC: vpc-02d5b6f25fe83a2a8      │  │
                        │  │   CIDR: 10.0.0.0/16               │  │
                        │  │                                   │  │
                        │  │  ┌─────────────┐ ┌─────────────┐ │  │
                        │  │  │Public Subnet│ │Public Subnet│ │  │
                        │  │  │ AZ: 1a      │ │ AZ: 1b      │ │  │
                        │  │  │10.0.1.0/24  │ │10.0.2.0/24  │ │  │
                        │  │  │             │ │             │ │  │
                        │  │  │ ┌─────────┐ │ │ ┌─────────┐ │ │  │
                        │  │  │ │ Fargate │ │ │ │ Fargate │ │ │  │
                        │  │  │ │  Agent  │ │ │ │  Agent  │ │ │  │
                        │  │  │ │  Task   │ │ │ │  Task   │ │ │  │
                        │  │  │ └────┬────┘ │ │ └────┬────┘ │ │  │
                        │  │  └──────│──────┘ └──────│──────┘ │  │
                        │  │         └────────────────┘        │  │
                        │  │              │ JNLP :50000         │  │
                        │  └─────────────┼───────────────────┘  │
                        └───────────────┼─────────────────────── ┘
                                        │ outbound via Internet Gateway
                                        ▼
                              ngrok tunnel endpoint
                                        │
                                        ▼
                        Your machine → jenkins-local:50000
```

---

## Resources Inventory

### VPC & Networking

| Resource | ID / Value | Purpose |
|---|---|---|
| **VPC** | `vpc-02d5b6f25fe83a2a8` | Isolated network for all CI resources |
| **Public Subnet 1a** | `subnet-081bba9d43c611f77` | Fargate agent tasks (AZ: ap-southeast-1a) |
| **Public Subnet 1b** | `subnet-019a7760349652cdd` | Fargate agent tasks (AZ: ap-southeast-1b) |
| **Internet Gateway** | auto-created | Routes outbound traffic from Fargate agents |
| **Route Table** | public | `0.0.0.0/0 → IGW` for public subnets |

> **Why public subnets?** Fargate agents need internet access to pull Docker images, clone GitHub repositories, and download Maven dependencies. Using public subnets with `assignPublicIp: ENABLED` avoids the ~$32/month cost of a NAT Gateway.

---

### Security Groups

#### `fargate-agent` — `sg-0399388e1bb1f4773`

Applied to every Fargate agent task.

| Direction | Port | Source | Purpose |
|---|---|---|---|
| **Egress** | ALL | `0.0.0.0/0` | Pull images, clone repos, connect to Jenkins (ngrok) |
| Ingress | — | — | No inbound rules (agents initiate all connections) |

#### `jenkins-controller` — `sg-08ec7dd09f10f1ddb`

Reference SG for when Jenkins moves to EC2. Not currently attached to any running resource.

| Direction | Port | Source | Purpose |
|---|---|---|---|
| Ingress | `8080` | `0.0.0.0/0` | Jenkins Web UI |
| Ingress | `50000` | `sg-0399388e1bb1f4773` | JNLP from Fargate agents |
| Egress | ALL | `0.0.0.0/0` | Outbound traffic |

---

### ECS Cluster

| Attribute | Value |
|---|---|
| **Cluster name** | `learn-jenkins-dev-jenkins-ci` |
| **ARN** | `arn:aws:ecs:ap-southeast-1:437773037594:cluster/learn-jenkins-dev-jenkins-ci` |
| **Launch types** | FARGATE + FARGATE_SPOT |
| **Container Insights** | Disabled (reduces cost) |

#### Capacity Provider Strategy

| Provider | Weight | Meaning |
|---|---|---|
| `FARGATE_SPOT` | 2 | Preferred — up to 70% cheaper (interruptible) |
| `FARGATE` | 1 | Fallback if Spot capacity unavailable |

> Spot instances can be reclaimed by AWS with 2 minutes' notice. Acceptable for CI builds (the build simply retries).

---

### ECS Task Definition — Jenkins Agent

| Attribute | Value |
|---|---|
| **Family** | `learn-jenkins-dev-jenkins-agent` |
| **ARN** | `arn:aws:ecs:ap-southeast-1:437773037594:task-definition/learn-jenkins-dev-jenkins-agent:1` |
| **CPU** | `1024` (1 vCPU) |
| **Memory** | `2048 MiB` (2 GB) |
| **Network mode** | `awsvpc` (each task gets its own ENI and IP) |
| **Container image** | `jenkins/inbound-agent:latest-jdk21` |
| **JNLP port** | `50000` |

The task definition is a **template**. Jenkins injects these environment variables at runtime when it starts each agent:

| Variable | Injected value |
|---|---|
| `JENKINS_URL` | `https://<ngrok-id>.ngrok-free.app` |
| `JENKINS_SECRET` | One-time secret generated per agent registration |
| `JENKINS_AGENT_NAME` | Unique agent name for this build |

---

### IAM Roles & Policies

#### `jenkins-controller` Role — `arn:aws:iam::437773037594:role/learn-jenkins-dev-jenkins-controller`

For use when Jenkins runs on EC2 (not currently active — Jenkins runs locally).

Attached policy allows:
- `ecs:RegisterTaskDefinition` / `ecs:DeregisterTaskDefinition`
- `ecs:RunTask` / `ecs:StopTask` / `ecs:DescribeTasks`
- `iam:PassRole` → only to `ecs-tasks.amazonaws.com`
- `ec2:Describe*` for VPC/subnet discovery

#### `fargate-agent-execution` Role — `arn:aws:iam::437773037594:role/learn-jenkins-dev-fargate-agent-execution`

Used by **ECS itself** (not the container) to:
- Pull the agent container image from Docker Hub / GHCR
- Write container logs

Attached managed policy: `AmazonECSTaskExecutionRolePolicy`

#### `fargate-agent-task` Role — `arn:aws:iam::437773037594:role/learn-jenkins-dev-fargate-agent-task`

The role **assumed by code running inside the agent container**. Currently has no permissions — add policies here if agents need AWS access (e.g., S3, ECR).

---

### IAM User — Local Controller

| Attribute | Value |
|---|---|
| **Username** | `learn-jenkins-dev-jenkins-local` |
| **Access Key ID** | `AKIAWL3KOOANAYE254NO` |
| **Secret Key** | Run: `terraform output -raw jenkins_local_secret_access_key` |
| **Purpose** | Allows the locally-running Jenkins to call ECS APIs to spawn Fargate agents |

> Store the secret key in Jenkins Credentials (kind: AWS Credentials), not in any file.

---

## Cost Estimate (ap-southeast-1)

| Resource | Cost |
|---|---|
| VPC, Subnets, Route Tables, IGW | Free |
| ECS Cluster | Free |
| ECS Task Definition | Free |
| IAM Roles / User | Free |
| **Fargate vCPU** | ~$0.04048 / vCPU-hour (Spot: ~$0.012/hr) |
| **Fargate Memory** | ~$0.004445 / GB-hour (Spot: ~$0.0013/hr) |

For a 5-minute build using 1 vCPU + 2 GB on FARGATE_SPOT:
```
CPU:    0.012 × (5/60) = $0.001
Memory: 0.0026 × (5/60) = $0.0002
Total per build: ≈ $0.0012 (~0.1 cent)
```

---

## Teardown

To destroy all AWS resources:

```bash
cd jenkin/infra/terraform
terraform destroy
```

> This deletes the VPC, subnets, security groups, ECS cluster, IAM roles, and IAM user. The ECS task definition will be deregistered.

---

## ECS Plugin Config Summary (copy-paste into Jenkins)

From `terraform output jenkins_ecs_plugin_config_summary`:

```
cluster_name      = learn-jenkins-dev-jenkins-ci
region            = ap-southeast-1
subnets           = subnet-081bba9d43c611f77,subnet-019a7760349652cdd
security_groups   = sg-0399388e1bb1f4773
task_execution_role = arn:aws:iam::437773037594:role/learn-jenkins-dev-fargate-agent-execution
launch_type       = FARGATE
assign_public_ip  = ENABLED
```

---

*Last updated: 2026-05-24 | Terraform state: `jenkin/infra/terraform/terraform.tfstate`*
