# Jenkinsfile Explained

> Line-by-line walkthrough of the `Jenkinsfile` at the root of this repository.

---

## Overview

The pipeline has **7 stages** split across two types of agents:

| Agent | Stages | Why |
|---|---|---|
| **AWS Fargate** | Build, Checkstyle, Test, Package | Isolated, scalable, no persistent state needed |
| **Jenkins Controller** (`any`) | Checkout, Docker Build, Push to GHCR | Needs Docker daemon; Fargate cannot run Docker-in-Docker |

```
GitHub Push
    │
    ▼
[Controller]  Checkout → stash source
    │
    ▼
[Fargate #1]  Build    (compile)
[Fargate #2]  Checkstyle
[Fargate #3]  Test     → JUnit report
[Fargate #4]  Package  → stash .jar
    │
    ▼
[Controller]  Docker Build → Docker Push to GHCR
```

---

## Section by Section

### `agent none`

```groovy
agent none
```

Declares that there is **no global agent**. Each `stage` must declare its own `agent` block. This is the correct approach when mixing controller and Fargate agents within the same pipeline.

---

### `environment`

```groovy
environment {
    GHCR_REGISTRY = 'ghcr.io'
    GHCR_USERNAME = 'your-github-username'
    IMAGE_NAME    = 'learn-jenkins/jenkin-server'
    IMAGE_TAG     = "${env.BRANCH_NAME}-${env.BUILD_NUMBER}"
    FULL_IMAGE    = "${GHCR_REGISTRY}/${GHCR_USERNAME}/${IMAGE_NAME}:${IMAGE_TAG}"
    LATEST_IMAGE  = "${GHCR_REGISTRY}/${GHCR_USERNAME}/${IMAGE_NAME}:latest"
    GHCR_CRED_ID  = 'ghcr-credentials'
    FARGATE_LABEL = 'fargate'
}
```

| Variable | Description |
|---|---|
| `GHCR_REGISTRY` | GitHub Container Registry hostname |
| `GHCR_USERNAME` | Your GitHub username |
| `IMAGE_NAME` | `<repo>/<image>` path under GHCR |
| `IMAGE_TAG` | Unique per build: `main-42`, `develop-7`, etc. |
| `FULL_IMAGE` | Complete image reference with tag |
| `LATEST_IMAGE` | Same image also tagged `latest` |
| `GHCR_CRED_ID` | ID of the Jenkins credential holding your GitHub PAT |
| `FARGATE_LABEL` | Must match the label configured in the Jenkins ECS cloud agent template |

---

### `options`

```groovy
options {
    timeout(time: 30, unit: 'MINUTES')   // Kill the build if it runs too long
    disableConcurrentBuilds()             // Only one build runs at a time
    buildDiscarder(logRotator(numToKeepStr: '10'))  // Keep last 10 builds only
}
```

---

### Stage 1 — Checkout (`agent any`)

```groovy
stage('Checkout') {
    agent any
    steps {
        checkout scm           // Clone the repo that triggered this build
        stash name: 'source', includes: '**/*', excludes: '.git/**'
    }
}
```

**Why `stash`?** Because subsequent stages run on **different machines** (Fargate containers). The workspace is not shared between agents. `stash` serialises the source tree and stores it on the controller; each Fargate stage calls `unstash 'source'` to restore it.

---

### Stages 2–4 — Build, Checkstyle, Test (`agent { label 'fargate' }`)

```groovy
agent { label "${FARGATE_LABEL}" }
```

Jenkins reads `FARGATE_LABEL = 'fargate'` and schedules the stage on any available agent with the label `fargate`. The Amazon ECS plugin sees the request, calls `ecs:RunTask` to spin up a Fargate container, waits for it to connect via JNLP, runs the steps, then terminates the task.

**Build:**
```groovy
sh './mvnw clean compile -B -q'
```
Compiles Java source. Fails fast if there are compilation errors.

**Checkstyle:**
```groovy
sh './mvnw checkstyle:checkstyle -B -q'

recordIssues(
    tools: [checkStyle(pattern: 'jenkin/target/checkstyle-result.xml')],
    qualityGates: [[threshold: 20, type: 'TOTAL', unstable: true]]
)
```
Generates `checkstyle-result.xml`, then the `recordIssues` step parses it and publishes the report in Jenkins UI. If violations exceed 20, the build is marked **UNSTABLE** (not failed).

