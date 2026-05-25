# ECS Cluster

output "ecs_cluster_name" {
  description = "Name of the Jenkins ECS cluster - paste into the Amazon ECS plugin config in Jenkins"
  value       = aws_ecs_cluster.jenkins.name
}

output "ecs_cluster_arn" {
  description = "ARN of the Jenkins ECS cluster"
  value       = aws_ecs_cluster.jenkins.arn
}

# Task Definition

output "agent_task_definition_arn" {
  description = "ARN of the Jenkins agent task definition"
  value       = aws_ecs_task_definition.jenkins_agent.arn
}

# Networking

output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "Public subnet IDs - configure in the ECS plugin Subnets field"
  value       = aws_subnet.public[*].id
}

output "fargate_agent_sg_id" {
  description = "Security Group ID for Fargate agents - configure in the ECS plugin Security Groups field"
  value       = aws_security_group.fargate_agent.id
}

output "jenkins_controller_sg_id" {
  description = "Security Group ID for the Jenkins Controller"
  value       = aws_security_group.jenkins_controller.id
}

# IAM

output "jenkins_controller_role_arn" {
  description = "IAM Role ARN for Jenkins Controller (attach to EC2 instance profile)"
  value       = aws_iam_role.jenkins_controller.arn
}

output "fargate_execution_role_arn" {
  description = "Fargate task execution role ARN - paste into ECS plugin Task Execution Role field"
  value       = aws_iam_role.fargate_agent_execution.arn
}

output "fargate_task_role_arn" {
  description = "Fargate task role ARN - the role assumed by the agent container"
  value       = aws_iam_role.fargate_agent_task.arn
}

# IAM User (local dev)

output "jenkins_local_iam_user" {
  description = "IAM User name for local Jenkins controller"
  value       = aws_iam_user.jenkins_controller_local.name
}

output "jenkins_local_access_key_id" {
  description = "AWS Access Key ID - add to Jenkins Credentials (AWS credentials kind)"
  value       = aws_iam_access_key.jenkins_controller_local.id
}

output "jenkins_local_secret_access_key" {
  description = "AWS Secret Access Key - retrieve with: terraform output -raw jenkins_local_secret_access_key"
  value       = aws_iam_access_key.jenkins_controller_local.secret
  sensitive   = true
}

# Quick-start summary

output "jenkins_ecs_plugin_config_summary" {
  description = "Values to paste into the Amazon ECS plugin configuration in Jenkins UI"
  value = {
    cluster_name        = aws_ecs_cluster.jenkins.name
    region              = var.aws_region
    subnets             = join(",", aws_subnet.public[*].id)
    security_groups     = aws_security_group.fargate_agent.id
    task_execution_role = aws_iam_role.fargate_agent_execution.arn
    launch_type         = "FARGATE"
    assign_public_ip    = "ENABLED"
  }
}
