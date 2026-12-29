# Deploy the FastAPI Employee API to EC2

Pull requests to `master` build the Docker image and check the API's home endpoint. A push to `master` runs the same check. Once deployment is enabled, Systems Manager tells EC2 to fetch and build that commit and replace the running container. GitHub uses a short-lived AWS session through OpenID Connect. The deployment works without opening inbound SSH to the GitHub runner.

## 1. Prepare Ubuntu EC2

In AWS Systems Manager, confirm the instance is online in `ap-southeast-2`. The instance needs a working SSM Agent and permissions such as the AWS-managed `AmazonSSMManagedInstanceCore` policy on its instance role. If it already appears online, use its existing configuration.

Open a Session Manager shell. If Docker is absent, install it along with Git and curl:

```bash
sudo apt-get update
sudo apt-get install -y docker.io git curl
sudo systemctl enable --now docker
sudo ss -ltn '( sport = :8000 )'
```

The example binds the API to `127.0.0.1:8000`. If port 8000 is already in use, choose another free loopback port in `deploy/ec2.sh` and point your Nginx upstream at that port. If you already have Nginx serving this API, set its upstream to `http://127.0.0.1:8000` after the new container is running. The instance needs outbound access to GitHub, Docker Hub, PyPI, and Systems Manager. The EC2 machine builds the image, so no registry setup is needed.

## 2. Set up GitHub's AWS role

In AWS IAM, create or reuse the OpenID Connect identity provider `https://token.actions.githubusercontent.com` with audience `sts.amazonaws.com`. Create a role for the workflow. Replace `ACCOUNT_ID` and `INSTANCE_ID` in the JSON below with your actual values. Adjust the region if your instance is elsewhere.

Use this role trust policy:

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {
      "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com"
    },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": {
        "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
        "token.actions.githubusercontent.com:sub": "repo:ritikbhvisko123/aws-trail:ref:refs/heads/master"
      }
    }
  }]
}
```

Add this permissions policy to the same role:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "ssm:SendCommand",
      "Resource": [
        "arn:aws:ssm:ap-southeast-2::document/AWS-RunShellScript",
        "arn:aws:ec2:ap-southeast-2:ACCOUNT_ID:instance/INSTANCE_ID"
      ]
    },
    {
      "Effect": "Allow",
      "Action": "ssm:GetCommandInvocation",
      "Resource": "*"
    }
  ]
}
```

SSM runs the deployment with elevated privileges on the target instance. Control who can push workflow changes to `master`.

## 3. Enable and verify deployment

In GitHub, go to **Settings → Secrets and variables → Actions → Variables** and add these repository variables.

| Variable | Value |
| --- | --- |
| `AWS_REGION` | `ap-southeast-2` |
| `AWS_DEPLOY_ROLE_ARN` | ARN of the GitHub deployment role |
| `EC2_INSTANCE_ID` | The managed instance ID, beginning with `i-` |
| `EC2_DEPLOY_ENABLED` | `true` once EC2 and IAM are ready |

After the workflow is merged into `master`, use **Actions → FastAPI CI/CD → Run workflow** and select `master`. Future pushes deploy automatically after the smoke test passes. On the instance, verify the running container:

```bash
curl --fail --silent --show-error http://127.0.0.1:8000/
sudo docker ps --filter name=aws-trail-api
```

The response should contain `Welcome to Employee API`. If the deploy job fails, check its Systems Manager command ID and output in GitHub Actions. If the SSH connection times out, Session Manager still works as long as the instance is online in Systems Manager.

## Deployments and employee data

A deployment briefly stops the old container to free port 8000. If the new container fails to start or answer the health check, the script attempts to restart the previous container and fails the workflow so you see the error. This demo stores all employee records in memory, so records are lost on process restart, including a rollback. Keep the demo private if you use real employee data, and add authentication and persistent storage before using it for production. Docker retains old images locally. Review disk usage periodically with `sudo docker system df`.
