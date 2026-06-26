# SEV-1 Runbook: Total Service Outage

**Trigger:** SEV1 composite alarm fires OR > 5% error rate sustained for 5 minutes

## Step 1 — Acknowledge (0–2 min)

1. Acknowledge PagerDuty alert
2. Join incident Slack channel `#incidents-active`
3. Post: `I'm on it. Investigating now. [timestamp]`

## Step 2 — Assess (2–5 min)

```bash
# Check ECS service health
aws ecs describe-services --cluster prod --services my-service \
  --query 'services[0].{Running:runningCount,Desired:desiredCount,Status:status}'

# Check ALB target group health
aws elbv2 describe-target-health --target-group-arn $TARGET_GROUP_ARN

# Recent deployments (did something just change?)
aws ecs describe-services --cluster prod --services my-service \
  --query 'services[0].deployments'

# Check CloudWatch logs (last 10 errors)
aws logs filter-log-events \
  --log-group-name /ecs/my-service \
  --filter-pattern "ERROR" \
  --start-time $(date -d '15 minutes ago' +%s000) \
  --limit 20
```

## Step 3 — Immediate Mitigation Options

### Option A: Rollback last deployment
```bash
# Get previous task definition
PREV=$(aws ecs describe-services --cluster prod --services my-service \
  --query 'services[0].deployments[1].taskDefinition' --output text)

# Force new deployment with previous task def
aws ecs update-service --cluster prod --service my-service \
  --task-definition $PREV --force-new-deployment
```

### Option B: Scale out (if capacity issue)
```bash
aws ecs update-service --cluster prod --service my-service \
  --desired-count 20
```

### Option C: Enable maintenance page (Route 53 failover)
```bash
# Switch DNS to maintenance page S3/CloudFront
aws route53 change-resource-record-sets --hosted-zone-id $ZONE_ID \
  --change-batch file://dns/maintenance-mode-on.json
```

## Step 4 — Communicate

Every 15 minutes until resolved:
- Update Slack with current status and next action
- Update status page: `aws route53 ...` or StatusPage API
- Notify stakeholders if > 30 min duration

## Step 5 — Resolve & Document

1. Confirm error rate back to normal (< 0.1%)
2. Post all-clear in `#incidents-active`
3. Create post-mortem within 48 hours (see `playbooks/postmortem-template.md`)
4. File followup tickets for permanent fix

## Escalation

| Duration | Escalate To |
|----------|-------------|
| > 15 min | Engineering Lead |
| > 30 min | VP Engineering |
| > 60 min | CTO + Customer Success |
