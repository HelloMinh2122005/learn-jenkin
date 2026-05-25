variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
  default     = "ap-southeast-1" # Singapore — closest to Vietnam
}

variable "project" {
  description = "Project name used as prefix for all resources"
  type        = string
  default     = "learn-jenkins"
}

variable "environment" {
  description = "Deployment environment (dev / staging / prod)"
  type        = string
  default     = "dev"
}

# ── VPC ──────────────────────────────────────────────────────────────────────

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets (one per AZ)"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets (one per AZ)"
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]
}

variable "availability_zones" {
  description = "Availability zones to use"
  type        = list(string)
  default     = ["ap-southeast-1a", "ap-southeast-1b"]
}

# ── Jenkins Controller ────────────────────────────────────────────────────────

variable "jenkins_controller_ip" {
  description = <<-EOT
    Public IP (or CIDR) of your Jenkins Controller that Fargate agents
    need to connect back to via JNLP port 50000.
    Use your machine's public IP when running Jenkins locally via ngrok.
    Example: "203.0.113.42/32"
  EOT
  type    = string
  default = "0.0.0.0/0" # Restrict this in production!
}

variable "jenkins_jnlp_port" {
  description = "JNLP port that Fargate agents connect to on the Jenkins controller"
  type        = number
  default     = 50000
}

# ── Fargate Agent Task ────────────────────────────────────────────────────────

variable "agent_cpu" {
  description = "CPU units for each Fargate agent task (256 = 0.25 vCPU)"
  type        = number
  default     = 1024 # 1 vCPU
}

variable "agent_memory" {
  description = "Memory (MiB) for each Fargate agent task"
  type        = number
  default     = 2048 # 2 GB
}

variable "agent_image" {
  description = "Docker image for the Jenkins inbound agent"
  type        = string
  default     = "jenkins/inbound-agent:latest-jdk21"
}
