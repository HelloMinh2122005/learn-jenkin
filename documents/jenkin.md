# Jenkins — Complete Reference Guide

> Documentation for the `learn-jenkins` project.  
> Jenkins runs locally via Docker/Podman at **http://localhost:8082**.

---

## Table of Contents

1. [What is Jenkins?](#1-what-is-jenkins)
2. [Core Concepts](#2-core-concepts)
3. [Architecture](#3-architecture)
4. [Jobs & Project Types](#4-jobs--project-types)
5. [Pipelines](#5-pipelines)
6. [Agents & Executors](#6-agents--executors)
7. [Plugins](#7-plugins)
8. [This Project's Setup](#8-this-projects-setup)
9. [Common Workflow](#9-common-workflow)
10. [Useful CLI Commands](#10-useful-cli-commands)

---

## 1. What is Jenkins?

Jenkins is an open-source **automation server** written in Java. It is the most widely used tool for implementing **CI/CD** (Continuous Integration / Continuous Delivery) pipelines.

### What Jenkins does

| Capability | Description |
|---|---|
| **Continuous Integration** | Automatically build & test code on every push |
| **Continuous Delivery** | Automatically deploy to staging/production after tests pass |
| **Task Automation** | Run any script, tool, or CLI command on a schedule or trigger |
| **Pipeline Orchestration** | Chain multiple steps, stages, and tools into a single workflow |

### Why Jenkins?

- Massive plugin ecosystem (1800+ plugins)
- Language and tool agnostic
- Runs anywhere (bare metal, Docker, Kubernetes, cloud)
- Free and open-source
- Strong community and long track record

---

## 2. Core Concepts

### Controller (formerly "Master")

The **Jenkins Controller** is the central process that:
- Hosts the web UI
- Stores all configuration, job definitions, and build history
- Schedules builds on agents
- Records and presents build results

In this project the controller runs inside the `jenkins-local` container.

### Build

A **build** is a single execution of a job. Each build:
- Gets a unique sequential number (`#1`, `#2`, …)
- Has its own workspace and logs
- Reports a result: `SUCCESS`, `UNSTABLE`, `FAILURE`, `ABORTED`

### Workspace

A directory on the agent where Jenkins checks out source code and runs build steps. Each job gets its own workspace.

### Artifact

A file produced by a build that Jenkins stores and makes available for download (e.g., a `.jar`, Docker image digest, test report).

---

## 3. Architecture

```
┌─────────────────────────────────────────────┐
│              Jenkins Controller              │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  │
│  │  Job A   │  │  Job B   │  │  Job C   │  │
│  └──────────┘  └──────────┘  └──────────┘  │
│         Scheduler / Queue                   │
└──────────────────┬──────────────────────────┘
                   │ Remoting / SSH / JNLP
        ┌──────────┴──────────┐
        │                     │
  ┌─────▼──────┐       ┌──────▼──────┐
  │  Agent 1   │       │  Agent 2    │
  │ (Linux/JDK)│       │ (Docker)    │
  └────────────┘       └─────────────┘
```

- The **controller** distributes work to **agents**.
- Agents do the actual build work (compile, test, deploy).
- The controller itself should not run heavy build tasks (configure 0 executors on controller in production).

---

## 4. Jobs & Project Types

A **Job** (also called a *project*) is the fundamental unit of work in Jenkins.

### Freestyle Project

The original job type. Configuration is done through the UI (no code).

- Good for simple, single-step tasks
- Limited flexibility for complex workflows
- Not recommended for new pipelines

```
[SCM checkout] → [Build step 1] → [Build step 2] → [Post-build action]
```

### Pipeline

Code-based job defined in a `Jenkinsfile`. Two sub-types:

| Sub-type | Description |
|---|---|
| **Declarative Pipeline** | Structured, opinionated DSL — recommended for most use cases |
| **Scripted Pipeline** | Full Groovy scripting — more flexible, more complex |

### Multibranch Pipeline

Automatically creates a pipeline job for **every branch** in a repository. Detects new branches/PRs and creates jobs for them automatically.

### Organisation Folder

Scans an entire GitHub/GitLab organisation and creates Multibranch Pipelines for every repository that contains a `Jenkinsfile`.

---

## 5. Pipelines

A **Pipeline** is a suite of plugins that supports implementing and integrating CI/CD pipelines into Jenkins via code (`Jenkinsfile`).

### Declarative Pipeline Structure

```groovy
pipeline {
    agent any                    // where to run

    environment {                // environment variables
        APP_NAME = 'jenkin'
        DOCKER_IMAGE = "myrepo/${APP_NAME}"
    }

    options {
        timeout(time: 30, unit: 'MINUTES')
        disableConcurrentBuilds()
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Build') {
            steps {
                sh './mvnw clean package -DskipTests -B'
            }
        }

        stage('Test') {
            steps {
                sh './mvnw test -B'
            }
            post {
                always {
                    junit 'target/surefire-reports/**/*.xml'
                }
            }
        }

        stage('Docker Build & Push') {
            steps {
                sh 'docker build -t ${DOCKER_IMAGE}:${BUILD_NUMBER} .'
                sh 'docker push ${DOCKER_IMAGE}:${BUILD_NUMBER}'
            }
        }

        stage('Deploy') {
            when {
                branch 'main'
            }
            steps {
                sh 'podman compose -f jenkin/infra/docker-compose.yaml up -d --build'
            }
        }
    }

    post {
        success { echo 'Pipeline succeeded!' }
        failure { echo 'Pipeline failed.' }
        always  { cleanWs() }
    }
}
```

### Key Directives

| Directive | Purpose |
|---|---|
| `agent` | Specifies where the pipeline or stage runs |
| `stages` | Contains the ordered list of stages |
| `stage` | A logical group of steps (shown in the UI) |
| `steps` | The actual commands/actions to run |
| `post` | Actions to run after stages complete (`always`, `success`, `failure`) |
| `environment` | Declares environment variables |
| `options` | Pipeline-level settings (timeout, concurrent builds, etc.) |
| `when` | Conditional execution of a stage |
| `parameters` | User-supplied inputs at build time |
| `triggers` | Automated build triggers (cron, upstream, webhook) |

### Parallel Stages

```groovy
stage('Parallel Tests') {
    parallel {
        stage('Unit Tests') {
            steps { sh './mvnw test -B' }
        }
        stage('Integration Tests') {
            steps { sh './mvnw verify -B' }
        }
    }
}
```

---

## 6. Agents & Executors

### What is an Agent?

An **agent** (formerly "slave") is a machine that connects to the Jenkins controller and runs build jobs. Agents can be:

- Physical machines
- VMs
- Docker containers
- Kubernetes pods

### Agent Types

| Type | Description |
|---|---|
| `any` | Run on any available agent |
| `none` | No global agent; each stage must declare its own |
| `label 'linux'` | Run only on agents with the label `linux` |
| `docker { image 'maven:3.9' }` | Spin up a container and run inside it |
| `node { label 'agent1' }` | (Scripted) run on a specific node |

### Agent Connection Methods

| Method | Description |
|---|---|
| **SSH** | Controller SSHes into the agent — most common for Linux agents |
| **JNLP / WebSocket** | Agent initiates connection to controller — used for Docker/K8s agents |
| **Inbound (agent.jar)** | Agent runs `agent.jar` and connects outbound |

### Executor

An **executor** is a single slot on an agent for running one build. An agent with 3 executors can run 3 builds simultaneously.

```
Agent (4 CPUs) → 2 executors → runs 2 builds at a time
```

### Docker Agent (used in this project)

```groovy
pipeline {
    agent {
        docker {
            image 'eclipse-temurin:21-jdk-jammy'
            args  '-v $HOME/.m2:/root/.m2'   // cache Maven deps
        }
    }
    stages { ... }
}
```

Jenkins pulls the image, runs the build inside the container, then discards it.

### Port 50000

The port exposed in `docker-compose.yaml` (`50000:50000`) is the **JNLP agent port** — used when external agents connect to this Jenkins controller.

---

## 7. Plugins

Jenkins' power comes from its plugin ecosystem. Key plugins for this project:

| Plugin | Purpose |
|---|---|
| **Pipeline** | Core pipeline/Jenkinsfile support |
| **Git** | SCM checkout from Git repositories |
| **GitHub** | GitHub webhooks, PR status updates |
| **Docker Pipeline** | `docker { image '...' }` agent syntax |
| **Blue Ocean** | Modern pipeline visualisation UI |
| **Credentials** | Securely store passwords, tokens, SSH keys |
| **JUnit** | Parse and display test results |
| **Maven Integration** | Maven build support |
| **Email Extension** | Send build notification emails |
| **Workspace Cleanup** | `cleanWs()` step |

---

## 8. This Project's Setup

### Services (docker-compose.yaml)

| Container | Image | Host Port | Purpose |
|---|---|---|---|
| `postgres` | `postgres:17-alpine` | `5434` | Application database |
| `server` | Built from `jenkin/Dockerfile` | `8080` | Spring Boot REST API |
| `jenkins-local` | `jenkins/jenkins:lts-jdk21` | `8082` | Jenkins CI server |

### Jenkins Container Details

```yaml
jenkins-local:
  image: docker.io/jenkins/jenkins:lts-jdk21
  container_name: jenkins-local
  ports:
    - 8082:8080   # Jenkins web UI
    - 50000:50000 # JNLP agent port
  volumes:
    - jenkins_home:/var/jenkins_home  # persistent data
  networks:
    - app-network  # shares network with postgres and server
  restart: unless-stopped
```

### First-Time Setup

1. Start Jenkins:
   ```bash
   podman compose -f jenkin/infra/docker-compose.yaml up -d jenkins-local
   ```

2. Get the initial admin password:
   ```bash
   podman exec jenkins-local cat /var/jenkins_home/secrets/initialAdminPassword
   ```

3. Open **http://localhost:8082** and paste the password.

4. Install suggested plugins.

5. Create your admin user.

### Connecting Jenkins to the Spring App

Because all three services share `app-network`, Jenkins can reach the Spring server by hostname inside pipelines:

```bash
curl http://server:8080/api/v1/hello
```

---

## 9. Common Workflow

### Typical CI Pipeline for this project

```
Developer pushes to GitHub
        │
        ▼
Jenkins receives webhook
        │
        ▼
┌──────────────────┐
│  Stage: Checkout │  git clone / checkout scm
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│  Stage: Build    │  ./mvnw clean package -DskipTests -B
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│  Stage: Test     │  ./mvnw test -B  → JUnit report
└────────┬─────────┘
         │
         ▼
┌────────────────────────┐
│  Stage: Docker Build   │  podman build → tag → push
└────────┬───────────────┘
         │
         ▼  (only on main branch)
┌────────────────────────┐
│  Stage: Deploy         │  podman compose up -d --build
└────────────────────────┘
```

### Build Triggers

| Trigger | Config |
|---|---|
| GitHub Webhook | Push event → Jenkins URL `/github-webhook/` |
| Poll SCM | `H/5 * * * *` (every 5 min, check for changes) |
| Cron schedule | `H 2 * * 1-5` (weekdays at 2 AM) |
| Manual | Click "Build Now" in UI |
| Upstream job | After another job finishes |

---

## 10. Useful CLI Commands

### Container management

```bash
# Start all services
podman compose -f jenkin/infra/docker-compose.yaml up -d

# Start only Jenkins
podman compose -f jenkin/infra/docker-compose.yaml up -d jenkins-local

# Stop all
podman compose -f jenkin/infra/docker-compose.yaml down

# View Jenkins logs
podman logs -f jenkins-local

# Open shell inside Jenkins container
podman exec -it jenkins-local bash

# Get initial admin password
podman exec jenkins-local cat /var/jenkins_home/secrets/initialAdminPassword
```

### Jenkins CLI (jenkins-cli.jar)

Jenkins exposes a CLI tool downloadable from the UI.

```bash
# Download
curl -O http://localhost:8082/jnlpJars/jenkins-cli.jar

# List jobs
java -jar jenkins-cli.jar -s http://localhost:8082 -auth admin:password list-jobs

# Trigger a build
java -jar jenkins-cli.jar -s http://localhost:8082 -auth admin:password build my-job

# View build log
java -jar jenkins-cli.jar -s http://localhost:8082 -auth admin:password console my-job 1
```

### Maven wrapper (inside the Spring project)

```bash
# Build without tests
./mvnw clean package -DskipTests -B

# Run all tests
./mvnw test -B

# Resolve dependencies only
./mvnw dependency:resolve -B
```

---

*Last updated: 2026-05-24*
