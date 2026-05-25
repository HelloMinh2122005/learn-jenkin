# GitHub Webhook → Jenkins Pipeline Setup Guide

> **Goal:** Automatically trigger a Jenkins pipeline every time code is pushed to GitHub, using ngrok to expose your local Jenkins instance.

---

## Table of Contents

1. [Prerequisites](#1-prerequisites)
2. [Expose Jenkins with ngrok](#2-expose-jenkins-with-ngrok)
3. [Configure GitHub Webhook](#3-configure-github-webhook)
4. [Verify the Connection](#4-verify-the-connection)
5. [Create a Pipeline Job in Jenkins UI](#5-create-a-pipeline-job-in-jenkins-ui)
6. [Create the Jenkinsfile](#6-create-the-jenkinsfile)
7. [End-to-End Flow](#7-end-to-end-flow)
8. [Troubleshooting](#8-troubleshooting)

---

## 1. Prerequisites

| Requirement | Detail |
|---|---|
| Jenkins running | `http://localhost:8082` (via `jenkins-local` container) |
| ngrok installed | [https://ngrok.com/download](https://ngrok.com/download) |
| GitHub repository | With admin access to configure webhooks |
| **GitHub Integration Plugin** | Installed in Jenkins (`Manage Jenkins → Plugins`) |

Install the required Jenkins plugin if not already present:

```
Manage Jenkins → Plugins → Available plugins → search "GitHub Integration"
```

---

## 2. Expose Jenkins with ngrok

Jenkins runs locally on port `8082`. GitHub cannot reach `localhost` directly, so we use **ngrok** to create a public tunnel.

```bash
ngrok http 8082
```

Expected output:

```
Session Status    online
Account           your-account
Forwarding        https://abc123xyz.ngrok-free.app -> http://localhost:8082
```

> **Important:** Copy the `https://...ngrok-free.app` URL — you will need it in the next step.
> The tunnel is active only while `ngrok` is running. Keep it open during development.

---

## 3. Configure GitHub Webhook

Go to your GitHub repository:

```
Repository → Settings → Webhooks → Add webhook
```

Fill in the fields exactly as follows:

### Payload URL

```
https://<your-random-id>.ngrok-free.app/github-webhook/
```

> **Rules:**
> - Replace `<your-random-id>` with the actual subdomain from ngrok.
> - The suffix `/github-webhook/` is **mandatory** — this is the fixed route registered by the Jenkins GitHub Integration Plugin.
> - The **trailing slash `/`** at the end is **required**. Omitting it causes a `302 Redirect` which GitHub may not follow correctly.

### Content type

```
application/json
```

> The default `application/x-www-form-urlencoded` is **not recommended**. Always use `application/json`.

### Secret

```
(leave blank for local development)
```

> **Note:** For learning projects, leaving this blank is acceptable to reduce complexity.  
> In a **production** environment, always set an HMAC hex digest secret so Jenkins can verify the integrity and authenticity of incoming payloads.

### SSL verification

```
☑ Enable SSL verification
```

> ngrok tunnels include a valid SSL/TLS certificate by default, so SSL verification can be safely enabled.

### Which events would you like to trigger this webhook?

```
● Just the push event
```

> This triggers the Jenkins pipeline every time new code is pushed to any branch.

### Active

```
☑ Active
```

> Ensures the webhook takes effect immediately after saving.

### Summary

| Field | Value |
|---|---|
| Payload URL | `https://<id>.ngrok-free.app/github-webhook/` |
| Content type | `application/json` |
| Secret | *(blank)* |
| SSL verification | Enabled |
| Events | Just the push event |
| Active | ✅ |

Click **Add webhook** to save.

---

## 4. Verify the Connection

After saving, GitHub automatically sends a **ping** event to Jenkins.

1. On the webhook settings page, scroll down to **Recent Deliveries**.
2. Click the latest delivery entry.
3. Check the **Response** tab.

| Result | Meaning |
|---|---|
| ✅ HTTP `200 OK` | Jenkins received and acknowledged the ping. Everything is working. |
| ❌ HTTP `302` | Trailing slash missing from Payload URL. Fix the URL. |
| ❌ Connection refused / timeout | ngrok is not running, or the URL is wrong. |
| ❌ HTTP `403` | Jenkins CSRF protection is blocking the request. See [Troubleshooting](#8-troubleshooting). |

---

## 5. Create a Pipeline Job in Jenkins UI

Open Jenkins at **http://localhost:8082**.

### Step 1 — New Item

- Click **New Item** (left sidebar) or **Create a job** on the dashboard.
- Enter a job name, e.g.: `jenkin-ci`
- Select **Pipeline**
- Click **OK**

### Step 2 — General settings (optional)

- ☑ **GitHub project** → enter your repository URL (for display link only):
  ```
  https://github.com/<your-username>/<your-repo>
  ```

### Step 3 — Build Triggers

☑ Check **GitHub hook trigger for GITScm polling**

> This setting tells Jenkins: *"Wake up when a GitHub push webhook arrives."*  
> Without this, the webhook ping will succeed (200 OK) but no build will start.

### Step 4 — Pipeline Definition

In the **Pipeline** section:

| Field | Value |
|---|---|
| Definition | `Pipeline script from SCM` |
| SCM | `Git` |
| Repository URL | `https://github.com/<your-username>/<your-repo>.git` |
| Credentials | Add if private repo (GitHub token or SSH key) |
| Branch Specifier | `*/main` |
| Script Path | `Jenkinsfile` |

> **Script Path** is the path to the `Jenkinsfile` **relative to the repository root**.  
> If your Jenkinsfile is at the root, enter just `Jenkinsfile`.

Click **Save**.

---

## 6. Create the Jenkinsfile

Place a `Jenkinsfile` at the **root of your repository**:

```groovy
pipeline {
    agent any

    environment {
        IMAGE_NAME = 'jenkin-server'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Build') {
            steps {
                dir('jenkin') {
                    sh './mvnw clean package -DskipTests -B'
                }
            }
        }

        stage('Test') {
            steps {
                dir('jenkin') {
                    sh './mvnw test -B'
                }
            }
            post {
                always {
                    junit 'jenkin/target/surefire-reports/**/*.xml'
                }
            }
        }

        stage('Docker Build') {
            steps {
                dir('jenkin') {
                    sh 'podman build -t ${IMAGE_NAME}:${BUILD_NUMBER} .'
                }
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
        success {
            echo "✅ Build #${BUILD_NUMBER} succeeded."
        }
        failure {
            echo "❌ Build #${BUILD_NUMBER} failed."
        }
        always {
            cleanWs()
        }
    }
}
```

Commit and push this file to trigger the first build:

```bash
git add Jenkinsfile
git commit -m "ci: add Jenkinsfile"
git push origin main
```

---

## 7. End-to-End Flow

```
git push origin main
        │
        ▼
GitHub sends POST to https://<id>.ngrok-free.app/github-webhook/
        │
        ▼
ngrok forwards to http://localhost:8082/github-webhook/
        │
        ▼
Jenkins GitHub Integration Plugin receives event
        │
        ▼
Jenkins finds job with "GitHub hook trigger for GITScm polling" enabled
        │
        ▼
Jenkins queues a build → assigns to available executor
        │
        ▼
Jenkins clones the repo → reads Jenkinsfile
        │
        ▼
Stages run: Checkout → Build → Test → Docker Build → Deploy
        │
        ▼
Build result reported in Jenkins UI
```

---

## 8. Troubleshooting

### 403 Forbidden on webhook ping

Jenkins CSRF protection may block unauthenticated POST requests.

**Fix:** In Jenkins, go to:
```
Manage Jenkins → Security → CSRF Protection
```
Enable **"Enable proxy compatibility"**, or configure an exception for `/github-webhook/`.

Alternatively, use an API token in the Payload URL:
```
https://<user>:<api-token>@<id>.ngrok-free.app/github-webhook/
```

### Webhook succeeds (200 OK) but no build starts

- Verify **"GitHub hook trigger for GITScm polling"** is checked in the job config.
- Verify the branch pushed matches the **Branch Specifier** in the job (`*/main`).
- Check Jenkins system log: `Manage Jenkins → System Log`.

### ngrok URL changes on restart

ngrok free tier generates a new URL every time it restarts. You must:
1. Update the GitHub webhook Payload URL with the new ngrok URL.
2. Or upgrade to a paid ngrok plan for a fixed subdomain.

### Build queued but not running

The built-in node has 0 executors (common production setting). For local dev, set at least 1 executor:
```
Manage Jenkins → Nodes → Built-In Node → Configure → Number of executors → 2
```

---

*Last updated: 2026-05-24*
