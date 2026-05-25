# ECS Cluster - empty, Fargate only

resource "aws_ecs_cluster" "jenkins" {
  name = "${var.project}-${var.environment}-jenkins-ci"

  setting {
    name  = "containerInsights"
    value = "disabled"
  }

  tags = { Name = "${var.project}-${var.environment}-jenkins-ci" }
}

# Capacity providers - prefer FARGATE_SPOT (~70% cheaper) with FARGATE as fallback

resource "aws_ecs_cluster_capacity_providers" "jenkins" {
  cluster_name = aws_ecs_cluster.jenkins.name

  capacity_providers = ["FARGATE", "FARGATE_SPOT"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE_SPOT"
    weight            = 2
    base              = 0
  }

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
    base              = 0
  }
}

# ECS Task Definition: Jenkins Inbound Agent
# Template for each ephemeral agent task Jenkins spawns via the Amazon ECS plugin.
# Jenkins fills in JENKINS_URL and JENKINS_SECRET at runtime via environment overrides.

resource "aws_ecs_task_definition" "jenkins_agent" {
  family                   = "${var.project}-${var.environment}-jenkins-agent"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.agent_cpu
  memory                   = var.agent_memory
  execution_role_arn       = aws_iam_role.fargate_agent_execution.arn
  task_role_arn            = aws_iam_role.fargate_agent_task.arn

  container_definitions = jsonencode([
    {
      name      = "jenkins-agent"
      image     = var.agent_image
      essential = true

      # Jenkins ECS plugin injects these at runtime:
      #   JENKINS_URL        = https://<ngrok-id>.ngrok-free.app
      #   JENKINS_SECRET     = <one-time agent secret>
      #   JENKINS_AGENT_NAME = <agent name registered in controller>
      environment = []

      portMappings = [
        {
          containerPort = 50000
          hostPort      = 50000
          protocol      = "tcp"
        }
      ]

      ulimits = [
        {
          name      = "nofile"
          softLimit = 65536
          hardLimit = 65536
        }
      ]
    }
  ])

  tags = { Name = "${var.project}-${var.environment}-jenkins-agent" }
}