**Test:**
```groovy
sh './mvnw test -B'
junit testResults: 'jenkin/target/surefire-reports/**/*.xml'
```
Runs unit tests. `junit` publishes the results — you get a pass/fail graph on the job page.

---

### Stage 5 — Package (`agent { label 'fargate' }`)

```groovy
sh './mvnw package -DskipTests -B -q'
stash name: 'jar', includes: 'jenkin/target/*.jar'
archiveArtifacts artifacts: 'jenkin/target/*.jar', fingerprint: true
```

- `-DskipTests` — tests already ran in Stage 4; no need to re-run
- `stash 'jar'` — makes the `.jar` available to the Docker stage on the controller
- `archiveArtifacts` — stores the `.jar` in Jenkins' build record (downloadable from the UI)

---

### Stage 6 — Docker Build (`agent any`)

```groovy
unstash 'source'
unstash 'jar'
sh """
    docker build \
        --label "org.opencontainers.image.revision=${env.GIT_COMMIT}" \
        -t ${FULL_IMAGE} -t ${LATEST_IMAGE} .
"""
```

Back on the controller. Restores both `source` and `jar` stashes so the Dockerfile can `COPY` the compiled jar. OCI labels embed the Git commit SHA for traceability.

> **Why not on Fargate?** AWS Fargate does not support privileged containers, so Docker-in-Docker (DinD) is not possible. The controller (running locally via Docker/Podman) has a Docker daemon available.

---

### Stage 7 — Push to GHCR (`agent any`)

```groovy
when {
    anyOf { branch 'main'; branch 'develop' }
}
withCredentials([usernamePassword(credentialsId: "${GHCR_CRED_ID}", ...)]) {
    sh 'echo "${DOCKER_TOKEN}" | docker login ghcr.io -u "${DOCKER_USER}" --password-stdin'
    sh 'docker push ${FULL_IMAGE}'
    sh 'docker push ${LATEST_IMAGE}'
    sh 'docker logout ghcr.io'
}
```

- **`when`** — Push only happens on `main` or `develop` branches. Feature branches build and test but do not publish images.
- **`withCredentials`** — Injects the GitHub PAT from Jenkins secret store into environment variables. The credentials never appear in logs.
- `--password-stdin` — Avoids the password appearing in the process list.

---

### `post` (global)

```groovy
post {
    success  { echo "✅ ..." }
    failure  { echo "❌ ..." }
    unstable { echo "⚠️ ..." }
    always   {
        node('built-in') { cleanWs() }
    }
}
```

`cleanWs()` wipes the controller workspace after every build. The `node('built-in')` wrapper is required because the top-level agent is `none` — `cleanWs()` needs an agent context.

---

## Required Jenkins Setup

Before the pipeline runs, configure these in **Manage Jenkins**:

### 1. Amazon ECS Plugin — Cloud Config

```
Manage Jenkins → Clouds → New cloud → Amazon ECS
```

| Field | Value |
|---|---|
| Name | `fargate-cloud` |
| Amazon ECS Region | `ap-southeast-1` |
| ECS Cluster | `learn-jenkins-dev-jenkins-ci` |
| Credentials | IAM User `learn-jenkins-dev-jenkins-local` (AWS credentials kind) |

**Agent Template:**

| Field | Value |
|---|---|
| Label | `fargate` |
| Docker image | `jenkins/inbound-agent:latest-jdk21` |
| Launch type | `FARGATE` |
| Subnets | `subnet-081bba9d43c611f77,subnet-019a7760349652cdd` |
| Security groups | `sg-0399388e1bb1f4773` |
| Assign public IP | `ENABLED` |
| Task execution role | `arn:aws:iam::437773037594:role/learn-jenkins-dev-fargate-agent-execution` |
| CPU | `1024` |
| Memory | `2048` |

### 2. GHCR Credential

```
Manage Jenkins → Credentials → (global) → Add
Kind: Username with password
Username: <your-github-username>
Password: <GitHub PAT with write:packages scope>
ID: ghcr-credentials
```

### 3. AWS Credential (for ECS plugin)

```
Manage Jenkins → Credentials → (global) → Add
Kind: AWS Credentials
Access Key ID: AKIAWL3KOOANAYE254NO
Secret Access Key: (from: terraform output -raw jenkins_local_secret_access_key)
ID: aws-fargate-credentials
```

---

*Last updated: 2026-05-24*
