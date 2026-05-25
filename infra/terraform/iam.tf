data "aws_iam_policy_document" "jenkins_controller_assume_role" {
  statement {
    sid     = "AllowEC2Assume"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# IAM Role: Jenkins Controller
# Attached to the EC2 instance that runs the Jenkins Controller.
# Grants minimum permissions to spawn and manage Fargate agent tasks.

resource "aws_iam_role" "jenkins_controller" {
  name               = "${var.project}-${var.environment}-jenkins-controller"
  assume_role_policy = data.aws_iam_policy_document.jenkins_controller_assume_role.json
  description        = "Jenkins Controller role - manages ECS Fargate agents"
}

# IAM Policy: ECS Fargate Agent Management

data "aws_iam_policy_document" "jenkins_ecs_fargate" {
  # Register and deregister task definitions
  statement {
    sid    = "ECSTaskDefinitions"
    effect = "Allow"
    actions = [
      "ecs:RegisterTaskDefinition",
      "ecs:DeregisterTaskDefinition",
      "ecs:DescribeTaskDefinition",
      "ecs:ListTaskDefinitions",
    ]
    resources = ["*"]
  }

  # Run, stop, and describe tasks in the Jenkins cluster only
  statement {
    sid    = "ECSTaskLifecycle"
    effect = "Allow"
    actions = [
      "ecs:RunTask",
      "ecs:StopTask",
      "ecs:DescribeTasks",
      "ecs:ListTasks",
    ]
    resources = [
      aws_ecs_cluster.jenkins.arn,
      "arn:aws:ecs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:task/${aws_ecs_cluster.jenkins.name}/*",
    ]
  }

  # iam:PassRole - required so RunTask can assign the execution role to the task
  statement {
    sid     = "PassRoleToECS"
    effect  = "Allow"
    actions = ["iam:PassRole"]
    resources = [
      aws_iam_role.fargate_agent_execution.arn,
      aws_iam_role.fargate_agent_task.arn,
    ]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }

  # Describe network resources to launch tasks into the VPC
  statement {
    sid    = "EC2NetworkDescribe"
    effect = "Allow"
    actions = [
      "ec2:DescribeSubnets",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeVpcs",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "jenkins_ecs_fargate" {
  name        = "${var.project}-${var.environment}-jenkins-ecs-fargate"
  description = "Allows Jenkins Controller to manage ECS Fargate agent tasks"
  policy      = data.aws_iam_policy_document.jenkins_ecs_fargate.json
}

resource "aws_iam_role_policy_attachment" "jenkins_controller_ecs" {
  role       = aws_iam_role.jenkins_controller.name
  policy_arn = aws_iam_policy.jenkins_ecs_fargate.arn
}

# Instance Profile (needed if controller runs on EC2)

resource "aws_iam_instance_profile" "jenkins_controller" {
  name = "${var.project}-${var.environment}-jenkins-controller"
  role = aws_iam_role.jenkins_controller.name
}

# IAM User: Jenkins Controller (for local/non-AWS setup)
# When Jenkins runs locally via Docker + ngrok, it cannot use an IAM Role.
# Create an IAM User with programmatic access instead.

resource "aws_iam_user" "jenkins_controller_local" {
  name = "${var.project}-${var.environment}-jenkins-local"
  path = "/ci/"
  tags = {
    Purpose = "Jenkins controller local - manages Fargate agents"
  }
}

resource "aws_iam_user_policy_attachment" "jenkins_controller_local_ecs" {
  user       = aws_iam_user.jenkins_controller_local.name
  policy_arn = aws_iam_policy.jenkins_ecs_fargate.arn
}

# Access key - store the secret in Jenkins Credentials (AWS credentials kind)
resource "aws_iam_access_key" "jenkins_controller_local" {
  user = aws_iam_user.jenkins_controller_local.name
}

# IAM Role: Fargate Agent Task Execution
# Used by ECS to pull the agent container image and write logs.

data "aws_iam_policy_document" "fargate_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "fargate_agent_execution" {
  name               = "${var.project}-${var.environment}-fargate-agent-execution"
  assume_role_policy = data.aws_iam_policy_document.fargate_assume_role.json
  description        = "ECS task execution role - pulls images and writes logs"
}

resource "aws_iam_role_policy_attachment" "fargate_agent_execution_managed" {
  role       = aws_iam_role.fargate_agent_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# IAM Role: Fargate Agent Task
# The role assumed by the running agent container itself.

resource "aws_iam_role" "fargate_agent_task" {
  name               = "${var.project}-${var.environment}-fargate-agent-task"
  assume_role_policy = data.aws_iam_policy_document.fargate_assume_role.json
  description        = "ECS task role - permissions inside the agent container"
}
