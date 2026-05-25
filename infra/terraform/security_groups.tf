locals {
  sg_name_prefix = "${var.project}-${var.environment}"
}

# ── Security Group: Fargate Jenkins Agent ─────────────────────────────────────
# Rules:
#   Egress  ALL  → internet       (pull images, clone repos, connect to Jenkins controller)
#   Ingress NONE                  (agents initiate all connections outbound)

resource "aws_security_group" "fargate_agent" {
  name        = "${local.sg_name_prefix}-fargate-agent"
  description = "Security group for Jenkins Fargate agent tasks"
  vpc_id      = aws_vpc.main.id

  # Allow all outbound traffic — needed to:
  # - Pull Docker images from GHCR / Docker Hub
  # - Clone Git repositories
  # - Connect back to Jenkins controller (JNLP port 50000)
  # - Download Maven/NPM dependencies
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = { Name = "${local.sg_name_prefix}-fargate-agent-sg" }
}

# ── Security Group: Jenkins Controller ───────────────────────────────────────
# Only needed when the Jenkins controller runs on AWS (e.g., EC2 or Fargate).
# For the local/ngrok setup, this acts as documentation for required inbound rules.
#
# Rules:
#   Ingress 8080  → from internet or specific IP  (Jenkins Web UI)
#   Ingress 50000 → from Fargate agent SG         (JNLP agent connection)

resource "aws_security_group" "jenkins_controller" {
  name        = "${local.sg_name_prefix}-jenkins-controller"
  description = "Security group for Jenkins Controller"
  vpc_id      = aws_vpc.main.id

  # Jenkins Web UI
  ingress {
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # Restrict to your IP in production
    description = "Jenkins Web UI"
  }

  # JNLP port — Fargate agents connect TO the controller on this port
  ingress {
    from_port       = var.jenkins_jnlp_port
    to_port         = var.jenkins_jnlp_port
    protocol        = "tcp"
    security_groups = [aws_security_group.fargate_agent.id]
    description     = "JNLP inbound from Fargate agents"
  }

  # Also allow JNLP from the controller IP variable (for non-AWS/ngrok scenarios)
  ingress {
    from_port   = var.jenkins_jnlp_port
    to_port     = var.jenkins_jnlp_port
    protocol    = "tcp"
    cidr_blocks = [var.jenkins_controller_ip]
    description = "JNLP inbound from Jenkins controller IP"
  }

  # Allow all outbound (controller needs to talk to AWS APIs, GitHub, etc.)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = { Name = "${local.sg_name_prefix}-jenkins-controller-sg" }
}
