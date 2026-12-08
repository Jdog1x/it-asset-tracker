# Runbook: IT Asset Tracker on AWS

Operational procedures for the `dev` stack in `us-east-2`. Commands are bash (Git Bash on Windows works). Run them from `infra/` with an AWS session for the account, unless they say to run on the instance.

Handy values come from Terraform:

```bash
cd infra
terraform output                       # all outputs
ID=$(terraform output -raw instance_id)
URL=$(terraform output -raw app_url)
DOC=it-asset-tracker-dev-deploy
```

## Contents

1. [Access the instance](#1-access-the-instance)
2. [Deploy](#2-deploy)
3. [Roll back to the previous image](#3-roll-back-to-the-previous-image)
4. [Logs and alarms](#4-logs-and-alarms)
5. [Database restore](#5-database-restore) (test procedure and real recovery)
6. [Rotate the database password](#6-rotate-the-database-password)
7. [Teardown and rebuild](#7-teardown-and-rebuild)

---

## 1. Access the instance

There is no SSH key and port 22 is closed. Use SSM Session Manager:

- **Console:** EC2 → Instances → `it-asset-tracker-dev-api` → Connect → Session Manager → Connect.
- **CLI:** `aws ssm start-session --target "$ID"` (needs the [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)).

Useful on the instance (run `sudo -i` first):

| What | Command |
|---|---|
| Running container | `docker ps` |
| Deployed / previous tag | `cat /var/lib/it-asset-tracker/current_tag /var/lib/it-asset-tracker/previous_tag` |
| First-boot log | `less /var/log/cloud-init-output.log` |
| Health locally | `curl -s localhost:8000/health/db` |
| Health reporter | `systemctl list-timers report-health.timer` |

## 2. Deploy

**Normal path:** merge or push to `main`. CI runs the tests, builds the image, and smoke-tests it. Then the `deploy` job:

1. Pushes the image to ECR as `it-asset-tracker:<commit-sha>`.
2. Runs the SSM document `it-asset-tracker-dev-deploy` with that SHA. On the instance, `deploy-app.sh` pulls the image, reads DB credentials from Secrets Manager, restarts the container and waits for `/health/db`.
3. Fails the workflow unless the public `$APP_URL/health/db` returns 200.

If the new container doesn't pass `/health/db` within 60 s, `deploy-app.sh` **automatically restarts the previous image** and the job fails. Check the job's "instance output" for the container logs.

**Manual deploy** of any image already in ECR:

```bash
SHA=<full or short commit sha that exists in ECR>
CMD=$(aws ssm send-command --document-name "$DOC" --instance-ids "$ID" \
  --parameters imageTag="$SHA" --query Command.CommandId --output text)
sleep 60
aws ssm get-command-invocation --command-id "$CMD" --instance-id "$ID" \
  --query '[Status, StandardOutputContent]' --output text
curl -f "$URL/health/db"
```

List the images available in ECR, newest first:

```bash
aws ecr describe-images --repository-name it-asset-tracker \
  --query 'reverse(sort_by(imageDetails, &imagePushedAt))[].[imageTags[0], imagePushedAt]' --output table
```

## 3. Roll back to the previous image

Use this when a deploy succeeded (the health check passed) but the release is bad.

1. Find the previous tag. Either read it on the instance with `cat /var/lib/it-asset-tracker/previous_tag`, or take the second row of the ECR listing above.
2. Deploy that tag with the manual deploy command in [section 2](#2-deploy).
3. Confirm `curl -f "$URL/health/db"` returns 200.
4. **Make it stick:** the next push to `main` deploys whatever is on `main`. Revert the bad commit (`git revert <sha>` and push) so CI doesn't redeploy it.

ECR keeps the 10 most recent images, so you can roll back up to 9 releases.

## 4. Logs and alarms

- **Container logs:** the CloudWatch log group `/it-asset-tracker/dev/app` keeps them for 14 days. Each deploy writes to a stream named `api-<sha>-<timestamp>`.

  ```bash
  aws logs tail /it-asset-tracker/dev/app --since 30m --follow
  ```

- **Alarms:** they email the SNS topic subscription. The first apply sends a confirmation email, and nothing is delivered until you click its link.

| Alarm | Meaning | First steps |
|---|---|---|
| `ec2-system-status-check` | AWS host problem | Auto-recovery is already running (same instance, IP and disk). Wait about 10 min, then check `/health`. |
| `ec2-instance-status-check` | OS problem (memory, kernel) | Reboot: `aws ec2 reboot-instances --instance-ids "$ID"`. The container restarts on its own. |
| `api-health` | `/health` not 200 for 3 min, or no data | Connect with Session Manager, run `docker ps` and `docker logs --tail 100 api`, then redeploy the current tag. |
| `api-db-health` | API can't reach Postgres | Check the RDS status in the console. If you just rotated the password, redeploy the current tag ([section 6](#6-rotate-the-database-password)). |
| `rds-free-storage-low` | Less than 2 GiB left of the 20 GB cap | Find the large tables. Storage autoscaling is off on purpose (cost cap). |

The health alarms treat missing data as unhealthy. If the instance is stopped or the reporter dies, they fire.

## 5. Database restore

RDS keeps automated backups for `db_backup_retention_days` (7 by default; **1 on this AWS Free plan account**, which caps retention), so it can restore to **any second** in that window (point-in-time restore). A restore always creates a **new** instance; it never overwrites the existing one.

> The restored DB has the master password that was valid at the restore point. If you rotated the password after that point, see [section 6](#6-rotate-the-database-password) to bring it back in line with Secrets Manager.

### 5a. Restore test (do this monthly; costs about $0.01)

The test proves the backups are restorable without touching production.

```bash
cd infra
SRC=it-asset-tracker-dev-postgres
TEST=it-asset-tracker-dev-restore-test

aws rds restore-db-instance-to-point-in-time \
  --source-db-instance-identifier "$SRC" \
  --target-db-instance-identifier "$TEST" \
  --use-latest-restorable-time \
  --db-instance-class db.t4g.micro \
  --db-subnet-group-name "$(terraform output -raw db_subnet_group)" \
  --vpc-security-group-ids "$(terraform output -raw rds_security_group_id)" \
  --no-publicly-accessible --no-multi-az --no-deletion-protection \
  --backup-retention-period 0 \
  --tags Key=Project,Value=it-asset-tracker Key=Purpose,Value=restore-test

aws rds wait db-instance-available --db-instance-identifier "$TEST"   # about 10-20 min
aws rds describe-db-instances --db-instance-identifier "$TEST" \
  --query 'DBInstances[0].Endpoint.Address' --output text
```

Next, compare the row counts between production and the restore. Run this **on the instance** (Session Manager, `sudo -i`):

```bash
source /etc/it-asset-tracker/config
PW=$(aws secretsmanager get-secret-value --region "$REGION" --secret-id "$SECRET_ID" \
  --query SecretString --output text | jq -r .password)
Q="select (select count(*) from assets) as assets, (select count(*) from incidents) as incidents;"

for HOST in "$DB_HOST" "<restored endpoint from above>"; do
  echo "== $HOST"
  docker run --rm -e PGPASSWORD="$PW" postgres:17 psql -h "$HOST" -U tracker -d "$DB_NAME" -c "$Q"
done
```

The counts should match, allowing for writes made since the restore point. Then delete the test instance:

```bash
aws rds delete-db-instance --db-instance-identifier "$TEST" --skip-final-snapshot --delete-automated-backups
```

Record the date, the restore time and the result, for example in a GitHub issue.

### 5b. Real recovery (data loss or corruption)

The plan is to restore into a **new instance that takes the original name**. The RDS endpoint is derived from the name, so the app's `DB_HOST` doesn't change.

1. **Pick the restore time:** just before the bad change, in UTC, for example `2026-12-04T15:30:00Z`.
2. **Move the damaged instance aside.** Keep it until you're sure.

   ```bash
   aws rds modify-db-instance --db-instance-identifier it-asset-tracker-dev-postgres \
     --new-db-instance-identifier it-asset-tracker-dev-postgres-old --apply-immediately
   aws rds wait db-instance-available --db-instance-identifier it-asset-tracker-dev-postgres-old
   ```

3. **Restore into the original name.** Run the 5a command with these changes:
   - `--source-db-instance-identifier it-asset-tracker-dev-postgres-old`
   - `--target-db-instance-identifier it-asset-tracker-dev-postgres`
   - `--restore-time <time>` instead of `--use-latest-restorable-time`
   - `--backup-retention-period 7` (or `1` on a Free plan account)
   - drop the `Purpose` tag

4. **Reconnect the app** by redeploying the current tag, which re-reads the secret and restarts the container. Then check `curl -f "$URL/health/db"`.
5. **Re-attach Terraform** to the restored instance:

   ```bash
   terraform state rm aws_db_instance.main
   terraform import aws_db_instance.main it-asset-tracker-dev-postgres
   terraform plan    # review: expect only small drift (e.g. tags, windows); apply to settle it
   ```

6. When the data is confirmed good, delete `it-asset-tracker-dev-postgres-old` the same way as the 5a cleanup.

## 6. Rotate the database password

The password is generated by Terraform as an *ephemeral* value. It is written to RDS and Secrets Manager but never stored in Terraform state. To rotate it, bump the version:

1. In `infra/terraform.tfvars`, increase `db_password_version`. If the line isn't there yet, add `db_password_version = 2`. Keep the new number there permanently; going back to an older number would rotate again.
2. Apply:

   ```bash
   cd infra
   terraform plan    # expect in-place updates to aws_db_instance.main and aws_secretsmanager_secret_version.db only
   terraform apply
   ```

   The new password goes to RDS and Secrets Manager in the same apply.
3. **Restart the app so it picks up the new password.** Connections the app already holds keep working, but new ones fail until you do this. Redeploy the running tag, which re-reads the secret:

   ```bash
   aws ssm send-command --document-name AWS-RunShellScript --instance-ids "$ID" \
     --parameters 'commands=["/usr/local/bin/deploy-app.sh --current"]' \
     --comment "restart after DB password rotation"
   ```

   Or run `sudo /usr/local/bin/deploy-app.sh --current` in a Session Manager session. (This uses your admin credentials. The CI deploy role can only run the deploy document.)
4. Confirm `curl -f "$URL/health/db"` returns 200. The `api-db-health` alarm will have fired briefly if step 3 took more than 3 minutes. That's expected.

If an apply fails halfway, RDS and the secret can be out of sync. Bump the version again and re-apply, so both get the same new value.

## 7. Teardown and rebuild

Tear down everything except the state bucket. This brings the cost to about $0:

```bash
cd infra
terraform destroy
```

Before destroying, delete the `AWS_DEPLOY_ROLE_ARN` repository variable in GitHub. The deploy job then skips itself, instead of failing against resources that no longer exist.

What gets deleted:
- the RDS instance (no final snapshot) and its automated backups
- the secret (immediately, no recovery window)
- the ECR repo and its images

Rebuild later:

```bash
terraform apply
```

The GitHub OIDC provider is shared: an AWS account can hold only one, and the [cloud-security-scanner](https://github.com/Jdog1x/cloud-security-scanner) stack in this account owns it. By default this stack looks it up (`create_github_oidc_provider = false`). If the scanner stack is not deployed, set `create_github_oidc_provider = true` in `terraform.tfvars` so this stack creates it instead.

After a rebuild, update the GitHub repository variables from `terraform output github_actions_variables`: the instance ID and public IP (`APP_URL`) change on every rebuild. If you deleted `AWS_DEPLOY_ROLE_ARN` to pause deploys while the stack was down, add it back. Then push to `main`, or run the manual deploy, to put an image on the new instance.

The state bucket (`infra/bootstrap`) is protected by `prevent_destroy` and costs a few cents a month at most.
